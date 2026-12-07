// What a tack and a gybe cost (boat.md §7.2, §7.3, §10.15; sails.md §5.4): speed and distance lost per
// manoeuvre on every shipped class, sailed as the AI sails them (ai.md §10), with the helm balance off (the game's
// default, boat.md §2). `MANOEUVRE_PROBE=1` prints the full table (the spec's before/after table, boat.md §7.3).
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <chrono>
#include <string>

#include "ai/ai_polar.h"
#include "boat_harness.h"

using namespace wm_test;
using wm::DEG;
using wm::DT;

namespace {

const char* kAll[] = {"wm7", "wm9", "wm10", "wm12", "wm16", "wm21", "wmc"};

struct Loss {
  float twa;       // the angle sailed before and after, rad (magnitude)
  float v_entry;   // m/s, steady before the helm goes over
  float v_min;     // m/s
  float t95;       // s from the helm going over until back to 95 % of the entry speed (-1: not within 60 s)
  float d95;       // m sailed through the water over that time
  float lost_m;    // m of progress up or down the wind against a boat that kept sailing straight for 60 s
  float lost_s;    // the same in seconds of that boat's VMG
  int crossings;   // times the main changed sides
};

// The VMG angle of a config on a 0.25 deg grid (upwind 25..90, downwind 90..180).
float vmg_twa(const wm::ConfigPerf& c, float tws, bool up) {
  float best = up ? deg(40.0f) : deg(150.0f), best_vmg = -1.0f;
  for (int i = 0; i <= 360; ++i) {
    const float twa = up ? deg(25.0f + 0.25f * static_cast<float>(i) * (65.0f / 90.0f))
                         : deg(90.0f + 0.25f * static_cast<float>(i));
    const float v = c.polar.at(tws, twa);
    const float vmg = (up ? 1.0f : -1.0f) * v * wm::wm_cos(twa);
    if (vmg > best_vmg) {
      best_vmg = vmg;
      best = twa;
    }
  }
  return best;
}

// The AI's helm for a turn rate (ai.md §11: the inverse of the radius law), limited to `lim`.
float helm_for_rate(const wm::PerfData& p, float v, float rate, float lim) {
  const wm::Dynamics& d = p.dynamics;
  if (std::fabs(rate) < 1e-6f || v < 0.05f) return 0.0f;
  const float R = v / std::fabs(rate);
  const float h = wm::min(lim, (d.turn_radius_full + d.turn_radius_offset) / (R + d.turn_radius_offset));
  return rate > 0.0f ? h : -h;
}

// From steady on starboard at `twa` (positive) with `front` up, turn onto port at -twa as the AI does: a tack with
// helm 0.6 held until 20 deg past the wind, a gybe at 15 deg/s; then hold the new angle (helm up to 0.5).
Loss manoeuvre(const wm::PerfData& p, std::int32_t front, float tws_kn, float twa, bool tack) {
  Sim sim(p, tws_kn, 0.0f);  // wind from the north: upwind progress is +y
  sim.boat.set_weather_helm(false);
  const wm::ConfigPerf& c = *p.config_for(front);
  sim.place(twa, c.polar.at(kn(tws_kn), twa), front);
  for (int i = 0; i < static_cast<int>(40.0f / DT); ++i) {
    sim.steer_twa(twa);
    sim.step();
  }
  Loss r{};
  r.twa = twa;
  r.v_entry = sim.s().v;
  r.v_min = r.v_entry;
  r.t95 = -1.0f;
  const float sgn_up = tack ? 1.0f : -1.0f;
  const float vmg = r.v_entry * wm::wm_cos(twa) * sgn_up;
  const float y0 = sim.s().pos_y;
  const wm::Sails& sails = sim.boat.sails();
  float side = sails.sail(p.main_sail).beta >= 0.0f ? 1.0f : -1.0f;
  bool turning = true, passed = false;
  double dist = 0.0;
  const int n = static_cast<int>(60.0f / DT);
  const bool trace = std::getenv("MANOEUVRE_TRACE") != nullptr;
  for (int i = 0; i < n; ++i) {
    const float tw = sim.s().twa;
    if (turning) {
      if (tack) {
        if (tw < -deg(20.0f)) passed = true;
        sim.boat.set_helm(passed ? 0.0f : 0.6f);  // + helm: bow to starboard, through the wind from starboard
        if (passed) turning = false;
      } else {
        // Bear away through the stern: on starboard (twa > 0) the bow turns to port.
        sim.boat.set_helm(helm_for_rate(p, sim.s().v, -15.0f * DEG, 1.0f));
        if (tw < 0.0f && tw > -(twa - deg(5.0f))) turning = false;
      }
    }
    if (!turning) sim.steer_twa(-twa);
    sim.step();
    const float sd = sails.sail(p.main_sail).beta >= 0.0f ? 1.0f : -1.0f;
    if (sd != side) {
      ++r.crossings;
      side = sd;
    }
    r.v_min = wm::min(r.v_min, sim.s().v);
    if (trace && i % 10 == 0)  // MANOEUVRE_TRACE=1: every 0.5 s
      std::printf("  t %5.1f twa %6.1f v %5.2f kn h %5.2f y %6.1f sway %5.2f eps %6.1f awa %6.1f aws %5.1f\n",
                  static_cast<double>(static_cast<float>(i) * DT), static_cast<double>(to_deg(sim.s().twa)), static_cast<double>(to_kn(sim.s().v)),
                  static_cast<double>(sim.s().h), static_cast<double>(sim.s().pos_y - y0),
                  static_cast<double>(sim.s().sway), static_cast<double>(to_deg(sails.driving_trim_error())),
                  static_cast<double>(to_deg(sim.s().awa)), static_cast<double>(to_kn(sim.s().aws)));
    dist += static_cast<double>(sim.s().v) * static_cast<double>(DT);
    if (r.t95 < 0.0f && i > 20 && sim.s().v >= 0.95f * r.v_entry && !turning) {
      r.t95 = static_cast<float>(i + 1) * DT;
      r.d95 = static_cast<float>(dist);
    }
  }
  const float progress = (sim.s().pos_y - y0) * sgn_up;
  r.lost_m = vmg * 60.0f - progress;
  r.lost_s = vmg > 0.0f ? r.lost_m / vmg : 0.0f;
  return r;
}

std::int32_t kite_of(const wm::PerfData& p) {
  for (std::size_t k = 0; k < p.sails.size(); ++k) {
    const wm::SailType t = p.sails[k].type;
    if (t == wm::SailType::spinnaker_sym || t == wm::SailType::spinnaker_asym) return static_cast<std::int32_t>(k);
  }
  return -1;
}

void print_row(const char* cls, const char* what, float tws, const Loss& r, float loa) {
  std::printf("%-5s %-14s %4.0f kn  twa %5.1f  entry %5.2f kn  min %5.2f kn (%3.0f %%)  95 %% in %5.1f s / %5.1f m"
              "  lost %6.1f m (%4.2f L) = %5.1f s  main crossings %d\n",
              cls, what, static_cast<double>(tws), static_cast<double>(to_deg(r.twa)),
              static_cast<double>(to_kn(r.v_entry)), static_cast<double>(to_kn(r.v_min)),
              static_cast<double>(100.0f * r.v_min / r.v_entry), static_cast<double>(r.t95),
              static_cast<double>(r.d95), static_cast<double>(r.lost_m), static_cast<double>(r.lost_m / loa),
              static_cast<double>(r.lost_s), r.crossings);
}

}  // namespace

TEST_CASE("probe: manoeuvre loss per class" * doctest::skip(std::getenv("MANOEUVRE_PROBE") == nullptr)) {
  const float rk = std::getenv("MANOEUVRE_RATE_K") != nullptr ? std::strtof(std::getenv("MANOEUVRE_RATE_K"), nullptr) : 1.0f;
  const char* only = std::getenv("MANOEUVRE_CLASS");
  for (const char* cls : kAll) {
    if (only != nullptr && std::string(only) != cls) continue;
    wm::PerfData p = perf(cls);
    for (wm::SailPerf& sp : p.sails) {
      sp.rate_in /= rk;
      sp.rate_out /= rk;
      sp.pole_rate /= rk;
    }
    const std::int32_t kite = kite_of(p);
    for (float tws : {8.0f, 12.0f, 16.0f}) {
      const wm::ConfigPerf& up = *p.config_for(p.start_front_sail);
      print_row(cls, "tack", tws, manoeuvre(p, p.start_front_sail, tws, vmg_twa(up, kn(tws), true), true),
                p.dynamics.loa);
      if (kite >= 0) {
        const wm::ConfigPerf& k = *p.config_for(kite);
        const float tk = vmg_twa(k, kn(tws), false);
        print_row(cls, "gybe kite", tws, manoeuvre(p, kite, tws, tk, false), p.dynamics.loa);
        print_row(cls, "gybe kite 150", tws, manoeuvre(p, kite, tws, deg(150.0f), false), p.dynamics.loa);
      }
      print_row(cls, "gybe no kite", tws,
                manoeuvre(p, p.start_front_sail, tws, vmg_twa(up, kn(tws), false), false), p.dynamics.loa);
    }
  }
}

// The AI's measured manoeuvre cost (ai.md §4.3, AiPolar): per class, on its wind grid.
TEST_CASE("probe: the AI's measured manoeuvre cost" * doctest::skip(std::getenv("MANOEUVRE_PROBE") == nullptr)) {
  for (const char* cls : kAll) {
    const auto t0 = std::chrono::steady_clock::now();
    const wm::AiPolar pol(perf(cls));
    const double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
    std::printf("%-5s (built in %.1f ms, manoeuvres included)", cls, ms);
    for (std::int32_t k = 0; k < wm::AiPolar::kManN; ++k) {
      const float w = wm::AiPolar::kManTws[k];
      std::printf(" | %2.0f kn tack %4.1f s (%4.1f s) gybe %4.1f s (%4.1f s)", static_cast<double>(to_kn(w)),
                  static_cast<double>(pol.man_loss(w, true)), static_cast<double>(pol.man_time(w, true)),
                  static_cast<double>(pol.man_loss(w, false)), static_cast<double>(pol.man_time(w, false)));
    }
    std::printf("\n");
    std::printf("      penalty 360 from a beam reach:");
    for (std::int32_t k = 0; k < wm::AiPolar::kManN; ++k) {
      const float w = wm::AiPolar::kManTws[k];
      const wm::AiPolar::PenTurn& t = pol.pen_turn(w);
      std::printf(" | %2.0f kn %5.1f s at helm %.1f from %.2f m/s (half %5.1f, a fifth %5.1f)",
                  static_cast<double>(to_kn(w)), static_cast<double>(t.time), static_cast<double>(t.helm),
                  static_cast<double>(t.v0), static_cast<double>(t.t_slow[0]), static_cast<double>(t.t_slow[1]));
    }
    std::printf("\n");
  }
}

namespace {

// Main crossings while the boat holds `psi` (helm on the heading, at most 0.3) in a wind from `from0` that swings
// by `amp` over a 20 s period, for `seconds`, with `front` up.
int crossings_holding(const wm::PerfData& p, std::int32_t front, float tws_kn, float twa0, float amp, float seconds) {
  Sim sim(p, tws_kn, 0.0f);
  sim.boat.set_weather_helm(false);
  sim.place(twa0, p.config_for(front)->polar.at(kn(tws_kn), twa0), front);
  const float psi = sim.s().psi;
  float side = sim.boat.sails().sail(static_cast<std::size_t>(p.main_sail)).beta >= 0.0f ? 1.0f : -1.0f;
  int n = 0;
  const int ticks = static_cast<int>(seconds / DT);
  for (int i = 0; i < ticks; ++i) {
    sim.env.wind_from = amp * wm::wm_sin((wm::TWO_PI / 20.0f) * (static_cast<float>(i) * DT));
    sim.boat.set_helm(wm::clamp(3.0f * wm::wrap_pi(psi - sim.s().psi), -0.3f, 0.3f));
    sim.step();
    const float sd = sim.boat.sails().sail(static_cast<std::size_t>(p.main_sail)).beta >= 0.0f ? 1.0f : -1.0f;
    if (sd != side) {
      ++n;
      side = sd;
    }
  }
  return n;
}

}  // namespace

// sails.md §5.4 sailing by the lee: a boat holding her course dead downwind in a wind that swings 5 deg either way
// keeps her sails on their side (the apparent wind stays within 20 deg of dead aft); a gybe at the AI's 15 deg/s
// carries them across once, at dead aft as before. Every shipped class, under the kite and the start front sail.
TEST_CASE("sails: running by the lee the sails stay; a gybe carries them across once") {
  for (const char* cls : kAll) {
    const wm::PerfData& p = perf(cls);
    for (const std::int32_t front : {kite_of(p), p.start_front_sail}) {
      if (front < 0) continue;
      for (float tws : {8.0f, 12.0f, 16.0f}) {
        const int held = crossings_holding(p, front, tws, deg(178.0f), deg(5.0f), 60.0f);
        CHECK_MESSAGE(held == 0, cls, " ", p.sails[static_cast<std::size_t>(front)].id, " ", tws,
                      " kn: the main crossed ", held, " times holding a course dead downwind");
        const Loss g = manoeuvre(p, front, tws, deg(150.0f), false);
        CHECK_MESSAGE(g.crossings == 1, cls, " ", tws, " kn: a gybe from 150 deg crossed ", g.crossings, " times");
      }
    }
  }
}
