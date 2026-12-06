#include "ai/ai_polar.h"

#include <cmath>

#include "boat/boat.h"

namespace wm {

namespace {

struct ManCost {
  float loss;  // s of VMG lost
  float time;  // s from the helm going over until settled on the new tack
};

// ai.md §4.3: one tack (gybe) sailed with the class's own boat model on flat water in a steady wind, as §10 sails
// it: 10 s at `theta` on starboard with `front` up, then a tack with helm 0.6 held until 20° past the wind, or a
// gybe at 15°/s on the radius law; then the new angle held with a proportional helm (at most 0.5).
ManCost measure(const PerfData& p, float tws, float theta, std::int32_t front, bool tack) {
  constexpr float kHold = 4.0f, kHoldMax = 0.5f, kSettle = 0.139626342f;  // 8°
  const Dynamics& d = p.dynamics;
  Boat b;
  b.init(&p, 1u, 0u);
  b.set_weather_helm(false);
  BoatEnv env;
  env.wind_speed = tws;
  env.wind_speed_clean = tws;
  env.wind_from = 0.0f;  // from the north: upwind progress is +y
  b.reset(0.0f, 0.0f, wrap_2pi(-theta), p.config_for(front)->polar.at(tws, theta), front, true, env);
  auto hold = [&](float twa_t) {
    const BoatState& s = b.state();
    const float h = kHold * wrap_pi(s.twa - twa_t);
    b.set_helm(clamp(s.v >= 0.0f ? h : -h, -kHoldMax, kHoldMax));
  };
  for (std::int32_t i = 0; i < 200; ++i) {  // 10 s (placed at the polar speed, trimmed)
    hold(theta);
    b.step(env);
  }
  const float sg = tack ? 1.0f : -1.0f;
  const float vmg = (b.state().v * wm_cos(theta)) * sg;
  const float y0 = b.state().pos_y;
  constexpr std::int32_t kN = 800;  // 40 s
  bool turning = true;
  float t_set = -1.0f;
  for (std::int32_t i = 0; i < kN; ++i) {
    const BoatState& s = b.state();
    if (turning) {
      if (tack) {
        if (s.twa < -0.349065850f) turning = false;  // 20° past the wind
        else b.set_helm(0.6f);
      } else {
        if (s.twa < 0.0f && s.twa > -(theta - 0.0872664626f)) {
          turning = false;
        } else {
          // Bear away through the stern at 15°/s: the helm of the radius law for that rate (§11).
          const float R = max(s.v, 0.05f) / 0.261799388f;
          b.set_helm(-min(1.0f, (d.turn_radius_full + d.turn_radius_offset) / (R + d.turn_radius_offset)));
        }
      }
    }
    if (!turning) hold(-theta);
    b.step(env);
    if (!turning && t_set < 0.0f && std::fabs(wrap_pi(b.state().twa + theta)) < kSettle)
      t_set = static_cast<float>(i + 1) * DT;
  }
  const float T = static_cast<float>(kN) * DT;
  const float progress = (b.state().pos_y - y0) * sg;
  ManCost c;
  c.loss = vmg > 0.05f ? clamp(((vmg * T) - progress) / vmg, 0.0f, T) : 0.0f;
  c.time = t_set >= 0.0f ? t_set : T;
  return c;
}

}  // namespace

AiPolar::AiPolar(const PerfData& perf) : perf_(&perf) {
  const std::size_t n = static_cast<std::size_t>(kTwsN);
  theta_up_.assign(n, 0.7f);
  v_up_.assign(n, 0.0f);
  theta_dn_.assign(n, 2.6f);
  v_dn_.assign(n, 0.0f);
  vmg_up_.assign(n, 0.0f);
  vmg_dn_.assign(n, 0.0f);
  for (std::size_t k = 0; k < n; ++k) {
    const float tws = static_cast<float>(k) * kTwsStep;
    float best_up = 0.0f, best_dn = 0.0f;
    // 25° .. 90° in 0.25° steps (260 steps), then 90° .. 180° (360 steps).
    for (std::int32_t s = 0; s <= 260; ++s) {
      const float twa = (25.0f + static_cast<float>(s) * 0.25f) * DEG;
      const float v = speed(tws, twa);
      const float vmg = v * wm_cos(twa);
      if (vmg > best_up) {
        best_up = vmg;
        theta_up_[k] = twa;
        v_up_[k] = v;
      }
    }
    for (std::int32_t s = 0; s <= 360; ++s) {
      const float twa = (90.0f + static_cast<float>(s) * 0.25f) * DEG;
      const float v = speed(tws, twa);
      const float vmg = -(v * wm_cos(twa));
      if (vmg > best_dn) {
        best_dn = vmg;
        theta_dn_[k] = twa;
        v_dn_[k] = v;
      }
    }
    vmg_up_[k] = best_up;
    vmg_dn_[k] = best_dn;
  }
  // Below the first row with any speed the angles are those of the first row that has one (a calm has no optimum).
  std::size_t first = 0;
  while (first < n && !(v_up_[first] > 0.0f)) ++first;
  if (first < n) {
    for (std::size_t k = 0; k < first; ++k) {
      theta_up_[k] = theta_up_[first];
      theta_dn_[k] = theta_dn_[first];
    }
  }
  // The manoeuvre costs, sailed now (at load, AiSkippers::prepare) rather than in a race tick.
  for (std::int32_t k = 0; k < kManN; ++k) {
    (void)man_at(k, true, false);
    (void)man_at(k, false, false);
  }
}

float AiPolar::man_at(std::int32_t k, bool tack, bool time) const {
  const std::size_t m = tack ? 0u : 1u, i = static_cast<std::size_t>(k);
  if (!man_done_[m][i]) {
    const float tws = kManTws[k];
    const float th = tack ? theta_up(tws) : theta_dn(tws);
    const ManCost c = measure(*perf_, tws, th, best_sail(tws, th), tack);
    man_loss_[m][i] = c.loss;
    man_time_[m][i] = c.time;
    man_done_[m][i] = true;
  }
  return time ? man_time_[m][i] : man_loss_[m][i];
}

float AiPolar::man_lookup(float tws, bool tack, bool time) const {
  if (!(tws > kManTws[0])) return man_at(0, tack, time);
  for (std::int32_t k = 1; k < kManN; ++k) {
    if (tws <= kManTws[k]) {
      return lerp(man_at(k - 1, tack, time), man_at(k, tack, time),
                  (tws - kManTws[k - 1]) / (kManTws[k] - kManTws[k - 1]));
    }
  }
  return man_at(kManN - 1, tack, time);
}

float AiPolar::lookup(const std::vector<float>& t, float tws) const {
  if (!(tws > 0.0f)) return t[0];
  const float x = tws / kTwsStep;
  const float fl = std::floor(x);
  const std::int32_t i = static_cast<std::int32_t>(fl);
  if (i >= kTwsN - 1) return t[static_cast<std::size_t>(kTwsN - 1)];
  const std::size_t k = static_cast<std::size_t>(i);
  return lerp(t[k], t[k + 1], x - fl);
}

float AiPolar::speed(float tws, float twa_abs) const {
  float best = 0.0f;
  for (const ConfigPerf& c : perf_->configs) best = max(best, c.polar.at(tws, twa_abs));
  return best;
}

std::int32_t AiPolar::best_sail(float tws, float twa_abs) const {
  float best = -1.0f;
  std::int32_t s = -1;
  for (const ConfigPerf& c : perf_->configs) {
    const float v = c.polar.at(tws, twa_abs);
    if (v > best) {
      best = v;
      s = c.front_sail;
    }
  }
  return s;
}

float AiPolar::speed_with(float tws, float twa_abs, std::int32_t front_sail) const {
  return perf_->config_for(front_sail)->polar.at(tws, twa_abs);
}

}  // namespace wm
