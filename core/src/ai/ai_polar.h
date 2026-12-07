// The AI's polar tables (ai.md §3.1): per class, built once from the performance file's polar of every config, on a
// true wind speed grid of 0.25 m/s from 0 to 20 m/s. Lookups interpolate linearly in TWS.
#pragma once

#include <cstdint>
#include <vector>

#include "data/perf.h"
#include "math/wm_math.h"

namespace wm {

class AiPolar {
 public:
  static constexpr float kTwsStep = 0.25f;
  static constexpr std::int32_t kTwsN = 81;  // 0 .. 20 m/s

  explicit AiPolar(const PerfData& perf);

  const PerfData& perf() const { return *perf_; }

  // Upwind optimum over 25°..90° and downwind optimum over 90°..180° (0.25° steps), best config.
  float theta_up(float tws) const { return lookup(theta_up_, tws); }
  float v_up(float tws) const { return lookup(v_up_, tws); }
  float theta_dn(float tws) const { return lookup(theta_dn_, tws); }
  float v_dn(float tws) const { return lookup(v_dn_, tws); }
  float vmg_up(float tws) const { return lookup(vmg_up_, tws); }
  float vmg_dn(float tws) const { return lookup(vmg_dn_, tws); }

  // Speed of the best config at (tws, |twa|) and its front sail (-1 = main only).
  float speed(float tws, float twa_abs) const;
  std::int32_t best_sail(float tws, float twa_abs) const;
  // The speed of the config driven by `front_sail`.
  float speed_with(float tws, float twa_abs, std::int32_t front_sail) const;

  // ai.md §3.1, §4.3: what a tack (gybe) costs this class, measured at load by sailing one with the class's own
  // boat model as §10 sails it, on the wind grid kManTws (clamped outside, linear between): the seconds of VMG lost
  // against a boat that sails on, and the time from the helm going over until she is settled on the new tack.
  // Sailed when the tables are built (30 to 130 ms a class on the development Mac, at load).
  static constexpr std::int32_t kManN = 6;
  static constexpr float kManTws[kManN] = {3.0f, 4.5f, 6.0f, 8.0f, 10.0f, 13.0f};  // m/s
  float man_loss(float tws, bool tack) const { return man_lookup(tws, tack, false); }
  float man_time(float tws, bool tack) const { return man_lookup(tws, tack, true); }

  // ai.md §7.6: the class's penalty 360, measured at load on the same wind grid: from 20 s settled on a beam reach
  // (starboard, kPenTwa) under the upwind front sail, luffing into the tack with a fixed helm and on round through the
  // gybe until the heading has turned 360°, at each of the helms kPenHelms; the fastest is the class's turn at that
  // wind. Its time, helm and entry speed, and its track every kPenDt seconds in the frame of the start (the boat at
  // the origin heading +y, turning clockwise; a turn from port is its mirror image); and the same turn started at
  // kPenSlow of the entry speed (a boat that has lost her way: a heavy boat's turn barely depends on it, a light
  // boat's does).
  static constexpr float kPenTwa = 1.57079633f;  // 90°
  static constexpr std::int32_t kPenHelmN = 3;
  static constexpr float kPenHelms[kPenHelmN] = {0.6f, 0.8f, 1.0f};
  static constexpr float kPenDt = 0.5f;
  static constexpr std::int32_t kPenSlowN = 2;
  static constexpr float kPenSlow[kPenSlowN] = {0.5f, 0.2f};
  struct PenTurn {
    float time = 0.0f;   // s to turn 360° (120 s when it did not get round)
    float helm = 0.6f;
    float v0 = 0.0f;     // the entry speed, m/s
    float t_slow[kPenSlowN] = {};  // s to turn 360° from kPenSlow of the entry speed
    std::vector<Vec2> p; // the track: position every kPenDt from the start, start frame
    std::vector<float> psi;  // heading turned by then (rad, clockwise)
  };
  // The nearest grid point (the turn's helm and track), and the time interpolated in tws for an entry at `v_frac` of
  // the measured entry speed (linear between 0.2, 0.5 and 1, and from 0.2 down to a stall, 120 s, at 0.1).
  const PenTurn& pen_turn(float tws) const;
  float pen_time(float tws, float v_frac = 1.0f) const;

 private:
  float lookup(const std::vector<float>& t, float tws) const;
  float man_lookup(float tws, bool tack, bool time) const;
  float man_at(std::int32_t k, bool tack, bool time) const;
  const PenTurn& pen_at(std::int32_t k) const;

  const PerfData* perf_;
  std::vector<float> theta_up_, v_up_, theta_dn_, v_dn_, vmg_up_, vmg_dn_;
  // [tack 0 / gybe 1][grid point]: loss and time, and whether that point has been sailed
  mutable float man_loss_[2][kManN] = {}, man_time_[2][kManN] = {};
  mutable bool man_done_[2][kManN] = {};
  mutable PenTurn pen_[kManN];
  mutable bool pen_done_[kManN] = {};
};

}  // namespace wm
