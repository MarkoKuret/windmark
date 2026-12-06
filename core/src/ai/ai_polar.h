// The AI's polar tables (ai.md §3.1): per class, built once from the performance file's polar of every config, on a
// true wind speed grid of 0.25 m/s from 0 to 20 m/s. Lookups interpolate linearly in TWS.
#pragma once

#include <cstdint>
#include <vector>

#include "data/perf.h"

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

 private:
  float lookup(const std::vector<float>& t, float tws) const;
  float man_lookup(float tws, bool tack, bool time) const;
  float man_at(std::int32_t k, bool tack, bool time) const;

  const PerfData* perf_;
  std::vector<float> theta_up_, v_up_, theta_dn_, v_dn_, vmg_up_, vmg_dn_;
  // [tack 0 / gybe 1][grid point]: loss and time, and whether that point has been sailed
  mutable float man_loss_[2][kManN] = {}, man_time_[2][kManN] = {};
  mutable bool man_done_[2][kManN] = {};
};

}  // namespace wm
