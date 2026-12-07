// Rules-aware sailing (ai.md §7): keeping clear by candidate evaluation, the checks before gaining right of way,
// holding course, rule 17, the emergency evasion; land and the race area (§4.6).
#include <algorithm>
#include <cmath>

#include "ai/ai_polar.h"
#include "ai/ai_predict.h"
#include "ai/ai_steps.h"

namespace wm::ai_detail {

namespace {

constexpr std::int32_t kSamples = 60;  // 6 s at 0.1 s
constexpr float kManClear = 0.4f;     // s: the clearance from course objects a tack or gybe keeps per m/s (§7.3)

Motion motion_of(AC& x, std::size_t j) {
  const wm::Boat& b = x.w.boat(j);
  const BoatState& s = b.state();
  Motion m;
  m.c = {s.pos_x, s.pos_y};
  m.psi = s.psi;
  m.v = s.v;
  m.r = b.outputs().turn_rate;
  // The drift over the ground: current plus the sideways drift of a stalled boat (rules.md §3.1).
  m.cur = v_add(Vec2{x.w.env(j).current_x, x.w.env(j).current_y}, b.drift_velocity());
  return m;
}

const std::vector<Vec2>& hull(AC& x, std::size_t j) { return x.w.boat(j).perf().dynamics.collision.outline; }

float margin(AC& x) { return max(x.rules.params().margin_min, x.rules.params().margin_coef * x.race.L_max()); }

OwnPlan plan_to(const Me& m, float psi_to, std::int8_t dir_, bool slow, float rate) {
  OwnPlan p;
  p.psi_to = psi_to;
  p.dir = dir_;
  p.slow = slow;
  const float v = max(0.5f, std::fabs(m.s.v));
  p.rate = rate > 0.0f ? rate : v / m.b.perf().dynamics.turn_radius_full;
  p.twd = m.twd;
  p.decel_linear = m.b.perf().dynamics.decel_linear;
  p.decel_const = m.b.perf().dynamics.decel_const;
  if (slow) p.slow_floor = m.b.let_fly_drive() * max(0.0f, m.s.v);
  return p;
}

// Other racing boats near the AI, nearest first by centre distance.
void neighbours(AC& x, const AB& a, const Me& m, float radius, std::vector<std::size_t>& out) {
  out.clear();
  for (std::size_t j = 0; j < x.w.boat_count(); ++j) {
    if (static_cast<std::int32_t>(j) == a.i || !x.race.racing(j)) continue;
    if (v_dist(x.race.boat(j).c, m.c) < radius) out.push_back(j);
  }
}

// rules.md §3.6 from predicted tracks: can boat `j` (track tj from sample k0) keep clear of `own` over 3 s?
bool escape(AC& x, std::size_t j, const Track& tj, std::int32_t k0, const Track& own, const std::vector<Vec2>& own_hull,
            float r_own) {
  const wm::Boat& b = x.w.boat(j);
  const Dynamics& d = b.perf().dynamics;
  Motion mj;
  mj.c = tj.c[static_cast<std::size_t>(k0)];
  mj.psi = tj.psi[static_cast<std::size_t>(k0)];
  mj.v = b.state().v;
  mj.r = b.outputs().turn_rate;
  mj.cur = v_add(Vec2{x.w.env(j).current_x, x.w.env(j).current_y}, b.drift_velocity());
  const float rate = max(0.3f, std::fabs(mj.v)) / d.turn_radius_full;
  // Own track from k0 on.
  Track o;
  o.c.assign(own.c.begin() + k0, own.c.end());
  o.psi.assign(own.psi.begin() + k0, own.psi.end());
  const std::int32_t K = 30;
  for (std::int32_t k = 0; k < 4; ++k) {
    OwnPlan p;
    p.delay = 0.3f;
    p.twd = mj.psi;  // no no-go slowdown for the escape turns
    p.decel_linear = d.decel_linear;
    p.decel_const = d.decel_const;
    if (k == 0) {
      p.psi_to = mj.psi;
      p.rate = 0.0f;
    } else if (k == 1 || k == 2) {
      p.psi_to = wrap_2pi(mj.psi + (k == 1 ? -1.0f : 1.0f) * 3.0f);
      p.dir = static_cast<std::int8_t>(k == 1 ? -1 : 1);
      p.rate = rate;
    } else {
      p.psi_to = mj.psi;
      p.slow = true;
      p.slow_floor = b.let_fly_drive() * max(0.0f, mj.v);
    }
    Motion mm = mj;
    if (k == 0) mm.r = 0.0f;
    Track e;
    predict_plan(mm, p, K, e);
    if (tracks_gap(hull(x, j), x.r_hull[j], e, own_hull, r_own, o, 0, K, 1.0f) > 0.0f) return true;
  }
  return false;
}

// The own track of a candidate: a heading (turning at |v|/R_full), a tack (helm 0.6) or a gybe (as the helm sails it,
// §10: |v|/R_full, at most kGybeRate; a fast boat gybes on a wide arc), or braking.
enum class Turn : std::uint8_t { heading, tack, gybe };
void own_track(const Me& m, float psi_to, std::int8_t turn, bool slow, Turn kind, Track& out, float delay = 0.0f,
               std::int32_t samples = kSamples) {
  Motion mo;
  mo.c = m.c;
  mo.psi = m.s.psi;
  mo.v = max(0.0f, m.s.v);
  mo.r = 0.0f;
  mo.cur = m.cur;
  float rate = 0.0f;
  const Dynamics& dy = m.b.perf().dynamics;
  if (kind == Turn::tack) rate = max(0.5f, mo.v) / radius_for_helm(dy, 0.6f);
  if (kind == Turn::gybe) rate = min(max(0.5f, mo.v) / dy.turn_radius_full, kGybeRate);
  OwnPlan p = plan_to(m, psi_to, turn, slow, rate);
  p.delay = delay;
  // A slow boat with the sails drawing picks up speed (boat.md §5.8): without it a stopped boat sees no way out.
  const float twa = std::fabs(wrap_pi(m.twd - psi_to));
  const std::int32_t front = m.b.sails().front();
  p.v_target = m.b.polar_at(max(0.5f, m.tws), twa, front) * m.scale;
  p.accel = 0.5f * m.b.accel_at(max(0.5f, m.tws), twa, front);
  predict_plan(mo, p, samples, out);
}

struct Candidate {
  float psi = 0.0f;
  std::int8_t turn = 0;
  bool slow = false;
  bool manoeuvre = false;
  float cost = 1e30f;
};

}  // namespace

// The hull along a predicted track stays clear of every course object by `clear` metres (a tack or gybe does not sweep
// into a mark).
bool track_clear_of_objects(AC& x, const AB& a, const Track& own, float clear = 0.3f) {
  const std::vector<Vec2>& oh = hull(x, static_cast<std::size_t>(a.i));
  const float ro = x.r_hull[static_cast<std::size_t>(a.i)];
  for (const CourseObject& o : x.course.objects) {
    for (std::size_t k = 0; k < own.c.size(); k = k + 2) {
      if (v_dist(own.c[k], o.c) - ro - o.r > clear + 0.7f) continue;
      const std::span<const Vec2> placed = own.hull(oh, k).pts();
      if (point_in_polygon(o.c, placed) || point_polygon_edge_dist(o.c, placed) < o.r + clear) return false;
    }
  }
  return true;
}

namespace {

// §6.4 the clearance the object check keeps from a course object.
float object_clearance(const Me& m, const CourseObject& o) {
  float clear = (o.r + 0.5f * m.B) + (1.0f + 0.15f * m.L);
  if (o.is_boat) clear = clear + 0.5f * m.L;
  return clear;
}

// §7.3: the heading after a tack or gybe, sailed on from where the manoeuvre ends, does not run at a course object
// within the object check's reach and clearance (§6.4): the check would turn her across the object's bow or stern
// straight after the manoeuvre, too close to clear it. The buoys of the boat's next step are left to the rounding.
bool heading_clear_ahead(AC& x, const AB& a, const Me& m, Vec2 from, float psi) {
  const Vec2 f = cog_dir(a, m, psi);
  const float reach = max(3.0f * m.L, 6.0f * max(1.0f, m.s.v));
  const std::int32_t nx = m.rb.next;
  const bool has_step = nx >= 0 && static_cast<std::size_t>(nx) < x.course.steps.size();
  for (const CourseObject& o : x.course.objects) {
    if (!o.is_boat && has_step) {
      const CourseStep& st = x.course.steps[static_cast<std::size_t>(nx)];
      if (o.mark == st.marks[0] || o.mark == st.marks[1]) continue;
    }
    const Vec2 d = v_sub(o.c, from);
    const float along = v_dot(d, f);
    if (along <= 0.0f || along > reach + o.r) continue;
    if (std::fabs(v_cross(f, d)) < object_clearance(m, o)) return false;
  }
  return true;
}

}  // namespace

bool tack_safe(AC& x, AB& a, const Me& m, float psi_new, bool gybe) {
  static thread_local Track own;
  own_track(m, psi_new, static_cast<std::int8_t>(gybe ? -m.tack : m.tack), false, gybe ? Turn::gybe : Turn::tack, own);
  // §7.3: the predicted arc of a manoeuvre is only as good as its speed (the boat slows through it and the arc
  // tightens): the clearance grows with the speed, kManClear seconds' worth.
  if (!track_clear_of_objects(x, a, own, 0.3f + kManClear * max(0.0f, m.s.v))) return false;
  if (!heading_clear_ahead(x, a, m, own.c.back(), psi_new)) return false;
  if (!x.race.rules_live()) return true;
  static thread_local std::vector<std::size_t> nb;
  neighbours(x, a, m, 5.0f * m.L + 2.0f * x.r_hull[static_cast<std::size_t>(a.i)], nb);
  if (nb.empty()) return true;
  const std::vector<Vec2>& oh = hull(x, static_cast<std::size_t>(a.i));
  const float ro = x.r_hull[static_cast<std::size_t>(a.i)];
  const float new_tack = -m.tack;
  for (const std::size_t j : nb) {
    Track tj;
    predict_ctrv(motion_of(x, j), kSamples, tj);
    const float tj_twa = wrap_pi(water_wind_clean(x.w.env(j)).from - x.w.boat(j).state().psi);
    const float g = tracks_gap(hull(x, j), x.r_hull[j], tj, oh, ro, own, 0, kSamples, 2.0f * m.L);
    // Rule 13: never tack within 3 L into her path: the tack brings the hulls within a length and closer than they
    // are now. A tack that keeps the present gap (the boat astern turning away behind her) is not into her path;
    // counting the gap they already have locks two boats a length apart out of tacking, past the layline.
    if (v_dist(x.race.boat(j).c, m.c) < 3.0f * m.L + x.r_hull[j] && g < m.L &&
        g < tracks_gap(hull(x, j), x.r_hull[j], tj, oh, ro, own, 0, 0, 2.0f * m.L) - 0.1f * m.L) {
      return false;
    }
    if (g < margin(x)) return false;
    // Rules 13/15: from the poses 3 s on, the other boat must still be able to keep clear of us.
    const bool we_gain = sgn(tj_twa) != new_tack || gybe;
    if (we_gain && g < 2.0f * m.L && !escape(x, j, tj, 30, own, oh, ro)) return false;
  }
  return true;
}

std::int32_t penalty_turn_blocked(AC& x, AB& a, const Me& m, float dir_, float h, float extra, float t_max) {
  // The turn as the class sails it (AiPolar's measured 360 at this wind), placed at her pose and mirrored for a turn
  // to port. The radius law does not depend on the speed, so a slower entry sails about the same circle more slowly:
  // the measured track stretched in time by the measured turn time from her speed over that from full speed (WM-261:
  // a turn predicted at constant speed sees a boat coming up from astern go by, where the slowing boat is still in
  // her way).
  (void)h;
  const AiPolar::PenTurn& pt = a.pol->pen_turn(m.tws);
  const float V0 = max(0.5f, pt.v0 * m.scale);
  const float stretch = clamp(a.pol->pen_time(m.tws, m.s.v / V0) / max(1.0f, pt.time), 0.7f, 4.0f);
  const float T = t_max > 0.0f ? t_max : min(15.0f, pt.time * stretch);
  const std::int32_t K = std::max(1, static_cast<std::int32_t>(T / 0.1f + 0.5f));
  static thread_local Track own;
  own.forget_hulls();
  own.c.resize(static_cast<std::size_t>(K) + 1);
  own.psi.resize(static_cast<std::size_t>(K) + 1);
  const SinCos sc = wm_sincos(m.s.psi);
  const Vec2 right{sc.c, -sc.s}, fwd{sc.s, sc.c};
  const std::size_t n_meas = pt.p.size();
  for (std::int32_t k = 0; k <= K; ++k) {
    const float t = static_cast<float>(k) * 0.1f;
    Vec2 q{0.0f, 0.0f};
    float turned = 0.0f;
    if (n_meas > 0) {
      const float u = (t / stretch) / AiPolar::kPenDt;
      const std::size_t i0 = std::min(static_cast<std::size_t>(u), n_meas - 1);
      const std::size_t i1 = std::min(i0 + 1, n_meas - 1);
      const float f = clamp(u - static_cast<float>(i0), 0.0f, 1.0f);
      q = {lerp(pt.p[i0].x, pt.p[i1].x, f), lerp(pt.p[i0].y, pt.p[i1].y, f)};
      turned = lerp(pt.psi[i0], pt.psi[i1], f);
    }
    const Vec2 w = v_add(v_scale(right, dir_ * q.x), v_scale(fwd, q.y));
    own.c[static_cast<std::size_t>(k)] = v_add(v_add(m.c, w), v_scale(m.cur, t));
    own.psi[static_cast<std::size_t>(k)] = wrap_2pi(m.s.psi + dir_ * turned);
  }
  // Not into a course object either: a turn started beside a mark wedges her on it.
  if (!track_clear_of_objects(x, a, own, 0.5f)) return kTurnHitsObject;
  const std::size_t i = static_cast<std::size_t>(a.i);
  const float mg = margin(x) + extra;
  float reach = 0.0f;
  for (const Vec2 c : own.c) reach = max(reach, v_dist(c, m.c));
  static thread_local std::vector<std::size_t> nb;
  neighbours(x, a, m, extra + reach + (6.0f + max(1.0f, m.s.v)) * T + 2.0f * x.r_hull[i], nb);
  static thread_local Track tj;
  for (const std::size_t j : nb) {
    // On her present motion; a turn she is making is held for 3 s at most (no boat circles for 15 s).
    Motion mj = motion_of(x, j);
    predict_ctrv(mj, std::min(K, 30), tj);
    if (K > 30) {
      mj.c = tj.c.back();
      mj.psi = tj.psi.back();
      mj.r = 0.0f;
      static thread_local Track rest;
      predict_ctrv(mj, K - 30, rest);
      tj.forget_hulls();
      tj.c.insert(tj.c.end(), rest.c.begin() + 1, rest.c.end());
      tj.psi.insert(tj.psi.end(), rest.psi.begin() + 1, rest.psi.end());
    }
    if (tracks_gap(hull(x, j), x.r_hull[j], tj, hull(x, i), x.r_hull[i], own, 0, K, mg + 1.0f) < mg) {
      return static_cast<std::int32_t>(j);
    }
  }
  return -1;
}

bool holding_course(AC& x, AB& a, const Me& m) {
  for (const PairRecord* p : x.pairs_of[static_cast<std::size_t>(a.i)]) {
    if (p->kc_holder != a.i || p->kc_giver < 0) continue;
    if (!x.race.racing(static_cast<std::size_t>(p->kc_giver))) continue;
    if (p->gap < 5.0f * m.L && p->kc_state != KcState::breach) return true;
  }
  return false;
}

bool land_check(AC& x, AB& a, const Me& m) {
  if (a.man != Man::straight) return false;
  // Predicted position over 8 s on the present motion against land, obstacles, the area boundary and exclusions.
  const float v = max(0.0f, m.s.v);
  const Vec2 vel = v_add(v_scale(dir(m.s.psi), v), m.cur);
  const float lim = 2.0f * m.L;
  bool hit = false;
  Vec2 near_pt = m.c;
  const VenueData* ven = x.w.setup().venue;
  for (std::int32_t k = 0; k <= 8 && !hit; k = k + 2) {
    const Vec2 p = v_add(m.c, v_scale(vel, static_cast<float>(k)));
    if (ven != nullptr) {
      for (const VenueLand& l : ven->land) {
        if (point_in_polygon(p, l.points, &l.index) ||
            point_polygon_edge_dist_capped(p, l.points, &l.index, lim) < lim) {
          hit = true;
          near_pt = p;
        }
      }
      for (const VenueObstacle& o : ven->obstacles) {
        const float d = o.is_circle ? v_dist(p, o.c) - o.r
                                    : (point_in_polygon(p, o.polygon) ? 0.0f : point_polygon_edge_dist(p, o.polygon));
        if (d < lim) {
          hit = true;
          near_pt = o.is_circle ? o.c : p;
        }
      }
    }
    if (x.course.has_boundary && x.course.boundary.size() >= 3) {
      if (!point_in_polygon(p, x.course.boundary) || point_polygon_edge_dist(p, x.course.boundary) < lim) {
        hit = true;
        near_pt = p;
      }
    }
    for (const std::vector<Vec2>& ex : x.course.exclusions) {
      if (point_in_polygon(p, ex) || point_polygon_edge_dist(p, ex) < lim) {
        hit = true;
        near_pt = p;
      }
    }
  }
  if (!hit) return false;
  // Turn away: beat → tack, run → gybe, reach → away from the side of the obstruction.
  a.tactic = AiTactic::Land;
  const float twa_abs = std::fabs(m.twa);
  if (twa_abs < m.theta_up + 15.0f * DEG) {
    if (request_tack(x, a, m, AiTactic::Land, true)) return true;
  } else if (twa_abs > m.theta_dn - 15.0f * DEG) {
    if (request_gybe(x, a, m, AiTactic::Land, true)) return true;
  }
  const float side = v_cross(dir(m.s.psi), v_sub(near_pt, m.c));  // > 0: obstruction to the left
  const float turn = side > 0.0f ? 1.0f : -1.0f;
  float psi = wrap_2pi(m.s.psi + turn * 40.0f * DEG);
  const float twa = wrap_pi(m.twd - psi);
  if (std::fabs(twa) < m.theta_up) psi = heading_for(m.twd, sgn(m.twa) * m.theta_up);
  a.psi_target = psi;
  return true;
}

namespace {

// The hull along a predicted track touches one course object (a clearance of `clear` metres).
bool track_touches(AC& x, const AB& a, const Track& own, const CourseObject& o, float clear) {
  const std::vector<Vec2>& oh = hull(x, static_cast<std::size_t>(a.i));
  const float ro = x.r_hull[static_cast<std::size_t>(a.i)];
  for (std::size_t k = 0; k < own.c.size(); ++k) {
    if (v_dist(own.c[k], o.c) - ro - o.r > clear) continue;
    const std::span<const Vec2> placed = own.hull(oh, k).pts();
    if (point_in_polygon(o.c, placed) || point_polygon_edge_dist(o.c, placed) < o.r + clear) return true;
  }
  return false;
}

bool avoid_objects_plan(AC& x, AB& a, const Me& m, std::int32_t skip_mark);

// The smallest clearance (m) between the hull and a course object near the boat along the track of a turn onto
// `psi` (the reaction time, then the turn at the radius law's rate, 4 s); the mark being rounded is left out. 1e9
// when no object is near.
float turn_gap(AC& x, const AB& a, const Me& m, float psi, std::int8_t turn, std::int32_t skip_mark) {
  const float ro = x.r_hull[static_cast<std::size_t>(a.i)];
  const float reach = 4.0f * max(1.0f, m.s.v) + ro;
  bool near = false;
  for (const CourseObject& o : x.course.objects) {
    if (o.mark != skip_mark && v_dist(o.c, m.c) - o.r < reach) near = true;
  }
  if (!near) return 1e9f;
  Track own;
  own_track(m, psi, turn, false, Turn::heading, own, reaction_time(m.b.perf().dynamics));
  own.c.resize(41);
  own.psi.resize(41);
  const std::vector<Vec2>& oh = hull(x, static_cast<std::size_t>(a.i));
  float best = 1e9f;
  for (const CourseObject& o : x.course.objects) {
    if (o.mark == skip_mark || v_dist(o.c, m.c) - o.r >= reach) continue;
    for (std::size_t k = 0; k < own.c.size(); ++k) {
      if (v_dist(own.c[k], o.c) - ro - o.r > best) continue;
      const std::span<const Vec2> placed = own.hull(oh, k).pts();
      const float g = point_in_polygon(o.c, placed) ? -o.r : point_polygon_edge_dist(o.c, placed) - o.r;
      best = min(best, g);
    }
  }
  return best;
}

// §6.4: a large change of heading near a course object is checked along the track of the turn: the bow and stern
// sweep as she turns and she runs on before the turn takes hold. A turn that would come within 0.3 m is replaced by
// the heading nearest the planned one, between it and the present heading, on this tack, whose turn keeps clear;
// with none clear, a tack away when she has way on, else the one of them that keeps farthest off (letting fly if
// even that touches). After the start only.
void turn_check(AC& x, AB& a, const Me& m, std::int32_t skip_mark) {
  if (!m.rb.started) return;  // before the start the boats manoeuvre round the line's ends at speed (§5)
  const float e = wrap_pi(a.psi_target - m.s.psi);
  if (std::fabs(e) < 20.0f * DEG) return;
  const std::int32_t skip = skip_mark >= 0 && skip_mark == a.round_mark ? skip_mark : -1;
  constexpr float kClear = 0.3f;
  const float g0 = turn_gap(x, a, m, a.psi_target, a.turn_dir, skip);
  if (g0 >= kClear) return;
  float best_g = g0, best_psi = a.psi_target;
  bool best_is_target = true;
  for (std::int32_t k = 1; k <= 12; ++k) {
    const float frac = 1.0f - static_cast<float>(k) / 12.0f;
    const float psi = wrap_2pi(m.s.psi + e * frac);
    const float twa = wrap_pi(m.twd - psi);
    if (k < 12 && (std::fabs(twa) < m.theta_up - 2.0f * DEG || sgn(twa) != m.tack)) continue;
    const float g = turn_gap(x, a, m, psi, 0, skip);
    if (g >= kClear) {
      a.psi_target = psi;
      a.turn_dir = 0;
      return;
    }
    if (g > best_g) {
      best_g = g;
      best_psi = psi;
      best_is_target = false;
    }
  }
  const bool way_on = m.s.v >= 0.6f * polar_speed(a, m, max(std::fabs(m.twa), m.theta_up));
  if (std::fabs(m.twa) < HALF_PI && way_on && request_tack(x, a, m, AiTactic::Land, true)) return;
  if (!best_is_target) {
    a.psi_target = best_psi;
    a.turn_dir = 0;
  }
  a.let_fly = m.s.v > 0.5f && best_g < 0.0f;
}

// §6.4 the rounding check: the planned heading of a rounding, sailed from here with the turn the helm makes (the
// reaction time, then the radius law's rate), keeps the hull off the mark for 4 s. If not, the nearest heading that
// does, turning away from the mark (from the side it is on now: the rounding side, or the other for a boat on the
// wrong side of it) by up to 90°, and still sailable; false when none is (`away`: that direction, +1 clockwise).
bool rounding_track_check(AC& x, AB& a, const Me& m, const CourseObject& o, float& away) {
  const float clear = 0.3f;
  const float t_r = reaction_time(m.b.perf().dynamics);
  away = v_cross(dir(m.s.psi), v_sub(o.c, m.c)) > 0.0f ? 1.0f : -1.0f;  // on the left: away is clockwise
  Track own;
  own_track(m, a.psi_target, 0, false, Turn::heading, own, t_r);
  own.c.resize(41);
  own.psi.resize(41);
  if (!track_touches(x, a, own, o, clear)) return true;
  for (std::int32_t k = 1; k <= 18; ++k) {
    const float psi = wrap_2pi(a.psi_target + away * static_cast<float>(k) * 5.0f * DEG);
    const float twa = wrap_pi(m.twd - psi);
    if (std::fabs(twa) < m.theta_up - 2.0f * DEG) break;  // not sailable: the caller tacks or slows
    own_track(m, psi, 0, false, Turn::heading, own, t_r);
    own.c.resize(41);
    own.psi.resize(41);
    if (!track_touches(x, a, own, o, clear)) {
      a.psi_target = psi;
      return true;
    }
  }
  return false;
}


}  // namespace

bool avoid_objects(AC& x, AB& a, const Me& m, std::int32_t skip_mark) {
  a.obj_turn = false;
  if (a.man != Man::straight) return false;
  const float psi_in = a.psi_target;
  const bool turned = avoid_objects_plan(x, a, m, skip_mark);
  turn_check(x, a, m, skip_mark);
  a.obj_turn = turned || a.psi_target != psi_in;
  return a.obj_turn;
}

namespace {
bool avoid_objects_plan(AC& x, AB& a, const Me& m, std::int32_t skip_mark) {
  const float v = max(1.0f, m.s.v);
  const float reach = max(3.0f * m.L, 6.0f * v);
  // Along the track over the ground: the current sets the boat onto an object her heading would clear.
  const Vec2 f = cog_dir(a, m, a.psi_target);
  const bool cur = m.cur.x != 0.0f || m.cur.y != 0.0f;
  // A track over the ground back to the heading that makes it (ai.md §4.2).
  auto heading_of = [&](float track) { return cur ? cog_heading_for(a, m, track) : track; };
  float best_t = 1e30f;
  const CourseObject* hit = nullptr;
  float need = 0.0f;
  for (const CourseObject& o : x.course.objects) {
    const Vec2 d = v_sub(o.c, m.c);
    const float along = v_dot(d, f);
    if (along <= 0.0f || along > reach + o.r) continue;
    // The mark being rounded: only a collision course (the rounding circle keeps the planned clearance).
    float clear = o.mark == skip_mark ? (o.r + 0.5f * m.B) + 0.5f : (o.r + 0.5f * m.B) + (1.0f + 0.15f * m.L);
    // A committee or mark boat is long and flat-sided: the bow of a boat still turning onto the tangent reaches it
    // first, so keep another half length off.
    if (o.is_boat && o.mark != skip_mark) clear = clear + 0.5f * m.L;
    if (std::fabs(v_cross(f, d)) >= clear) continue;
    if (along < best_t) {
      best_t = along;
      hit = &o;
      need = clear;
    }
  }
  if (hit == nullptr && skip_mark >= 0 && skip_mark == a.round_mark) {
    // Clear of the straight line: the track through the turn must be too (the bow and stern sweep as she turns, and
    // she runs on before the turn takes hold).
    for (const CourseObject& o : x.course.objects) {
      if (o.mark != skip_mark || v_dist(o.c, m.c) > reach + o.r) continue;
      float away = 0.0f;
      if (rounding_track_check(x, a, m, o, away)) return false;
      hit = &o;
      need = (o.r + 0.5f * m.B) + 0.5f;
      best_t = 0.0f;
    }
  }
  if (hit == nullptr) return false;
  // Pass it on the side it already is on, by the tangent to the clearance circle; the mark being rounded on the
  // rounding side (port rounding: on the left), even when the planned heading has it a little on the other.
  const float dist = v_dist(m.c, hit->c);
  const float g = dist > need ? wm_asin(clamp(need / dist, 0.0f, 1.0f)) : HALF_PI;
  const float brg = bearing(m.c, hit->c);
  float side = v_cross(f, v_sub(hit->c, m.c)) > 0.0f ? 1.0f : -1.0f;  // > 0: object to the left
  const bool rounding_mark = hit->mark == skip_mark && skip_mark == a.round_mark;
  if (rounding_mark) side = a.round_sigma;
  float psi = heading_of(wrap_2pi(brg + side * g));
  float twa = wrap_pi(m.twd - psi);
  // Sailable from here without a tack or gybe: not above close-hauled and on the present tack.
  auto on_this_tack = [&](float t) { return std::fabs(t) >= m.theta_up - 2.0f * DEG && sgn(t) == m.tack; };
  // The mark being rounded is passed on its side only: tack (or gybe) away from it when that side cannot be made on
  // this tack. If the manoeuvre is not safe, past it on the other side when that is sailable on this tack, rather
  // than into it: the rounding then goes on round (the winding of §6.1 counts it), which costs less than a touch and
  // its turn. Only when neither is possible pinch and slow; slowing needs way on: a boat nearly stopped at the
  // mark keeps her sails drawing, or she could never steer away (ai.md §6.4).
  auto away_or_round = [&](bool gybe) {
    if (gybe ? request_gybe(x, a, m, AiTactic::Rounding, true) : request_tack(x, a, m, AiTactic::Rounding, true)) return;
    const float psi_o = heading_of(wrap_2pi(brg - side * g));
    if (on_this_tack(wrap_pi(m.twd - psi_o))) {
      // Only when the turn onto it keeps the hull off the mark: close to it, bearing away swings the bow into it.
      Track own;
      own_track(m, psi_o, 0, false, Turn::heading, own);
      own.c.resize(41);
      own.psi.resize(41);
      if (!track_touches(x, a, own, *hit, 0.3f)) {
        a.psi_target = psi_o;
        return;
      }
    }
    a.psi_target = heading_for(m.twd, m.tack * m.theta_up);
    // Slowing needs way on, and not with the stream setting her towards the mark, nor with the mark to leeward: a
    // slow boat drifts to leeward (boat.md §6.4), so either only carries her onto it, where she stops with no way to
    // steer off (WM-228). Pinching with the sails drawing she keeps her way and steerage.
    const bool mark_leeward = v_cross(dir(m.s.psi), v_sub(hit->c, m.c)) * m.tack > 0.0f;
    a.let_fly = m.s.v > 0.5f && !mark_leeward && v_dot(m.cur, v_sub(hit->c, m.c)) <= 0.0f;
  };
  if (rounding_mark && !on_this_tack(twa)) {
    away_or_round(std::fabs(twa) > HALF_PI && std::fabs(m.twa) > HALF_PI);
    return true;
  }
  if (rounding_mark) {
    // The tangent, and then the track through the turn onto it: the bow and stern sweep as she turns. When no
    // heading on this tack keeps the turn off the mark (a stream setting her onto it, ai.md §6.4), the same as a
    // side not on this tack: slowing there only lets the stream carry her onto it.
    a.psi_target = psi;
    float away = 0.0f;
    if (!rounding_track_check(x, a, m, *hit, away)) away_or_round(std::fabs(m.twa) > HALF_PI);
    return true;
  }
  // Not sailable from here: above close-hauled, or through the wind onto the other tack (close to the object the
  // tangent swings towards the beam; only a tack would reach it).
  auto unsailable = [&](float t) {
    return std::fabs(t) < m.theta_up - 2.0f * DEG || (sgn(t) != m.tack && std::fabs(t) < HALF_PI && m.tack != 0.0f);
  };
  if (unsailable(twa)) {
    // The other side.
    psi = heading_of(wrap_2pi(brg - side * g));
    twa = wrap_pi(m.twd - psi);
    if (unsailable(twa)) psi = heading_for(m.twd, m.tack * m.theta_up);
  }
  a.psi_target = psi;
  return true;
}
}  // namespace

void rules_overlay(AC& x, AB& a, const Me& m, Vec2 aim, bool obj_turn) {
  if (!x.race.rules_live() || m.rb.ghost) return;
  const std::size_t i = static_cast<std::size_t>(a.i);
  // §7.2 the keep-clear horizon of the level, longer by the time this boat takes to turn 60° at her speed beyond
  // what a 7 m sportsboat at 3 m/s takes (2.2 s), at most 6 s more: a big or slow boat turns late and slowly (wm21 at
  // 1.5 m/s: 9 s), so she starts keeping clear sooner and looks as far ahead when she picks her way (WM-250). The
  // speed is at least 0.6 of her polar speed on her course: a nearly stopped boat that kept clear of everyone in
  // sight would brake and stay stopped (a wm7 lay a minute and a half at the windward mark).
  const Dynamics& dyn = m.b.perf().dynamics;
  const float v_turn = max(max(0.5f, m.s.v), 0.6f * polar_speed(a, m, max(std::fabs(m.twa), m.theta_up)));
  const float t60 = reaction_time(dyn) + (PI / 3.0f) * dyn.turn_radius_full / v_turn;
  const float h_avoid = a.P.h_avoid + clamp(t60 - 2.2f, 0.0f, 6.0f);
  const std::int32_t K = std::max(kSamples, std::min(120, static_cast<std::int32_t>((h_avoid + 2.5f) / 0.1f)));
  std::int32_t B = -1;
  float best_ttc = 1e30f;
  bool emergency = false;
  bool r17 = false;
  static thread_local std::vector<std::int32_t> holds;
  holds.clear();
  for (const PairRecord* p : x.pairs_of[i]) {
    const std::int32_t j = p->i == a.i ? p->j : p->i;
    if (!x.race.racing(static_cast<std::size_t>(j))) continue;
    if (p->gap > 10.0f * m.L) continue;
    if (p->rule17_holder == a.i) r17 = true;
    // §6.1: entitled to mark-room from her, the rounding keeps its own circle and does not keep clear of her (within
    // her mark-room she is exonerated; steering away from the giver only pushes her onto the mark). Rule 14 stays:
    // an emergency when the giver is in breach and a contact is near.
    if (p->room_entitled == a.i && p->room_giver == j && p->room_mark >= 0) {
      if ((p->room_state == KcState::breach || p->kc_state == KcState::breach) && p->ttc < 1.5f) {
        emergency = true;
        if (p->ttc < best_ttc) {
          best_ttc = p->ttc;
          B = j;
        }
      }
      continue;
    }
    // Keeping clear (§7.2), or giving mark-room the engine says is not being given (§6.1): the same evaluation.
    const bool room_owed = p->room_giver == a.i && p->room_entitled == j && p->room_state != KcState::clear;
    if (p->kc_giver == a.i || room_owed) {
      const bool trig = room_owed || p->kc_state != KcState::clear || p->ttc < h_avoid;
      if (trig && p->ttc < best_ttc) {
        best_ttc = p->ttc;
        B = j;
      }
      if (trig && B < 0) B = j;
    } else if (p->kc_holder == a.i) {
      if (p->kc_state == KcState::breach && p->ttc < 1.5f) {
        emergency = true;
        if (p->ttc < best_ttc) {
          best_ttc = p->ttc;
          B = j;
        }
      } else if (p->gap < 5.0f * m.L) {
        holds.push_back(j);
      }
    }
  }
  const bool in_man = a.man != Man::straight;
  const bool rounding = a.tactic == AiTactic::Rounding && a.round_mark >= 0;  // the plan of this decision
  const bool active = B >= 0 || x.now < a.avoid_until;
  if (active && (!in_man || emergency) && a.man != Man::penalty) {
    if (B < 0) B = a.avoid_other;
    if (B >= 0 && x.race.racing(static_cast<std::size_t>(B))) {
      if (B >= 0 && (x.now >= a.avoid_until || a.avoid_other != B)) a.avoid_until = x.now + 1.5f;
      a.avoid_other = B;
      // Candidates (§7.2).
      std::vector<Candidate> cand;
      for (std::int32_t k = -8; k <= 8; ++k) {
        Candidate c;
        c.psi = wrap_2pi(m.s.psi + static_cast<float>(k) * 5.0f * DEG);
        cand.push_back(c);
      }
      const bool upwind = std::fabs(m.twa) < HALF_PI;
      if (!emergency && manoeuvre_checks(x, a, m, true)) {
        Candidate c;
        c.psi = heading_for(m.twd, -m.tack * (upwind ? m.theta_up : m.theta_dn));
        c.turn = static_cast<std::int8_t>(upwind ? m.tack : -m.tack);
        c.manoeuvre = true;
        cand.push_back(c);
      }
      {
        Candidate c;
        c.psi = m.s.psi;
        c.slow = true;
        cand.push_back(c);
      }
      static thread_local std::vector<std::size_t> nb;
      neighbours(x, a, m, 5.0f * m.L + 2.0f * x.r_hull[i], nb);
      static thread_local std::vector<Track> tr;
      if (tr.size() < nb.size()) tr.resize(nb.size());
      std::size_t kB = nb.size();
      for (std::size_t q = 0; q < nb.size(); ++q) {
        predict_ctrv(motion_of(x, nb[q]), K, tr[q], kSamples);
        if (static_cast<std::int32_t>(nb[q]) == B) kB = q;
      }
      static thread_local Track trB;
      if (kB == nb.size()) predict_ctrv(motion_of(x, static_cast<std::size_t>(B)), K, trB, kSamples);
      const Track& tB = kB < nb.size() ? tr[kB] : trB;
      const std::size_t jB = static_cast<std::size_t>(B);
      const float mg = margin(x);
      const float brg_aim = bearing(m.c, aim);
      const float V_ref = max(0.5f, polar_speed(a, m, std::fabs(wrap_pi(m.twd - a.psi_target))));
      const float vmc_ref = V_ref * wm_cos(wrap_pi(a.psi_target - brg_aim));
      const float brg_B = bearing(m.c, x.race.boat(jB).c);
      const std::vector<Vec2>& oh = hull(x, i);
      // The helm takes the class's reaction time to turn her (boat.md §5.9: the rudder's travel and the hull's yaw
      // lag): a big boat runs on almost a second before a turn takes hold (WM-250).
      const float t_react = reaction_time(m.b.perf().dynamics);
      // §7.6: a penalty turn broken off to keep clear goes on once clear, and the engine's tracker resets when she
      // turns back more than 20° (rules.md §9.3): turning back costs.
      auto turn_back_cost = [&](const Candidate& c) {
        if (!a.pen_broken || c.slow) return 0.0f;
        if (c.manoeuvre) return static_cast<float>(c.turn) * a.pen_dir < 0.0f ? 15.0f : 0.0f;
        return wrap_pi(c.psi - m.s.psi) * a.pen_dir < -15.0f * DEG ? 15.0f : 0.0f;
      };
      // The full evaluation of a candidate: false when it is ruled out (∞), else its cost.
      auto evaluate = [&](Candidate& c) -> bool {
        if (emergency && !c.slow) {
          // Never turn towards the other boat in an emergency.
          const float e = wrap_pi(c.psi - m.s.psi), eb = wrap_pi(brg_B - m.s.psi);
          if (std::fabs(e) > 1.0f * DEG && sgn(e) == sgn(eb)) return false;
        }
        static thread_local Track own;
        own_track(m, c.psi, c.turn, c.slow, !c.manoeuvre ? Turn::heading : (upwind ? Turn::tack : Turn::gybe), own,
                  t_react, K);
        if (!track_clear_of_objects(x, a, own)) return false;  // never into a mark or a committee boat
        const float gB = tracks_gap(hull(x, jB), x.r_hull[jB], tB, oh, x.r_hull[i], own, 0, K, 4.0f * m.L);
        if (gB < mg) return false;
        for (std::size_t q = 0; q < nb.size(); ++q) {
          if (q == kB) continue;
          if (tracks_gap(hull(x, nb[q]), x.r_hull[nb[q]], tr[q], oh, x.r_hull[i], own, 0, K, 0.5f) <= 0.0f) {
            return false;
          }
        }
        const float twa_c = wrap_pi(m.twd - c.psi);
        const float V = (c.slow ? m.b.let_fly_drive() : 1.0f) * polar_speed(a, m, std::fabs(twa_c));
        const float vmc = V * wm_cos(wrap_pi(c.psi - brg_aim));
        float cost = 20.0f / max(gB, 0.5f) + 4.0f * (vmc_ref - vmc) / V_ref + (c.manoeuvre ? 3.0f : 0.0f);
        // A new obligation: ending on port near a starboard boat.
        if (sgn(twa_c) < 0.0f && m.tack > 0.0f) {
          for (const std::size_t j : nb) {
            if (static_cast<std::int32_t>(j) == B) continue;
            if (wrap_pi(water_wind_clean(x.w.env(j)).from - x.w.boat(j).state().psi) >= 0.0f) {
              cost = cost + 10.0f;
              break;
            }
          }
        }
        if (emergency) cost = cost + 2.0f * std::fabs(wrap_pi(c.psi - x.w.boat(jB).state().psi));
        // §7.2: not onto the wrong side of the mark being rounded.
        if (rounding && !c.slow && into_rounding_mark(a, m, c.psi)) cost = cost + 30.0f;
        cost = cost + turn_back_cost(c);
        c.cost = cost;
        return true;
      };
      // The candidate held from an earlier decision (kept for 1.5 s unless it is ruled out) is evaluated first: when
      // it stands, no other is needed.
      Candidate* pick = nullptr;
      Candidate* keep = nullptr;
      if (x.now < a.avoid_hold) {
        // The last one that matches and is not ruled out (two may match when the held heading lies midway).
        for (std::size_t k = cand.size(); k-- > 0 && keep == nullptr;) {
          Candidate& c = cand[k];
          if (!c.manoeuvre && c.slow == a.avoid_slow && std::fabs(wrap_pi(c.psi - a.avoid_psi)) < 2.6f * DEG &&
              evaluate(c)) {
            keep = &c;
          }
        }
      }
      if (keep == nullptr) {
        // The cheapest candidate, taken in the order of a lower bound of the cost (the proximity term is at least
        // 20 / (4·L), the gap's cap) so the expensive track checks are skipped for candidates that cannot win. The
        // result is the same as evaluating all of them (ties go to the earlier candidate).
        static thread_local std::vector<std::pair<float, std::int32_t>> order;
        order.clear();
        const float prox_min = 20.0f / max(4.0f * m.L, 0.5f);
        for (std::size_t k = 0; k < cand.size(); ++k) {
          const Candidate& c = cand[k];
          const float twa_c = wrap_pi(m.twd - c.psi);
          const float V = (c.slow ? m.b.let_fly_drive() : 1.0f) * polar_speed(a, m, std::fabs(twa_c));
          const float vmc = V * wm_cos(wrap_pi(c.psi - brg_aim));
          float lb = prox_min + 4.0f * (vmc_ref - vmc) / V_ref + (c.manoeuvre ? 3.0f : 0.0f);
          if (emergency) lb = lb + 2.0f * std::fabs(wrap_pi(c.psi - x.w.boat(jB).state().psi));
          if (rounding && !c.slow && into_rounding_mark(a, m, c.psi)) lb = lb + 30.0f;
          lb = lb + turn_back_cost(c);
          order.push_back({lb - 1e-3f * (1.0f + std::fabs(lb)), static_cast<std::int32_t>(k)});
        }
        std::sort(order.begin(), order.end());
        std::int32_t pick_k = -1;
        for (const auto& [lb, k] : order) {
          if (pick != nullptr && lb > pick->cost) break;
          Candidate& c = cand[static_cast<std::size_t>(k)];
          if (!evaluate(c)) continue;
          if (pick == nullptr || c.cost < pick->cost || (c.cost == pick->cost && k < pick_k)) {
            pick = &c;
            pick_k = k;
          }
        }
      }
      if (keep != nullptr) pick = keep;
      if (pick == nullptr) {
        // Nothing clears: brake and turn away from her. A started boat stopped for more than 5 s keeps her sails
        // drawing instead, or she could never gather way to get clear (ai.md §7.2).
        a.let_fly = !(m.rb.started && a.slow_t > 5.0f);
        const float eb = wrap_pi(brg_B - m.s.psi);
        a.psi_target = wrap_2pi(m.s.psi - sgn(eb) * 30.0f * DEG);
        // Not into a course object (§6.4): a turn away that runs her onto a mark or a committee boat leaves her
        // pinned on it; then she holds her heading and brakes.
        static thread_local Track fb;
        own_track(m, a.psi_target, 0, true, Turn::heading, fb);
        if (!track_clear_of_objects(x, a, fb)) {
          own_track(m, m.s.psi, 0, true, Turn::heading, fb);
          if (track_clear_of_objects(x, a, fb)) a.psi_target = m.s.psi;
        }
        a.forced = true;
        a.tactic = emergency ? AiTactic::Emergency : AiTactic::KeepClear;
        return;
      }
      if (pick != keep) {
        a.avoid_hold = x.now + 1.5f;
        a.avoid_psi = pick->psi;
        a.avoid_slow = pick->slow;
      }
      a.tactic = emergency ? AiTactic::Emergency : AiTactic::KeepClear;
      a.forced = true;
      if (pick->manoeuvre) {
        if (upwind) start_tack(x, a, m, a.tactic);
        else start_gybe(x, a, m, a.tactic);
        return;
      }
      a.psi_target = pick->psi;
      a.let_fly = pick->slow && !(m.rb.started && a.slow_t > 5.0f);
      a.turn_dir = 0;
      return;
    }
  }
  // §7.4 hold course while a give-way boat is near; never into a course object (§6.4).
  if (a.man == Man::straight && !obj_turn) {
    for (const std::int32_t j : holds) {
      const float eb = wrap_pi(bearing(m.c, x.race.boat(static_cast<std::size_t>(j)).c) - m.s.psi);
      const float et = wrap_pi(a.psi_target - m.s.psi);
      // The way she turns: the long way round when the plan goes round (the helm's turn_dir, ai.cpp).
      const float dt = a.turn_dir != 0 && sgn(et) != static_cast<float>(a.turn_dir) && std::fabs(et) > 10.0f * DEG
                           ? static_cast<float>(a.turn_dir)
                           : sgn(et);
      if (dt == sgn(eb) && std::fabs(et) > 5.0f * DEG && a.tactic != AiTactic::Rounding) {
        a.psi_target = wrap_2pi(m.s.psi + dt * 5.0f * DEG);
      }
    }
  }
  // Rule 17: not above the proper course (rules.md §3.7).
  if (r17 && a.man == Man::straight && a.tactic != AiTactic::Rounding) {
    const float thR = std::fabs(wrap_pi(m.twd - bearing(m.c, aim)));
    float proper = thR;
    if (thR < m.theta_up) proper = m.theta_up;
    else if (thR > m.theta_dn) proper = m.theta_dn;
    const float twa_t = wrap_pi(m.twd - a.psi_target);
    if (std::fabs(twa_t) < proper - 5.0f * DEG) a.psi_target = heading_for(m.twd, sgn(twa_t) * (proper - 5.0f * DEG));
  }
}

}  // namespace wm::ai_detail
