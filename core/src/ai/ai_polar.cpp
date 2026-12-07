#include "ai/ai_polar.h"

#include <cmath>
#include <utility>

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

// ai.md §7.6: a penalty 360 at a fixed helm from 20 s settled on a beam reach (starboard), luffing first, sailed with
// the class's own boat model in a steady wind on flat water with auto-trim; the track every kPenDt in the frame of
// the start. Gives up after 120 s (the deadline).
AiPolar::PenTurn measure_360(const PerfData& p, float tws, float twa0, std::int32_t front, float helm,
                             float v_frac = 1.0f) {
  Boat b;
  b.init(&p, 1u, 0u);
  b.set_weather_helm(false);
  BoatEnv env;
  env.wind_speed = tws;
  env.wind_speed_clean = tws;
  env.wind_from = twa0;  // the boat heads 0 (north) with the wind on her starboard beam
  b.reset(0.0f, 0.0f, 0.0f, p.config_for(front)->polar.at(tws, twa0), front, true, env);
  for (std::int32_t i = 0; i < 400; ++i) {  // 20 s settled, the helm holding the heading
    const float h = 4.0f * wrap_pi(0.0f - b.state().psi);
    b.set_helm(clamp(h, -0.5f, 0.5f));
    b.step(env);
  }
  if (v_frac < 1.0f) {
    const BoatState s = b.state();
    b.reset(s.pos_x, s.pos_y, s.psi, s.v * v_frac, front, true, env);
  }
  const float x0 = b.state().pos_x, y0 = b.state().pos_y, psi0 = b.state().psi;
  AiPolar::PenTurn t;
  t.helm = helm;
  t.v0 = b.state().v;
  float turned = 0.0f, prev = psi0, slow_t = 0.0f;
  constexpr float kTrackRate = 0.0349065850f;  // 2°/s
  const std::int32_t every = static_cast<std::int32_t>(AiPolar::kPenDt / DT + 0.5f);
  constexpr std::int32_t kMax = 2400;  // 120 s
  std::int32_t i = 0;
  for (; i <= kMax && turned < TWO_PI; ++i) {
    if (i % every == 0) {
      const SinCos sc = wm_sincos(psi0);
      const float dx = b.state().pos_x - x0, dy = b.state().pos_y - y0;
      // Into the start frame (heading psi0 = +y): rotate by -psi0.
      t.p.push_back({dx * sc.c - dy * sc.s, dx * sc.s + dy * sc.c});
      t.psi.push_back(turned);
    }
    b.set_helm(b.state().v >= 0.0f ? helm : -helm);
    b.step(env);
    const float d = wrap_pi(b.state().psi - prev);
    turned = turned + d;
    prev = b.state().psi;
    // The engine's turn tracker resets a turn that slows below 2°/s for more than 3 s (rules.md §9.3): such a turn
    // does not count, however far round it gets.
    slow_t = d < kTrackRate * DT ? slow_t + DT : 0.0f;
    if (i > 10 && slow_t > 3.0f) break;
  }
  t.time = turned >= TWO_PI ? static_cast<float>(i) * DT : 120.0f;
  return t;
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
    (void)pen_at(k);
  }
}

const AiPolar::PenTurn& AiPolar::pen_at(std::int32_t k) const {
  const std::size_t i = static_cast<std::size_t>(k);
  if (!pen_done_[i]) {
    const float tws = kManTws[k];
    // Under the upwind front sail: the turn starts on a reach the boat bears away to from a beat, and a kite comes
    // down for the turn in a breeze.
    const std::int32_t front = best_sail(tws, theta_up(tws));
    bool first = true;
    for (const float h : kPenHelms) {
      PenTurn t = measure_360(*perf_, tws, kPenTwa, front, h);
      if (first || t.time < pen_[i].time) pen_[i] = std::move(t);
      first = false;
    }
    for (std::int32_t q = 0; q < kPenSlowN; ++q)
      pen_[i].t_slow[q] = measure_360(*perf_, tws, kPenTwa, front, pen_[i].helm, kPenSlow[q]).time;
    pen_done_[i] = true;
  }
  return pen_[i];
}

const AiPolar::PenTurn& AiPolar::pen_turn(float tws) const {
  std::int32_t k = 0;
  while (k + 1 < kManN && kManTws[k + 1] <= tws) ++k;
  // The nearer grid point.
  if (k + 1 < kManN && tws - kManTws[k] > kManTws[k + 1] - tws) ++k;
  return pen_at(k);
}

float AiPolar::pen_time(float tws, float v_frac) const {
  // At one grid point: linear in the entry speed between the measured fractions 0.2, 0.5 and 1.
  const auto at = [&](std::int32_t k) {
    const PenTurn& t = pen_at(k);
    const float f = min(v_frac, 1.0f);
    if (f >= kPenSlow[0]) return lerp(t.t_slow[0], t.time, (f - kPenSlow[0]) / (1.0f - kPenSlow[0]));
    if (f >= kPenSlow[1]) return lerp(t.t_slow[1], t.t_slow[0], (f - kPenSlow[1]) / (kPenSlow[0] - kPenSlow[1]));
    // Below a fifth: towards a stall (120 s) at a tenth.
    return lerp(120.0f, t.t_slow[1], clamp((f - 0.1f) / (kPenSlow[1] - 0.1f), 0.0f, 1.0f));
  };
  if (!(tws > kManTws[0])) return at(0);
  for (std::int32_t k = 1; k < kManN; ++k) {
    if (tws <= kManTws[k]) return lerp(at(k - 1), at(k), (tws - kManTws[k - 1]) / (kManTws[k] - kManTws[k - 1]));
  }
  return at(kManN - 1);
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
