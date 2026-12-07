// Sailing the course (ai.md §4, §6, §7.6, §8, §9, §10) and the decision dispatch.
#include <cmath>

#include "ai/ai_predict.h"
#include "ai/ai_steps.h"
#include "math/rng.h"

namespace wm::ai_detail {

namespace {

// §4.3: the class's measured tack (gybe) at this wind (AiPolar, §3.1): how long it takes, and what it costs in seconds
// of VMG.
float t_manoeuvre(const AB& a, const Me& m, bool tack) { return a.pol->man_time(m.tws, tack); }
float t_man_loss(const AB& a, const Me& m, bool tack) { return a.pol->man_loss(m.tws, tack); }

bool is_zone(AC& x, const Me& m, std::int32_t step) {
  const ResolvedCourse& co = x.course;
  if (step <= 0 || step >= static_cast<std::int32_t>(co.steps.size()) - 1) return false;
  const CourseStep& st = co.steps[static_cast<std::size_t>(step)];
  const float Z = x.race.zone_lengths() * m.L;
  for (const std::int32_t k : {st.marks[0], st.marks[1]}) {
    if (k >= 0 && v_dist(m.c, co.marks[static_cast<std::size_t>(k)].pos) < Z + m.L) return true;
  }
  return false;
}

// A mark or gate buoy target of the current step.
struct MarkTarget {
  bool is_mark = false;
  std::int32_t mark = -1;
  Vec2 M{0.0f, 0.0f};
  float sigma = 1.0f;  // +1 port rounding (anticlockwise), -1 starboard
  float rho = 0.0f;
  float phi = 0.0f, phi_done = 1.0f;  // the race's winding around this buoy and its target (race.md §5.1)
};

float rounding_radius(AC& x, AB& a, const Me& m, std::int32_t mark) {
  const ResolvedMark& rm = x.course.marks[static_cast<std::size_t>(mark)];
  std::int32_t n_in = 0;
  for (const PairRecord* p : x.pairs_of[static_cast<std::size_t>(a.i)]) {
    if (p->room_giver == a.i && p->room_mark == mark && p->room_entitled >= 0) ++n_in;
  }
  // The helm's reaction (boat.md §5.9): the boat runs on about |v| times the rudder's travel and the yaw lag before a
  // turn takes hold.
  const Dynamics& dy = m.b.perf().dynamics;
  const float lag = max(m.s.v, 0.0f) * reaction_time(dy);
  float rho = (((rm.radius + 0.5f * m.B) + a.P.c_lvl * m.B) + static_cast<float>(n_in) * (m.B + 1.0f)) + lag;
  // The current sets her sideways while she reacts and turns the first quarter (half of it, on average, towards
  // the mark).
  const float c = v_len(m.cur);
  if (c > 0.0f) {
    const float r_turn = radius_for_helm(dy, 0.6f);
    rho = rho + (0.5f * c) * (reaction_time(dy) + (HALF_PI * r_turn) / max(m.s.v, 1.0f));
  }
  // Not tighter than the boat can follow at the rounding's helm (the tack helm, boat.md §5.9 radius law).
  return max(rho, radius_for_helm(dy, 0.6f));
}

// §6.3 gate choice.
std::int32_t choose_gate(AC& x, AB& a, const Me& m, const CourseStep& st, std::int32_t step) {
  const ResolvedCourse& co = x.course;
  const Vec2 G0 = co.marks[static_cast<std::size_t>(st.marks[0])].pos;
  const Vec2 G1 = co.marks[static_cast<std::size_t>(st.marks[1])].pos;
  const float d_line = point_segment_dist(m.c, G0, G1);
  auto crowd = [&](Vec2 G, float r) {
    std::int32_t n = 0;
    for (std::size_t j = 0; j < x.w.boat_count(); ++j) {
      if (static_cast<std::int32_t>(j) == a.i || !x.race.racing(j)) continue;
      const RaceBoat& o = x.race.boat(j);
      if (o.next == step && v_dist(o.c, G) < r) ++n;
    }
    return n;
  };
  if (a.gate_step == step && d_line < 8.0f * m.L) {
    const Vec2 Gk = a.gate_buoy == 0 ? G0 : G1;
    if (crowd(Gk, 3.0f * m.L) < 3) return a.gate_buoy;
  }
  float best = 1e30f;
  std::int32_t pick = 0;
  const float V = max(0.5f, m.v_dn);
  for (std::int32_t k = 0; k < 2; ++k) {
    const Vec2 G = k == 0 ? G0 : G1;
    const float rho = rounding_radius(x, a, m, st.marks[k]);
    const float d = v_dist(m.c, G);
    const float tan_d = d > rho ? std::sqrt(d * d - rho * rho) : 0.0f;
    const float score = tan_d / V + 2.0f * static_cast<float>(crowd(G, 4.0f * m.L));
    if (score < best) {
      best = score;
      pick = k;
    }
  }
  a.gate_step = step;
  a.gate_buoy = pick;
  return pick;
}

MarkTarget mark_target(AC& x, AB& a, const Me& m) {
  MarkTarget t;
  const std::int32_t step = m.rb.next;
  const CourseStep& st = x.course.steps[static_cast<std::size_t>(step)];
  if (st.kind == StepKind::mark) {
    t.is_mark = true;
    t.mark = st.marks[0];
    t.sigma = st.sides[0] == Side::port ? 1.0f : -1.0f;
    t.phi = m.rb.phi[0];
    t.phi_done = m.rb.phi_done[0];
  } else if (st.kind == StepKind::gate) {
    const std::int32_t k = choose_gate(x, a, m, st, step);
    t.is_mark = true;
    t.mark = st.marks[k];
    t.sigma = st.sides[k] == Side::port ? 1.0f : -1.0f;
    t.phi = m.rb.phi[k];
    t.phi_done = m.rb.phi_done[k];
  } else {
    return t;
  }
  t.M = x.course.marks[static_cast<std::size_t>(t.mark)].pos;
  t.rho = rounding_radius(x, a, m, t.mark);
  return t;
}

// The target point after this step (for the exit heading and the sail plan).
Vec2 next_ref(AC& x, const Me& m) {
  const std::size_t k = static_cast<std::size_t>(m.rb.next) + 1;
  if (k < x.course.steps.size()) return x.course.steps[k].ref;
  return x.course.steps.back().ref;
}

// The exit heading of a rounding (§6.1): the VMG heading of the next leg if it is a beat or a run (the one reached
// first in the rounding direction), else the direct course.
float exit_heading(AC& x, const Me& m, const MarkTarget& t, float psi_tan) {
  const Vec2 N = next_ref(x, m);
  const float bN = bearing(t.M, N);
  const float thN = std::fabs(wrap_pi(m.twd - bN));
  float o1, o2;
  if (thN < m.theta_up + 3.0f * DEG) {
    o1 = heading_for(m.twd, m.theta_up);
    o2 = heading_for(m.twd, -m.theta_up);
  } else if (thN > m.theta_dn - 3.0f * DEG) {
    o1 = heading_for(m.twd, m.theta_dn);
    o2 = heading_for(m.twd, -m.theta_dn);
  } else {
    return bN;
  }
  // Remaining turn in the rounding direction (a port rounding turns anticlockwise: the heading decreases).
  const float r1 = t.sigma * wrap_pi(psi_tan - o1), r2 = t.sigma * wrap_pi(psi_tan - o2);
  if (r1 >= -0.3f && (r2 < -0.3f || r1 <= r2)) return o1;
  if (r2 >= -0.3f) return o2;
  return std::fabs(wrap_pi(o1 - bN)) < std::fabs(wrap_pi(o2 - bN)) ? o1 : o2;
}

// The point to pass a mark at on a beat or a run (the circle's side of the approach).
Vec2 pass_point(const MarkTarget& t, Vec2 d, float margin) {
  const Vec2 off = t.sigma > 0.0f ? right_of(d) : left_of(d);
  return v_add(t.M, v_scale(off, t.rho + margin));
}

// §6.1 inside the rounding circle's reach: orbit the circle in the rounding direction, aiming a little ahead on it,
// and leave on the exit heading once the rounding is nearly complete. The race's winding angle says how far round
// the boat is: a boat that came in on the wrong side is behind (φ small or negative) and simply orbits on, which
// takes her back the way she came and round, the way the winding test counts it.
bool round_mark(AC& x, AB& a, const Me& m, const MarkTarget& t) {
  a.round_mark = t.mark;
  a.round_M = t.M;
  a.round_sigma = t.sigma;
  a.round_rho = t.rho;
  a.tactic = AiTactic::Rounding;
  a.pend_tack = 0;  // the rounding decides its own tacks
  if (a.man == Man::tack) {
    // A tack in progress keeps its target (the new tack's close-hauled heading).
    a.psi_target = heading_for(m.twd, static_cast<float>(a.man_to) * m.theta_up);
    return true;
  }
  const float alpha = bearing(t.M, m.c);
  const float dist = v_dist(m.c, t.M);
  const float rem = t.phi_done - t.phi;  // winding still to go
  const float psi_tan = wrap_2pi(alpha - t.sigma * HALF_PI);
  // Guide: outside the circle the tangent point ahead in the rounding direction, inside it a point 55° ahead.
  Vec2 guide;
  if (dist > 1.15f * t.rho) {
    const float g = wm_acos(clamp(t.rho / dist, -1.0f, 1.0f));
    guide = v_add(t.M, v_scale(dir(wrap_2pi(alpha - t.sigma * g)), t.rho));
  } else {
    guide = v_add(t.M, v_scale(dir(wrap_2pi(alpha - t.sigma * 55.0f * DEG)), t.rho));
  }
  float psi = bearing(m.c, guide);
  const float psi_exit = exit_heading(x, m, t, psi_tan);
  // Nearly round: leave on the exit heading once the guide has turned past it.
  if (rem < 70.0f * DEG && t.sigma * wrap_pi(psi - psi_exit) <= 0.0f) psi = psi_exit;
  a.tactic = AiTactic::Rounding;
  a.dbg.aim = guide;
  float twa = wrap_pi(m.twd - psi);
  if (std::fabs(twa) < m.theta_up) {
    // Upwind of close-hauled: this tack if it carries round (moves in the rounding direction and passes the mark on
    // the required side by the circle's radius, or the mark is already behind), else beat to the guide point on
    // its laylines, so the tack comes where the other tack clears the mark.
    const float pc = heading_for(m.twd, m.tack * m.theta_up);
    const Vec2 to_m = v_sub(t.M, m.c);
    const Vec2 gc = cog_dir(a, m, pc);
    const bool clears = t.sigma * v_cross(gc, to_m) >= 0.9f * t.rho || v_dot(gc, to_m) < 0.0f;
    // This tack runs at the mark on the wrong side, close enough for the hull to touch it when she turns: tack
    // away now (ai.md §6.1), not when she is on top of it.
    const bool into = into_rounding_mark(a, m, pc);
    if (into && a.man == Man::straight && request_tack(x, a, m, AiTactic::Rounding, true)) {
      a.tactic = AiTactic::Rounding;
      return true;
    }
    if ((v_dot(gc, dir(psi_tan)) > 0.0f && clears) || a.man != Man::straight || dist <= 1.15f * t.rho) {
      a.psi_target = pc;
      return true;
    }
    // Beat to the pass point the approach uses (the upwind side by the circle and a half length), so a boat that
    // cannot lay the mark tacks away early and comes back on the layline, not at the mark.
    const Vec2 pp = pass_point(t, dir(a.twd_f), 0.5f * m.L);
    beat_run(x, a, m, pp, true, 0.0f, false);
    a.dbg.aim = pp;
    a.tactic = AiTactic::Rounding;
    return true;
  }
  if (a.man == Man::straight && sgn(twa) != m.tack) {
    // The other tack: a tack if the shorter turn passes head to wind and the boat has way on, else the turn goes
    // round the other way (through a gybe).
    const float e = wrap_pi(psi - m.s.psi);
    const float twa_mid = wrap_pi(m.twd - (m.s.psi + 0.5f * e));
    if (std::fabs(twa_mid) < HALF_PI) {
      if (m.s.v >= 0.6f * polar_speed(a, m, std::fabs(m.twa)) && request_tack(x, a, m, AiTactic::Rounding, true)) {
        a.tactic = AiTactic::Rounding;
        a.psi_target = heading_for(m.twd, -m.tack * max(m.theta_up, std::fabs(twa)));
        return true;
      }
      if (m.s.v >= 0.3f) {
        // The tack is not possible now: as close to the guide as this tack goes, and wait (a loop the long way
        // round near a mark and other boats is worse than a late tack).
        a.psi_target = heading_for(m.twd, m.tack * m.theta_up);
        return true;
      }
      a.turn_dir = static_cast<std::int8_t>(e > 0.0f ? -1 : 1);
    }
  }
  a.psi_target = psi;
  return true;
}

// §4.5 finish aim.
Vec2 finish_aim(AC& x, AB& a, const Me& m) {
  const CourseStep& st = x.course.steps.back();
  const Vec2 A = x.course.end_a(st), B = x.course.end_b(st);
  const Vec2 mid = v_mid(A, B);
  const float th = std::fabs(wrap_pi(m.twd - bearing(m.c, mid)));
  const bool beat = th < m.theta_up + 3.0f * DEG;
  const Vec2 AB_ = v_sub(B, A);
  const float len = max(1.0f, v_len(AB_));
  const float inset = min(0.45f, (m.L + m.B) / len);
  if (beat) {
    const Vec2 w = dir(a.twd_ref);
    const bool b_fav = v_dot(AB_, w) > 0.0f;
    const float u = b_fav ? 1.0f - inset : inset;
    return v_add(A, v_scale(AB_, u));
  }
  // The point of the line on the present course over ground, if well inside the ends.
  const Vec2 d = dir(m.b.outputs().cog);
  const float det = v_cross(d, AB_);
  if (std::fabs(det) > 1e-3f) {
    const Vec2 q = v_sub(A, m.c);
    const float s = v_cross(q, AB_) / det;
    const float u = v_cross(q, d) / det;
    if (s > 0.0f && u > inset && u < 1.0f - inset) return v_add(A, v_scale(AB_, u));
  }
  const float u0 = clamp(v_dot(v_sub(m.c, A), AB_) / (len * len), 1.0f / 3.0f, 2.0f / 3.0f);
  return v_add(A, v_scale(AB_, u0));
}

// §7.6 penalty turns. True while the turn owns the helm. The helm is the class's own: the one of its measured 360
// at this wind (AiPolar), the fastest of 0.6, 0.8 and full.
float penalty_helm(const AB& a, const Me& m) { return a.pol->pen_turn(m.tws).helm; }

// §7.6 the time to build speed on a reach (the penalty turn's entry, 90°) from her present speed to `v_to`, with the
// class's own acceleration law (boat.md §5.8: from rest the rate blends from accel_rest to accel at half the target
// speed), in steps of 0.5 s, at most 60 s.
float build_time(const AB& a, const Me& m, float v_to) {
  const float tws = max(0.5f, m.tws);
  const float th = AiPolar::kPenTwa;
  const std::int32_t front = a.pol->best_sail(tws, a.pol->theta_up(tws));
  const ConfigPerf* cp = m.b.perf().config_for(front);
  const float V = m.b.polar_at(tws, th, front) * m.scale;
  const float acc = m.b.accel_at(tws, th, front);
  const float acc_rest = cp != nullptr && cp->accel_rest.present ? cp->accel_rest.table.at(tws, th) : acc;
  float v = max(0.0f, m.s.v), t = 0.0f;
  while (v < v_to && v < V && t < 60.0f) {
    const float vb = 0.5f * V;
    const float aa = v < vb ? acc_rest + (acc - acc_rest) * (v / vb) : acc;
    v = v + max(aa, 0.002f) * 0.5f;
    t = t + 0.5f;
  }
  return t;
}

// The zone of mark k measured from the mark (rules.md §7.1): the race's zone length plus the mark's radius.
float zone_radius(AC& x, const Me& m, std::int32_t k) {
  float r = x.course.marks[static_cast<std::size_t>(k)].radius;
  for (const CourseObject& o : x.course.objects) {
    if (o.mark == k) r = o.r;
  }
  return x.race.zone_lengths() * m.L + r;
}

// Within `extra` metres of the zone of the step's marks.
bool near_zone(AC& x, const Me& m, std::int32_t step, float extra) {
  const ResolvedCourse& co = x.course;
  if (step <= 0 || step >= static_cast<std::int32_t>(co.steps.size()) - 1) return false;
  const CourseStep& st = co.steps[static_cast<std::size_t>(step)];
  for (const std::int32_t k : {st.marks[0], st.marks[1]}) {
    if (k >= 0 && v_dist(m.c, co.marks[static_cast<std::size_t>(k)].pos) < zone_radius(x, m, k) + 0.5f * m.L + extra) return true;
  }
  return false;
}

// A penalty turn from here in direction `dir` (+1 clockwise) keeps the hull out of the zones of the next mark and
// the last one rounded: the turn's circle (radius R, a margin for the speed it loses) stays clear of them.
bool turn_clear_of_zones(AC& x, const Me& m, std::int32_t next, float dir_, float R) {
  const ResolvedCourse& co = x.course;
  const Vec2 C = v_add(m.c, v_scale(right_of(dir(m.s.psi)), dir_ * 1.3f * R));
  for (const std::int32_t step : {next, m.rb.last_rounded}) {
    if (step <= 0 || step >= static_cast<std::int32_t>(co.steps.size()) - 1) continue;
    const CourseStep& st = co.steps[static_cast<std::size_t>(step)];
    for (const std::int32_t k : {st.marks[0], st.marks[1]}) {
      if (k >= 0 && v_dist(C, co.marks[static_cast<std::size_t>(k)].pos) < zone_radius(x, m, k) + 1.3f * R + 0.6f * m.L) {
        return false;
      }
    }
  }
  return true;
}

// §7.6 a penalty held back only by the zones, the boat outside the zone of the mark she is heading for: sail away
// from the marks whose zones are in the way (next and last rounded), on the present tack and not above close-hauled,
// until the turn's circle is clear of them. A few lengths away is quicker than rounding and going on.
bool penalty_room(AC& x, AB& a, const Me& m, std::int32_t next) {
  if (!a.pen_zone || a.man != Man::straight || near_zone(x, m, next, 0.0f)) return false;
  const ResolvedCourse& co = x.course;
  const float Z = x.race.zone_lengths() * m.L;
  Vec2 away{0.0f, 0.0f};
  for (const std::int32_t step : {next, m.rb.last_rounded}) {
    if (step <= 0 || step >= static_cast<std::int32_t>(co.steps.size()) - 1) continue;
    const CourseStep& st = co.steps[static_cast<std::size_t>(step)];
    for (const std::int32_t k : {st.marks[0], st.marks[1]}) {
      if (k < 0) continue;
      const Vec2 d = v_sub(m.c, co.marks[static_cast<std::size_t>(k)].pos);
      const float r = v_len(d);
      if (r < 3.0f * Z) away = v_add(away, v_scale(d, 1.0f / max(r, 1.0f)));
    }
  }
  if (v_len(away) < 1e-3f) return false;
  const float twa = wrap_pi(m.twd - compass(away));
  a.psi_target = heading_for(m.twd, m.tack * clamp(std::fabs(twa), m.theta_up, 170.0f * DEG));
  a.tactic = AiTactic::PenaltyTurn;
  a.dbg.aim = v_add(m.c, away);
  return true;
}

}  // namespace

bool into_rounding_mark(const AB& a, const Me& m, float psi) {
  const Vec2 to_m = v_sub(a.round_M, m.c);
  // Along the course over ground the heading makes (the current sets the boat on or off the mark).
  const Vec2 f = cog_dir(a, m, psi);
  const float lat = v_cross(f, to_m);
  return a.round_sigma * lat < 0.0f && v_dot(f, to_m) > 0.0f && std::fabs(lat) < a.round_rho + 0.5f * m.L &&
         v_len(to_m) < a.round_rho + 3.0f * m.L;
}

bool penalty_turns(AC& x, AB& a, const Me& m) {
  const BoatRules& br = m.br;
  a.dbg.pen_wait = 0;
  a.pen_prepare = false;
  a.pen_build = false;
  const std::int32_t held_block = a.pen_block;  // the last clear-water check's (checked twice a second)
  a.pen_block = -1;
  a.pen_zone = false;
  auto stop = [&]() {
    a.pen_on = false;
    a.helm_fixed = NAN;
    if (a.man == Man::penalty) a.man = Man::straight;
  };
  if (br.pending.empty() || !x.race.rules_live()) {
    if (a.pen_on) stop();
    a.pen_broken = false;
    return false;
  }
  // Entry penalties of a match race are taken after the gun (rules.md §9.6).
  const RuleCode r0 = br.pending.front().rule;
  if ((r0 == RuleCode::c_prep || r0 == RuleCode::c_entry) && !x.race.after_gun(x.n)) return false;
  const float h_pen = penalty_helm(a, m);
  const float R = radius_for_helm(m.b.perf().dynamics, h_pen);
  const std::int32_t next = m.rb.started ? m.rb.next : 0;
  // A turn counts anywhere in a fleet race; only a match race keeps it out of the zones (rules.md §9.3).
  const bool zones = x.race.race_type() == RaceType::match;
  // Pinned on an object (§6.5): get off it first; a turn there only wedges her against it.
  if (x.now < a.pin_until || a.pin_t >= 0.5f) {
    if (a.pen_on) stop();
    a.pen_prepare = true;
    return false;
  }
  // A boat taking a penalty keeps clear of all others (rule 21.2): the engine sees one coming into her (keep-clear
  // warning or breach, or contact within 2 s).
  auto kc_threat = [&]() {
    for (const PairRecord* p : x.pairs_of[static_cast<std::size_t>(a.i)]) {
      const std::int32_t j = p->i == a.i ? p->j : p->i;
      if (p->kc_giver == a.i && x.race.racing(static_cast<std::size_t>(j)) &&
          (p->kc_state != KcState::clear || p->ttc < 2.0f)) {
        return true;
      }
    }
    return false;
  };
  auto turn_on = [&](float d) {
    a.helm_fixed = (m.s.v < 0.0f ? -d : d) * h_pen;
    a.forced = true;
    a.tactic = AiTactic::PenaltyTurn;
    a.man = Man::penalty;
  };
  if (a.pen_on) {
    if (br.served > a.pen_served0) {
      stop();
      a.pen_broken = false;
      return false;
    }
    const float t = x.now - a.pen_t0;
    // Rule 21.2: she breaks the turn off and the keeping clear of §7.2 takes over, holding her heading rather than
    // turning back (rules_overlay): the engine's tracker does not reset while she keeps clear (rules.md §9.3), and
    // the turn goes on the same way once the threat has gone.
    if (kc_threat()) {
      stop();
      a.pen_broken = true;
      return false;
    }
    // In irons: stopped for 4 s. Give up this turn, build speed and start again.
    a.pen_stall_t = m.s.v < 0.3f ? a.pen_stall_t + 2.0f * DT : 0.0f;
    if (a.pen_stall_t > 4.0f || t > 120.0f ||
        (zones && (near_zone(x, m, next, -0.5f * m.L) || near_zone(x, m, m.rb.last_rounded, -0.5f * m.L)))) {
      stop();
      a.low_until = x.now + 5.0f;
      return false;
    }
    turn_on(a.pen_dir);
    // Downwind sail down first in a breeze.
    if (m.tws > 10.0f * KNOT && m.b.sails().spinnaker_flying() && !m.b.sails().busy()) x.w.drop_front(a.i);
    return true;
  }
  auto why = [&](AiPenWait reason) {  // the turn waits (for speed or clear water); the reason is for debugging
    a.dbg.pen_wait = reason;
    a.pen_prepare = true;
    return false;
  };
  if (a.man != Man::straight) return why(kPenManoeuvre);
  // A turn broken off to keep clear (rule 21.2) that the engine still counts: on with it the same way as soon as the
  // threat has gone, before the tracker's 3 s pause runs out (rules.md §9.3); only a boat in the way of the next few
  // seconds of the turn holds it back.
  const float done = br.turn_progress;
  if (a.pen_broken && (std::fabs(done) < 20.0f * DEG || (done > 0.0f ? 1.0f : -1.0f) != a.pen_dir)) a.pen_broken = false;
  if (a.pen_broken && !kc_threat() && m.s.v > 0.3f) {
    const float d = a.pen_dir;
    if (((x.n + static_cast<std::uint32_t>(a.i)) % 2u) == 0u &&
        penalty_turn_blocked(x, a, m, d, h_pen, 0.0f, 3.0f) == -1) {
      a.pen_on = true;
      a.pen_t0 = x.now;
      a.pen_stall_t = 0.0f;
      a.pen_served0 = br.served;
      a.pen_dir = d;
      a.pen_broken = false;
      turn_on(d);
      return true;
    }
    return why(kPenBoat);
  }
  // Direction: luff into a tack (turn towards the wind) from a beat or a reach, where the turn keeps its way through
  // the wind; from a run, bear away into a gybe (she comes up to a reach first unless short of time, below). In a
  // match race the turn only counts outside the zones of the next mark and the last one rounded: stay clear of them by
  // the turn's diameter, turning the other way if only that keeps the turn out of them. In a fleet race either way
  // counts: the other way when only that one is clear of the boats around.
  const float twa_abs = std::fabs(m.twa);
  const bool running = twa_abs > 110.0f * DEG;
  float dir_ = running ? -m.tack : m.tack;
  if (zones) {
    if (!turn_clear_of_zones(x, m, next, dir_, R)) dir_ = -dir_;
    if (!turn_clear_of_zones(x, m, next, dir_, R)) {
      a.pen_zone = true;
      return why(kPenZone);
    }
  }
  // The class's measured 360 at this wind (AiPolar: from a beam reach, at its own helm, at full speed and from half
  // and a fifth of it): how long the turn takes from her present speed, and how long building speed on a reach to
  // 0.85 of the measured entry speed and then turning takes. She builds speed first when that is quicker by more
  // than 2 s: a turn started slow takes much longer (wm21 in 6 kn: 40 s from full speed, 86 s from a fifth of it),
  // while a heavy boat gathers way slowly (WM-247). From a run, where the turn is slow, she comes up to a reach
  // first. Urgent once the time left to the deadline (the turn must be completed by then, rules.md §9.4) is short
  // against the quicker of the two, with a margin for the boats in the way; then only the zones, a minimum of way and
  // an immediate collision risk hold it back. With barely that time left she turns from whatever course.
  const AiPolar::PenTurn& pt = a.pol->pen_turn(m.tws);
  const float V0 = max(0.5f, pt.v0 * m.scale);
  const float t_now = a.pol->pen_time(m.tws, m.s.v / V0);
  const float t_built = build_time(a, m, 0.85f * V0) + a.pol->pen_time(m.tws, 0.85f);
  const float t_best = min(t_now, t_built);
  // With several penalties pending, each has its own deadline and they are taken one after the other: the k-th
  // (from 0) is done k + 1 turns from now at the earliest, so the slack is the least over them of the time left less
  // that many turns (a second penalty often comes seconds after the first, and waited for in turn it ran out).
  float slack = 1e9f;
  if (br.deadline_s >= 0.0f) {
    slack = br.deadline_s - t_best;
    const float t_serve = x.rules.params().t_serve;
    const std::size_t base = x.race.race_type() == RaceType::match ? 1u : 0u;
    for (std::size_t k = base + 1; k < br.pending.size(); ++k) {
      const float left = static_cast<float>(br.pending[k].tick) * DT + t_serve - static_cast<float>(x.n) * DT;
      slack = min(slack, left - static_cast<float>(k - base + 1) * t_best);
    }
  }
  const bool urgent = slack < t_best + 10.0f;
  const bool last_chance = slack < 5.0f;
  if (!last_chance && (running || t_built + 2.0f < t_now)) {
    a.pen_build = true;
    return why(running ? kPenSlow : kPenSlow2);
  }
  // The first boat in the way of a turn in direction d (urgent: inside its circle soon; else also within 3 L ahead).
  const Vec2 f = dir(m.s.psi);
  auto blocked_by = [&](float d) -> std::int32_t {
    // The turn's own track (the measured 360, slowed in proportion to her speed) against the boats around over its
    // first seconds, with half a length to spare unless urgent (a boat across the circle has gone by the time she
    // gets there; the whole circle clear of a fleet of big boats rarely comes in time). Not urgent, nobody within
    // 3 L ahead either.
    if (!urgent) {
      for (std::size_t j = 0; j < x.w.boat_count(); ++j) {
        if (static_cast<std::int32_t>(j) == a.i || !x.race.racing(j)) continue;
        const Vec2 cj = x.race.boat(j).c;
        if (v_dist(cj, m.c) < 3.0f * m.L + x.r_hull[j] && v_dot(v_sub(cj, m.c), f) > 0.0f) {
          return static_cast<std::int32_t>(j);
        }
      }
    }
    return penalty_turn_blocked(x, a, m, d, h_pen, urgent ? 0.0f : 0.5f * m.L, 0.0f);
  };
  if (!urgent) {
    if (x.now < a.low_until) return why(kPenLow);
    // Match race: not so close to the next zone that the turn could not be completed before it (about 20 s of
    // sailing).
    if (zones && next > 0 && next < static_cast<std::int32_t>(x.course.steps.size()) - 1 &&
        near_zone(x, m, next, 2.0f * R + 20.0f * max(1.0f, m.s.v))) {
      return why(kPenNextZone);
    }
  }
  // The clear-water check predicts every boat around; twice a second is enough (it costs the most of any check).
  if (((x.n + static_cast<std::uint32_t>(a.i)) % 10u) != 0u) {
    a.pen_block = held_block;
    return why(urgent ? kPenUrgentBoat : kPenBoat);
  }
  std::int32_t blk = blocked_by(dir_);
  if (blk != -1 && !zones && blocked_by(-dir_) == -1) {
    dir_ = -dir_;
    blk = -1;
  }
  if (blk != -1) {
    a.pen_block = blk >= 0 ? blk : -1;
    return why(urgent ? kPenUrgentBoat : kPenBoat);
  }
  a.pen_on = true;
  a.pen_t0 = x.now;
  a.pen_stall_t = 0.0f;
  a.pen_served0 = br.served;
  a.pen_dir = dir_;
  turn_on(dir_);
  return true;
}

namespace {

// The current at a point now (§3.5: the tidal stream is steady through a race and charted).
Vec2 current_at(AC& x, Vec2 p) { return x.w.wind().current(p.x, p.y, x.w.t_ms()); }

// The mean current over the segment from p to q: three samples (§4.3, §4.7).
Vec2 current_along(AC& x, Vec2 p, Vec2 q) {
  const Vec2 d = v_sub(q, p);
  Vec2 sum{0.0f, 0.0f};
  for (const float f : {1.0f / 6.0f, 0.5f, 5.0f / 6.0f}) sum = v_add(sum, current_at(x, v_add(p, v_scale(d, f))));
  return v_scale(sum, 1.0f / 3.0f);
}

// §4.7 the trend the race card's briefing gives (menus.md §1.3): the rotation of the wind's trend term from the gun
// to the gun plus the race's target time, as a rate (rad/s, + veer). The venue's known habit, not the wind itself.
float briefed_trend(AC& x) {
  const WindSettings& ws = x.w.wind().settings();
  if (ws.shift_trend_rate == 0.0f) return 0.0f;
  const float T = x.course.race.target_duration > 0.0f ? x.course.race.target_duration : 900.0f;
  const float t0 = x.created ? -x.race.race_time(0) : 0.0f;  // environment time at the gun, s
  auto trend = [&](float t) { return clamp(ws.shift_trend_rate * t, -ws.shift_trend_max, ws.shift_trend_max); };
  return (trend(t0 + T) - trend(t0)) / T;
}

// §4.7 the time to R by a route of two legs: tack `s` (+1 starboard) first, then the other tack on its layline, in
// the mean wind turning at the observed trend and the current along each leg. Negative when R cannot be reached
// that way (it lies outside the laylines from here).
float route_time(AC& x, const AB& a, const Me& m, Vec2 R, bool beat, float s, float V) {
  const float th = beat ? m.theta_up : m.theta_dn;
  const float r = a.P.trend ? briefed_trend(x) : 0.0f;
  const Vec2 d = v_sub(R, m.c);
  Vec2 c1 = m.cur, c2 = current_at(x, R);
  c2 = v_scale(v_add(c1, c2), 0.5f);
  float T1 = 0.0f, T2 = 0.0f;
  for (std::int32_t it = 0; it < 2; ++it) {
    const float tw1 = a.twd_ref + r * (0.5f * T1);
    const float tw2 = a.twd_ref + r * (T1 + 0.5f * T2);
    const Vec2 g1 = v_add(v_scale(dir(heading_for(tw1, s * th)), V), c1);
    const Vec2 g2 = v_add(v_scale(dir(heading_for(tw2, -s * th)), V), c2);
    const float det = v_cross(g1, g2);
    if (std::fabs(det) < 1e-3f) return -1.0f;
    T1 = v_cross(d, g2) / det;
    T2 = v_cross(g1, d) / det;
    if (T1 < 0.0f || T2 < 0.0f) return -1.0f;
    if (it == 0) {
      const Vec2 I = v_add(m.c, v_scale(g1, T1));
      c1 = current_along(x, m.c, I);
      c2 = current_along(x, I, R);
    }
  }
  return T1 + T2;
}

// §8: the source's peak blanket loss scaled to the threshold.
float bad_threshold(AC& x, std::int32_t src) {
  const wm::Boat& b = x.w.boat(static_cast<std::size_t>(src));
  const WindShadowParams& p = b.perf().dynamics.wind_shadow;
  return 0.35f * (b.sails().spinnaker_flying() ? p.blanket_depth_spinnaker : p.blanket_depth);
}

// §9 cover (a match race leader): returns true (and tacks or gybes) when covering asks for it now.
bool cover(AC& x, AB& a, const Me& m, bool beat) {
  if (!a.P.cover || x.race.race_type() != RaceType::match) return false;
  const std::size_t i = static_cast<std::size_t>(a.i);
  std::int32_t opp = -1;
  for (std::size_t j = 0; j < x.w.boat_count() && j < 2; ++j) {
    if (j != i && x.race.racing(j)) opp = static_cast<std::int32_t>(j);
  }
  if (opp < 0) return false;
  const RaceBoat& o = x.race.boat(static_cast<std::size_t>(opp));
  if (!(o.next == m.rb.next && o.D > m.rb.D && o.D - m.rb.D < 12.0f * m.L)) return false;
  const wm::Boat& ob = x.w.boat(static_cast<std::size_t>(opp));
  const float otwa = wrap_pi(water_wind_clean(x.w.env(static_cast<std::size_t>(opp))).from - ob.state().psi);
  const std::int8_t otk = static_cast<std::int8_t>(sgn(otwa));
  if (a.cover_opp != opp) {
    a.cover_opp = opp;
    a.opp_tack_prev = otk;
    a.opp_other_t = 0.0f;
  }
  if (otk != a.opp_tack_prev) a.opp_tacked_at = x.now;
  a.opp_tack_prev = otk;
  const bool other = otk != static_cast<std::int8_t>(m.tack);
  a.opp_other_t = other ? a.opp_other_t + 2.0f * DT : 0.0f;
  const float gap = v_dist(m.c, x.race.boat(static_cast<std::size_t>(opp)).c);
  const bool tight = beat && gap < 5.0f * m.L;
  bool want = false;
  if (tight) want = other && x.now - a.opp_tacked_at < 2.0f && std::fabs(otwa) > 20.0f * DEG;
  if (!want) want = other && a.opp_other_t >= 10.0f;
  if (!want) return false;
  if (beat) return request_tack(x, a, m, AiTactic::Cover, false);
  return request_gybe(x, a, m, AiTactic::Cover, false);
}

// §8 bad air: true when an escape is running or started.
bool bad_air(AC& x, AB& a, const Me& m, Leg leg) {
  // The source of the tick's strongest shadow; the smoothed deficit outlasts it at the blanket's edges, so the last
  // one seen stands in while there is none.
  std::int32_t src = m.env.shadow_source;
  if (src >= 0) a.bad_last = src;
  else src = a.bad_last;
  if (x.now < a.foot_until) {
    if (a.d_f < 0.3f * (a.bad_src >= 0 ? bad_threshold(x, a.bad_src) : 0.08f)) a.foot_until = -1e9f;
  }
  const bool prestart_end = x.t_race > -10.0f && x.t_race < 0.0f;
  if (src < 0 || prestart_end || is_zone(x, m, m.rb.next)) {
    a.bad_t = 0.0f;
    return x.now < a.foot_until;
  }
  const float d_bad = bad_threshold(x, src);
  const bool near = v_dist(m.c, x.race.boat(static_cast<std::size_t>(src)).c) <= 8.0f * m.L;
  a.bad_t = (a.d_f >= d_bad && near) ? a.bad_t + 2.0f * DT : 0.0f;
  if (a.bad_t < a.P.badair_react) return x.now < a.foot_until;
  a.bad_t = 0.0f;
  a.bad_src = src;
  AiBadAirRecord rec;
  rec.tick = x.n;
  rec.d_at = a.d_f;
  a.tel.bad_air.push_back(rec);
  a.tactic = AiTactic::BadAir;
  const Vec2 cs = x.race.boat(static_cast<std::size_t>(src)).c;
  const Vec2 f = dir(m.s.psi);
  const float lat = v_cross(f, v_sub(cs, m.c));  // > 0: source to the left
  const bool src_leeward = lat * m.tack > 0.0f;  // starboard tack: leeward is to the left
  const bool src_ahead = v_dot(v_sub(cs, m.c), f) > 0.0f;
  if (leg == Leg::beat) {
    // Tack unless a starboard boat would have to be ducked on the new tack.
    bool duck = false;
    if (m.tack > 0.0f) {
      const float psi_new = heading_for(m.twd, -m.theta_up);
      for (std::size_t j = 0; j < x.w.boat_count(); ++j) {
        if (static_cast<std::int32_t>(j) == a.i || !x.race.racing(j)) continue;
        const Vec2 cj = x.race.boat(j).c;
        if (v_dist(cj, m.c) > 5.0f * m.L) continue;
        const float tj = wrap_pi(water_wind_clean(x.w.env(j)).from - x.w.boat(j).state().psi);
        if (tj >= 0.0f && std::fabs(tj) < HALF_PI && v_dot(v_sub(cj, m.c), dir(psi_new)) > -m.L) duck = true;
      }
    }
    if (!duck && request_tack(x, a, m, AiTactic::BadAir, false)) return true;
    a.foot_until = x.now + 20.0f;
    bool clear_windward = true;
    for (std::size_t j = 0; j < x.w.boat_count(); ++j) {
      if (static_cast<std::int32_t>(j) == a.i || !x.race.racing(j)) continue;
      const Vec2 dj = v_sub(x.race.boat(j).c, m.c);
      if (v_len(dj) < 3.0f * m.L && v_cross(f, dj) * m.tack < 0.0f) clear_windward = false;
    }
    a.foot_delta = (src_leeward && src_ahead && clear_windward) ? 3.0f * DEG : -5.0f * DEG;
    return true;
  }
  if (leg == Leg::run) {
    if (request_gybe(x, a, m, AiTactic::BadAir, false)) return true;
    a.foot_until = x.now + 20.0f;
    a.foot_delta = 10.0f * DEG;
    return true;
  }
  a.foot_until = x.now + 20.0f;
  a.foot_delta = src_leeward ? -10.0f * DEG : 10.0f * DEG;
  return true;
}

// §8 on a reach: head up or bear away 10° out of the shadow (the TWA change is kept within close-hauled).
void reach_bad_air(AC& x, AB& a, const Me& m) {
  if (a.man != Man::straight) return;
  (void)bad_air(x, a, m, Leg::reach);
  if (x.now >= a.foot_until) return;
  const float twa = wrap_pi(m.twd - a.psi_target);
  const float t2 = max(m.theta_up, std::fabs(twa) - a.foot_delta);
  a.psi_target = heading_for(m.twd, sgn(twa) * min(t2, 175.0f * DEG));
}

// §6.2 sails: returns the planned sail requests to the world.
void sails(AC& x, AB& a, const Me& m, bool has_mark, const MarkTarget& t, Leg leg) {
  const Sails& sl = m.b.sails();
  if (sl.busy()) {
    a.change_t = 0.0f;
    return;
  }
  const std::int32_t cur = sl.front();
  const float tws = m.tws;
  const float twa_now = std::fabs(m.twa);
  float leg_twa = twa_now;
  if (leg == Leg::beat) leg_twa = m.theta_up;
  else if (leg == Leg::run) leg_twa = m.theta_dn;
  const std::int32_t want = a.pol->best_sail(tws, leg_twa);
  auto t_peel = [&](std::int32_t to, std::int32_t from, float twa_abs) {
    float t = 0.0f;
    const PerfData& p = m.b.perf();
    if (to >= 0 && p.sails[static_cast<std::size_t>(to)].has_handling) {
      const SailHandling& h = p.sails[static_cast<std::size_t>(to)].handling;
      t = (t + h.prepare_hoist_time.at(tws, twa_abs)) + h.hoist_time.at(tws, twa_abs);
    }
    if (from >= 0 && p.sails[static_cast<std::size_t>(from)].has_handling) {
      const SailHandling& h = p.sails[static_cast<std::size_t>(from)].handling;
      t = (t + h.prepare_drop_time.at(tws, twa_abs)) + h.drop_time.at(tws, twa_abs);
    }
    return t;
  };
  auto request = [&](std::int32_t s) {
    if (s == cur) return;
    if (s < 0) x.w.drop_front(a.i);
    else x.w.hoist(a.i, s);
    a.tel.sail_changes = a.tel.sail_changes + 1;
    a.change_t = 0.0f;
  };
  // Drop before the rounding: the next leg's sail when its peel needs the approach.
  if (has_mark) {
    const Vec2 N = next_ref(x, m);
    const float thN = std::fabs(wrap_pi(m.twd - bearing(t.M, N)));
    float twaN = thN;
    if (thN < m.theta_up + 3.0f * DEG) twaN = m.theta_up;
    else if (thN > m.theta_dn - 3.0f * DEG) twaN = m.theta_dn;
    const std::int32_t wantN = a.pol->best_sail(tws, twaN);
    if (wantN != cur && twaN < twa_now + 5.0f * DEG) {
      const float d = max(0.0f, v_dist(m.c, t.M) - t.rho);
      // closing on the mark over the ground (the current sets her on or off it): a kite still up after the rounding
      // flogs (boat.md §5.8), so the peel is timed by the ground speed toward the mark, not the water speed
      const Vec2 to_m = v_unit(v_sub(t.M, m.c), dir(m.s.psi));
      const Vec2 vg = v_add(v_scale(dir(m.s.psi), max(0.0f, m.s.v)), m.cur);
      const float V = max(1.0f, max(m.s.v, v_dot(vg, to_m)));
      if (d <= V * (t_peel(wantN, cur, twa_now) + a.P.drop_lead)) {
        request(wantN);
        return;
      }
    }
  }
  if (want == cur) {
    a.change_t = 0.0f;
    return;
  }
  // After a rounding: 1 L past the mark and borne away to where the new sail is faster.
  const float v_cur = a.pol->speed_with(tws, twa_now, cur), v_new = a.pol->speed_with(tws, twa_now, want);
  const std::int32_t last = m.rb.last_rounded;
  bool just_rounded = false;
  if (last > 0 && last < static_cast<std::int32_t>(x.course.steps.size()) - 1) {
    const CourseStep& ls = x.course.steps[static_cast<std::size_t>(last)];
    for (const std::int32_t k : {ls.marks[0], ls.marks[1]}) {
      if (k < 0) continue;
      const float d = v_dist(m.c, x.course.marks[static_cast<std::size_t>(k)].pos);
      if (d < 8.0f * m.L) just_rounded = true;
      if (d < m.L + x.course.marks[static_cast<std::size_t>(k)].radius) return;  // not yet 1 L past
    }
  }
  if (just_rounded) {
    if (v_new > v_cur) request(want);
    return;
  }
  // A change on the leg: 3 % faster for 5 s and the leg long enough.
  if (v_new >= 1.03f * v_cur) a.change_t = a.change_t + 2.0f * DT;
  else a.change_t = 0.0f;
  if (a.change_t >= 5.0f) {
    const float remain = has_mark ? v_dist(m.c, t.M) / max(1.0f, m.s.v) : 1e9f;
    if (remain >= t_peel(want, cur, twa_now) + 10.0f) request(want);
  }
}

}  // namespace

Me me_of(AC& x, AB& a) {
  const std::size_t i = static_cast<std::size_t>(a.i);
  const wm::Boat& b = x.w.boat(i);
  const BoatState& s = b.state();
  const EnvAtBoat& env = x.w.env(i);
  static const RaceBoat kNoRace;
  static const BoatRules kNoRules;
  const bool cr = x.created;
  Me m{b,
       s,
       cr ? x.race.boat(i) : kNoRace,
       cr ? x.rules.boat(i) : kNoRules,
       env,
       {s.pos_x, s.pos_y},
       b.perf().dynamics.loa,
       b.perf().dynamics.bwl,
       a.tws_f,
       a.twd_f,
       0.0f,
       1.0f,
       0.7f,
       2.6f,
       0.0f,
       0.0f,
       b.controls().performance_scale,
       {env.current_x, env.current_y}};
  if (cr) {
    m.L = m.rb.L;
    m.B = m.rb.B;
  }
  m.twa = wrap_pi(m.twd - s.psi);
  m.tack = sgn(m.twa);
  const float tws = max(m.tws, 0.5f);
  m.theta_up = a.pol->theta_up(tws);
  m.theta_dn = a.pol->theta_dn(tws);
  m.v_up = a.pol->v_up(tws) * m.scale;
  m.v_dn = a.pol->v_dn(tws) * m.scale;
  return m;
}

float polar_speed(const AB& a, const Me& m, float twa_abs) { return a.pol->speed(max(m.tws, 0.5f), twa_abs) * m.scale; }

float cog_heading(const Me& m, float brg, float speed) {
  // Solve for the heading whose water track plus the current points along `brg`: the cross-track part of the
  // current is cancelled by the boat's velocity.
  const Vec2 u = dir(brg);
  const float cross = v_cross(u, m.cur);  // current to the left of the track (> 0)
  const float V = max(0.5f, speed);
  const float s = clamp(-cross / V, -0.7f, 0.7f);
  return wrap_2pi(brg - wm_asin(s));
}

Vec2 cog_dir(const AB& a, const Me& m, float psi) {
  if (m.cur.x == 0.0f && m.cur.y == 0.0f) return dir(psi);
  const float V = max(m.s.v, 0.8f * polar_speed(a, m, max(std::fabs(wrap_pi(m.twd - psi)), m.theta_up)));
  return v_unit(v_add(v_scale(dir(psi), V), m.cur), dir(psi));
}

float cog_heading_for(const AB& a, const Me& m, float brg) {
  // The boat's speed through the water on that course: at least most of the polar speed, since she is about to
  // sail it. A slow boat's own speed would turn the correction into the wind and keep her slow.
  const float twa = std::fabs(wrap_pi(m.twd - brg));
  return cog_heading(m, brg, max(m.s.v, 0.8f * polar_speed(a, m, max(twa, m.theta_up))));
}

bool manoeuvre_checks(AC& x, AB& a, const Me& m, bool forced) {
  if (a.man != Man::straight) return false;
  if (!forced) {
    if (x.now - a.last_man < a.P.t_cool) return false;
    if (m.s.v < 0.6f * polar_speed(a, m, std::fabs(m.twa))) return false;
    if (holding_course(x, a, m)) return false;
  }
  return true;
}

void start_tack(AC& x, AB& a, const Me& m, AiTactic why) {
  a.man = Man::tack;
  a.man_t0 = x.now;
  a.man_from = static_cast<std::int8_t>(m.tack);
  a.man_to = static_cast<std::int8_t>(-m.tack);
  a.man_passed = false;
  a.irons_t = 0.0f;
  a.irons_until = -1e9f;
  a.last_man = x.now;
  a.pend_tack = 0;
  a.foot_until = -1e9f;
  a.tactic = why;
  a.dbg.man_why = why;
  a.turn_dir = static_cast<std::int8_t>(m.tack);
  a.psi_target = heading_for(m.twd, -m.tack * m.theta_up);
}

void start_gybe(AC& x, AB& a, const Me& m, AiTactic why) {
  a.man = Man::gybe;
  a.man_t0 = x.now;
  a.man_from = static_cast<std::int8_t>(m.tack);
  a.man_to = static_cast<std::int8_t>(-m.tack);
  a.last_man = x.now;
  a.foot_until = -1e9f;
  a.tactic = why;
  a.dbg.man_why = why;
  a.turn_dir = static_cast<std::int8_t>(-m.tack);
  a.psi_target = heading_for(m.twd, -m.tack * m.theta_dn);
}

bool request_tack(AC& x, AB& a, const Me& m, AiTactic why, bool forced) {
  if (!manoeuvre_checks(x, a, m, forced)) return false;
  const float psi_new = heading_for(m.twd, -m.tack * m.theta_up);
  if (!tack_safe(x, a, m, psi_new, false)) return false;
  // §10: slow entry, first sail 5° lower for up to 8 s (unless forced).
  const float V = polar_speed(a, m, std::fabs(m.twa));
  if (!forced && m.s.v < 0.6f * V) {
    if (a.pend_tack == 0) {
      a.pend_tack = static_cast<std::int8_t>(-m.tack);
      a.pend_reason = why;
      a.low_until = x.now + 8.0f;
    }
    return true;
  }
  start_tack(x, a, m, why);
  return true;
}

bool request_gybe(AC& x, AB& a, const Me& m, AiTactic why, bool forced) {
  if (!manoeuvre_checks(x, a, m, forced)) return false;
  const float psi_new = heading_for(m.twd, -m.tack * m.theta_dn);
  if (!tack_safe(x, a, m, psi_new, true)) return false;
  start_gybe(x, a, m, why);
  return true;
}

void beat_run(AC& x, AB& a, const Me& m, Vec2 R, bool beat, float mlay, bool triggers) {
  const float th = beat ? m.theta_up : m.theta_dn;
  const float Vp = max(0.5f, beat ? m.v_up : m.v_dn);
  if (a.man == Man::tack || a.man == Man::gybe) {
    a.psi_target = heading_for(m.twd, static_cast<float>(a.man_to) * (a.man == Man::tack ? m.theta_up : m.theta_dn));
    return;
  }
  const float tk = m.tack;
  const float psi_cur = heading_for(m.twd, tk * th), psi_oth = heading_for(m.twd, -tk * th);
  // The present tack's track takes the current here; the layline through R the mean current between here and R
  // (§4.3: the stream at the mark and across the course, from the chart).
  const bool has_cur = m.cur.x != 0.0f || m.cur.y != 0.0f;
  const Vec2 cur_lay = has_cur ? current_along(x, m.c, R) : m.cur;
  const Vec2 u = v_unit(v_add(v_scale(dir(psi_cur), Vp), m.cur), dir(psi_cur));
  const Vec2 vv = v_unit(v_add(v_scale(dir(psi_oth), Vp), cur_lay), dir(psi_oth));
  const Vec2 d = v_sub(R, m.c);
  const float det = v_cross(u, vv);
  bool lay = false;
  float A_ = 1e9f, B_ = 1e9f;
  if (std::fabs(det) > 1e-3f) {
    A_ = v_cross(d, vv) / det;
    B_ = v_cross(u, d) / det;
    if (B_ < 0.0f) {
      // The point is to leeward of this tack's course: sail straight at it (current corrected).
      float psi = cog_heading_for(a, m, bearing(m.c, R));
      const float twa = wrap_pi(m.twd - psi);
      if (beat && std::fabs(twa) < th) psi = psi_cur;
      if (!beat && std::fabs(twa) > th) psi = psi_cur;
      a.psi_target = psi;
      // §8 bad air here too (a run laying the gate, a beat laying the mark): the check runs on every beat and run.
      if (bad_air(x, a, m, beat ? Leg::beat : Leg::run) && a.man != Man::straight) return;
      if (x.now < a.foot_until) {
        const float tw = wrap_pi(m.twd - a.psi_target);
        const float t2 = clamp(std::fabs(tw) - a.foot_delta, m.theta_up, 175.0f * DEG);
        a.psi_target = heading_for(m.twd, sgn(tw) * t2);
      }
      return;
    }
    const float trigger = 0.5f * Vp * t_manoeuvre(a, m, beat) - mlay * m.L;
    lay = A_ <= trigger;
  }
  // A pending slow-entry tack.
  if (a.pend_tack != 0) {
    if (a.pend_tack == static_cast<std::int8_t>(tk) || x.now > a.low_until ||
        m.s.v >= 0.8f * polar_speed(a, m, std::fabs(m.twa))) {
      const bool go = a.pend_tack != static_cast<std::int8_t>(tk);
      const AiTactic why = a.pend_reason;
      a.pend_tack = 0;
      if (go && a.man == Man::straight) {
        if (beat) start_tack(x, a, m, why);
        else start_gybe(x, a, m, why);
        return;
      }
    } else {
      a.psi_target = heading_for(m.twd, tk * (th + (beat ? 5.0f : -5.0f) * DEG));
      return;
    }
  }
  if (lay) {
    a.tactic = AiTactic::Layline;
    if (beat ? request_tack(x, a, m, AiTactic::Layline, true) : request_gybe(x, a, m, AiTactic::Layline, true)) return;
  } else if (triggers) {
    auto man = [&](AiTactic why) {
      return beat ? request_tack(x, a, m, why, false) : request_gybe(x, a, m, why, false);
    };
    // §4.4, §9: a match-race leader's cover yields only to laylines and rules avoidance.
    const bool match_cover = x.race.race_type() == RaceType::match;
    if (match_cover && cover(x, a, m, beat)) return;
    const Vec2 w = dir(a.twd_ref);
    const float e = v_cross(w, v_sub(m.c, R));
    const float D_axis = beat ? v_dot(d, w) : -v_dot(d, w);
    const float Wc = max(4.0f * m.L, min(0.35f * D_axis, 500.0f));
    const float away = v_cross(w, dir(m.b.outputs().cog)) * e;
    const float brg_R = bearing(m.c, R);
    const bool headed = a.P.shifts && a.shift * sgn(wrap_pi(psi_cur - brg_R)) > 0.0f &&
                        std::fabs(a.shift) >= (beat ? a.P.h_up : a.P.h_dn);
    a.headed_t = headed ? a.headed_t + 2.0f * DT : 0.0f;
    const bool not_overstand = A_ > 0.0f && B_ > 0.0f;
    // §4.7 stream and trend: the two routes to R (this tack first, or the other tack now), once a second.
    bool stay = false;
    if (a.P.route_margin > 0.0f) {
      if (((x.n + static_cast<std::uint32_t>(a.i)) % 20u) == 0u) {
        const float t_cur = route_time(x, a, m, R, beat, tk, Vp);
        const float t_oth = route_time(x, a, m, R, beat, -tk, Vp);
        if (t_cur > 0.0f && t_oth > 0.0f) {
          // Tack when the other tack first is quicker by the margin and a tack; stay (no corridor, shift or
          // pressure tacks) while this tack first is quicker by 3 s.
          const float thr = a.P.route_margin * t_cur + 1.0f;
          a.route_gain = t_cur - (t_oth + t_man_loss(a, m, beat));
          a.route_t = a.route_gain > thr ? a.route_t + 1.0f : 0.0f;
          a.route_stay = t_oth - t_cur > 3.0f;
        } else {
          a.route_gain = 0.0f;
          a.route_t = 0.0f;
          a.route_stay = false;
        }
      }
      stay = a.route_stay;
      if (a.route_t >= 3.0f && not_overstand && man(AiTactic::Pressure)) return;
    }
    if (!stay) {
      if (std::fabs(e) >= Wc && away > 0.0f && man(AiTactic::Corridor)) return;
      if (a.headed_t >= 6.0f && not_overstand && man(AiTactic::Shift)) return;
    }
    if (!match_cover && cover(x, a, m, beat)) return;
  }
  // §8 bad air on every beat and run (the zones excluded inside), also close to the mark.
  if (bad_air(x, a, m, beat ? Leg::beat : Leg::run) && a.man != Man::straight) return;
  // Speed build (§4.3) and footing out of bad air (§8).
  const float Vt = polar_speed(a, m, th);
  if (m.s.v < 0.85f * Vt) a.speed_build = true;
  if (m.s.v > 0.92f * Vt) a.speed_build = false;
  float twa_t = th;
  if (a.speed_build) twa_t = beat ? th + 4.0f * DEG : th - 4.0f * DEG;
  if (x.now < a.foot_until) twa_t = twa_t - a.foot_delta;
  if (x.now < a.low_until && a.pend_tack == 0 && beat) twa_t = max(twa_t, th + 5.0f * DEG);
  a.psi_target = heading_for(m.twd, tk * twa_t);
}

void sail_to_point(AC& x, AB& a, const Me& m, Vec2 p) {
  const float brg = bearing(m.c, p);
  const float th = std::fabs(wrap_pi(m.twd - brg));
  if (th < m.theta_up + 3.0f * DEG && v_dist(m.c, p) > 2.0f * m.L) {
    beat_run(x, a, m, p, true, 0.0f, false);
    return;
  }
  if (a.man == Man::tack) {
    a.psi_target = heading_for(m.twd, static_cast<float>(a.man_to) * m.theta_up);
    return;
  }
  float psi = cog_heading_for(a, m, brg);
  const float twa = wrap_pi(m.twd - psi);
  if (std::fabs(twa) < m.theta_up) psi = heading_for(m.twd, sgn(twa) * m.theta_up);
  // The other tack through the wind: racing or before the gun, with way on, a tack (§4.2: a boat past the layline
  // on a reach tacks, it does not loop or turn through the wind on the helm alone; §5.4: a big boat's loop through a
  // gybe takes half a minute and carries her 100 m to leeward); otherwise (slow, returning to start, finished) go the
  // other way round (through a gybe), never through the wind.
  const float e = wrap_pi(psi - m.s.psi);
  const float twa_mid = wrap_pi(m.twd - (m.s.psi + 0.5f * e));
  if (sgn(twa) != m.tack && std::fabs(twa_mid) < HALF_PI && a.man == Man::straight) {
    const bool racing_now =
        !m.rb.finished && !m.rb.ocs && !m.rb.ocs_i && (m.rb.started || !x.race.after_gun(x.n));
    if (racing_now && m.s.v >= 0.6f * polar_speed(a, m, std::fabs(m.twa)) &&
        request_tack(x, a, m, AiTactic::Layline, true)) {
      return;
    }
    a.turn_dir = static_cast<std::int8_t>(e > 0.0f ? -1 : 1);
  }
  a.psi_target = psi;
}

// Racing after the start (§4, §6, §7.6, §8, §9).
void racing(AC& x, AB& a, const Me& m) {
  const std::size_t nsteps = x.course.steps.size();
  const std::int32_t last_step = static_cast<std::int32_t>(nsteps) - 1;
  const std::int32_t next = m.rb.next < 1 ? 1 : (m.rb.next > last_step ? last_step : m.rb.next);
  if (a.leg_step != next) {
    a.leg_step = next;
    a.headed_t = 0.0f;
    a.route_t = 0.0f;
    a.route_gain = 0.0f;
    a.route_stay = false;
    a.foot_until = -1e9f;
    a.pend_tack = 0;
  }
  const CourseStep& st = x.course.steps[static_cast<std::size_t>(next)];
  MarkTarget t;
  Vec2 R;
  if (st.kind == StepKind::finish) {
    R = finish_aim(x, a, m);
  } else {
    t = mark_target(x, a, m);
    R = t.M;
  }
  // Leg type with hysteresis (§4.1).
  const float thR = std::fabs(wrap_pi(m.twd - bearing(m.c, R)));
  const float h3 = 3.0f * DEG;
  Leg leg = a.leg;
  const float up_b = m.theta_up + 3.0f * DEG, dn_b = m.theta_dn - 3.0f * DEG;
  if (leg == Leg::beat) {
    if (thR > up_b + h3) leg = thR > dn_b ? Leg::run : Leg::reach;
  } else if (leg == Leg::run) {
    if (thR < dn_b - h3) leg = thR < up_b ? Leg::beat : Leg::reach;
  } else {
    if (thR < up_b - h3) leg = Leg::beat;
    else if (thR > dn_b + h3) leg = Leg::run;
  }
  a.leg = leg;

  if (penalty_turns(x, a, m)) return;
  if (a.man == Man::penalty) a.man = Man::straight;
  if (penalty_room(x, a, m, next)) return;

  if (t.is_mark) {
    const Vec2 w = dir(a.twd_f);
    Vec2 aim = t.M;
    if (leg == Leg::beat) aim = pass_point(t, w, 0.5f * m.L);
    else if (leg == Leg::run) aim = pass_point(t, v_scale(w, -1.0f), 0.5f * m.L);
    const float dist = v_dist(m.c, t.M);
    a.dbg.aim = aim;
    if (dist < t.rho + 4.0f * m.L && a.man != Man::gybe && round_mark(x, a, m, t)) {
      sails(x, a, m, true, t, leg);
      return;
    }
    if (leg == Leg::reach) {
      // The tangent point of the circle on the required side.
      const float brg = bearing(m.c, t.M);
      const float g = dist > t.rho ? wm_asin(clamp(t.rho / dist, 0.0f, 1.0f)) : HALF_PI;
      sail_to_point(x, a, m, v_add(m.c, v_scale(dir(wrap_2pi(brg + t.sigma * g)), dist)));
      reach_bad_air(x, a, m);
    } else {
      beat_run(x, a, m, aim, leg == Leg::beat, dist < 8.0f * m.L ? 0.0f : a.P.m_lay, dist > 6.0f * m.L);
    }
    sails(x, a, m, true, t, leg);
  } else {
    a.dbg.aim = R;
    if (leg == Leg::reach) {
      sail_to_point(x, a, m, R);
      reach_bad_air(x, a, m);
    } else {
      beat_run(x, a, m, R, leg == Leg::beat, a.P.m_lay, true);
    }
    sails(x, a, m, false, t, leg);
  }
  // A penalty waiting for speed (§7.6): a reach to build it, bearing away from a beat to 80° or coming up from a run
  // to 100°, unless rounding a mark.
  if (a.pen_build && a.man == Man::straight && a.tactic != AiTactic::Rounding) {
    const float tw = std::fabs(m.twa);
    if (tw < 75.0f * DEG || tw > 110.0f * DEG) {
      a.psi_target = heading_for(m.twd, m.tack * (tw < 75.0f * DEG ? 80.0f : 100.0f) * DEG);
      a.turn_dir = 0;
    }
    a.tactic = AiTactic::PenaltyTurn;
  }
  // A penalty waiting for clear water: up to 15° away from the boat in the way (not above close-hauled).
  if (a.pen_prepare && a.pen_block >= 0 && a.man == Man::straight && a.tactic != AiTactic::Rounding) {
    const Vec2 cj = x.race.boat(static_cast<std::size_t>(a.pen_block)).c;
    const float side = v_cross(dir(a.psi_target), v_sub(cj, m.c)) > 0.0f ? 1.0f : -1.0f;  // > 0: boat to the left
    const float psi = wrap_2pi(a.psi_target + side * 15.0f * DEG);
    const float twa = wrap_pi(m.twd - psi);
    if (std::fabs(twa) >= m.theta_up && sgn(twa) == m.tack) a.psi_target = psi;
  }
}

// §6.5 pinned on an object (a mark the current holds her against, a committee boat, land): after 0.5 s in contact
// with little way over the ground she works herself off it. With no way on the rudder cannot turn her and the
// contact friction eats the drive from rest, so she tries three ways off in turn, changing over whenever a check
// interval passes without progress (the boat moved less than 0.4 m and turned less than 8°):
//   0. the sails drawing, the helm steady on her present heading (lying along the object, she slides and pivots
//      off it; with the helm balance on the sail plan's luff does the pivoting);
//   1. the sails let fly and the helm hard over to turn the object round to her windward side, where the drift
//      of a stalled boat (boat.md §6.4) and the sternway of one head to wind (§7.4) carry her off it: bearing away
//      with the fall-off when the object is to windward or close on the lee bow, else luffing through the wind on
//      the crawl ahead of the eased sails (the fall-off on the new tack finishes the turn) or, once she backs,
//      the stern swinging to windward (checked every 6 s: the turn from rest is slow);
//   2. the heading on her present tack whose course over the ground leads most directly away from it, the sails
//      drawing and the helm free (against a stream that holds her on it, with way on).
// With no way on (|v| < 0.3 m/s) she starts with the second and skips the third (it needs way on); with way on in a
// stream of more than 0.2 m/s setting her onto it she starts with the third, otherwise with the sails drawing. Off
// it for 3 s, she sails on as planned.
void pinned_escape(AC& x, AB& a, const Me& m) {
  // The let-fly mode's turn, chosen when the mode starts and held: the object comes round to her windward side,
  // where the drift and the sternway of a stalled boat carry her off it. The object lies at -pin_n from the
  // contact point; its bulk is taken 1 m behind that point (a mark's centre, about). An object to windward, or on
  // the lee bow close enough for the fall-off to swing it past the bow before she lies beam on (|twa| + its angle
  // off the bow + 20° within 90°), goes round by bearing away; any other to leeward by luffing (through the wind
  // onto the other tack on the crawl ahead of the eased sails, or, once she backs, the stern swinging to windward).
  // The helm is set for that turn with way ahead; with sternway it works the other way, which takes her off a
  // leeward object as well.
  const auto choose_turn = [&]() {
    const float tk = m.tack != 0.0f ? m.tack : 1.0f;
    const Vec2 f = dir(m.s.psi);
    const Vec2 o = v_sub(v_sub(a.pin_p, a.pin_n), m.c);
    const float ox = v_dot(o, f), oy = v_dot(o, right_of(f));  // the object: ahead, to starboard
    const bool windward = oy * tk > 0.0f;
    const float off_bow = wm_atan2(std::fabs(oy), ox);
    const bool bear_away = windward || std::fabs(m.twa) + off_bow + 20.0f * DEG <= 90.0f * DEG;
    a.pin_turn = static_cast<std::int8_t>(bear_away ? -tk : tk);
  };
  const bool way_on = std::fabs(m.s.v) >= 0.3f;
  if (a.pin_t >= 0.5f && x.now >= a.pin_until) {
    a.pin_until = x.now + 3.0f;
    if (!way_on) a.pin_mode = 1;
    else a.pin_mode = static_cast<std::int8_t>(v_dot(m.cur, a.pin_n) < -0.2f ? 2 : 0);
    if (a.pin_mode == 1) choose_turn();
    a.pin_try = 0;
    a.pin_check_t = x.now + (a.pin_mode == 1 ? 6.0f : 3.0f);
    a.pin_c = m.c;
    a.pin_psi = m.s.psi;
  }
  if (x.now >= a.pin_until) return;
  if (x.now - a.pin_seen < 1.0f) a.pin_until = max(a.pin_until, a.pin_seen + 3.0f);
  if (x.now >= a.pin_check_t) {
    // Progress: moved 0.4 m, or turned 8° (5° in the let-fly mode, whose turn from rest is slow and either way
    // leads somewhere: bearing away to where the drift carries her off, luffing to where she backs off).
    const float turned = std::fabs(wrap_pi(m.s.psi - a.pin_psi));
    const bool progress = v_dist(m.c, a.pin_c) > 0.4f || turned > (a.pin_mode == 1 ? 5.0f : 8.0f) * DEG;
    if (!progress) {
      if (a.pin_mode == 1 && a.pin_try == 0) {
        // The let-fly mode once more with the helm the other way.
        a.pin_turn = static_cast<std::int8_t>(-a.pin_turn);
        a.pin_try = 1;
      } else {
        // The next way off; sailing away over the ground needs way on.
        a.pin_mode = static_cast<std::int8_t>((a.pin_mode + 1) % 3);
        if (a.pin_mode == 2 && !way_on) a.pin_mode = 0;
        if (a.pin_mode == 1) choose_turn();
        a.pin_try = 0;
      }
    }
    a.pin_check_t = x.now + (a.pin_mode == 1 ? 6.0f : 3.0f);
    a.pin_c = m.c;
    a.pin_psi = m.s.psi;
  }
  a.man = Man::straight;
  a.helm_fixed = NAN;
  a.tactic = AiTactic::Land;
  a.obj_turn = true;
  a.turn_dir = 0;
  a.psi_target = m.s.psi;
  a.let_fly = a.pin_mode == 1;
  a.forced = false;
  if (a.pin_mode == 1) {
    if (a.pin_turn == 0) choose_turn();
    a.helm_fixed = static_cast<float>(a.pin_turn);
    return;
  }
  if (a.pin_mode != 2) return;
  const Vec2 n = v_unit(a.pin_n, dir(m.s.psi));
  const float tk = m.tack != 0.0f ? m.tack : 1.0f;
  float best = -1e30f;
  for (std::int32_t k = 0; k < 72; ++k) {
    const float psi = static_cast<float>(k) * 5.0f * DEG;
    const float twa = wrap_pi(m.twd - psi);
    if (std::fabs(twa) < m.theta_up || sgn(twa) != tk) continue;
    const Vec2 f = dir(psi);
    const Vec2 g = v_add(v_scale(f, polar_speed(a, m, std::fabs(twa))), m.cur);
    const float score = v_dot(g, n) + 0.5f * v_dot(f, n) - 0.3f * std::fabs(wrap_pi(psi - m.s.psi));
    if (score > best) {
      best = score;
      a.psi_target = psi;
    }
  }
  a.forced = true;
}

// race.md §6.2 the finished-boat autopilot: 5 L beyond the finish line and 2·(i + 1)·L along it (i = the finishing
// place), so finished boats spread out and leave the line clear; there she stops (luffed, sails let fly, the
// spinnaker dropped) within 2 L of the point; once she has lost her way there (under 1 m/s) she stays stopped as she
// creeps on, until she is more than 4 L from the point (§11.1). A ghost that did not finish (retired, disqualified)
// stops where she is.
void finished_autopilot(AC& x, AB& a, const Me& m) {
  a.tactic = AiTactic::None;
  if (!m.rb.finished) {
    a.psi_target = heading_for(m.twd, (m.tack != 0.0f ? m.tack : 1.0f) * 50.0f * DEG);
    a.let_fly = true;
    return;
  }
  const CourseStep& st = x.course.steps.back();
  const Vec2 A = x.course.end_a(st), B = x.course.end_b(st);
  const Vec2 u = v_unit(v_sub(B, A), {1.0f, 0.0f});
  const Vec2 mid = v_mid(A, B);
  Vec2 beyond = right_of(u);
  if (x.race.finish_s(v_add(mid, beyond)) < x.race.finish_s(mid)) beyond = v_scale(beyond, -1.0f);
  const float place = static_cast<float>(m.rb.place > 0 ? m.rb.place : 1);
  const Vec2 P = v_add(v_add(mid, v_scale(beyond, 5.0f * m.L)), v_scale(u, 2.0f * (place + 1.0f) * m.L));
  const float d = v_dist(m.c, P);
  if (d < 2.0f * m.L && m.s.v < 1.0f) a.ap_stopped = true;
  else if (d > 4.0f * m.L) a.ap_stopped = false;
  if (d < 2.0f * m.L || a.ap_stopped) {
    a.psi_target = heading_for(m.twd, (m.tack != 0.0f ? m.tack : 1.0f) * 50.0f * DEG);
    a.let_fly = true;
    // A kite let fly is held at its fully eased angle and still draws on a reach (sails.md §5.3): down with it.
    if (m.b.sails().spinnaker_flying() && !m.b.sails().busy()) x.w.drop_front(a.i);
  } else {
    sail_to_point(x, a, m, P);
  }
  a.dbg.aim = P;
}

}  // namespace wm::ai_detail

namespace wm::ai_detail {

void ai_decide(AC& x, AB& a) {
  // Defaults of a decision; the manoeuvre in progress keeps its own.
  a.let_fly = false;
  a.forced = false;
  if (a.man != Man::tack && a.man != Man::penalty) a.helm_fixed = NAN;
  if (a.man != Man::gybe) a.r_limit = NAN;
  if (a.man == Man::gybe) a.r_limit = kGybeRate;
  a.tactic = AiTactic::None;
  const Me m = me_of(x, a);
  if (!x.created) {
    a.psi_target = m.s.psi;
    return;
  }
  const RaceState rs = x.race.state();
  if (m.rb.finished || m.rb.ghost || rs == RaceState::closed || rs == RaceState::abandoned) {
    // Finished: the autopilot (race.md §6.2), also after the close; anyone else stops where she is.
    if (a.man == Man::penalty) a.man = Man::straight;
    a.helm_fixed = NAN;
    finished_autopilot(x, a, m);
    return;
  }
  if (a.autopilot_only) return;
  Vec2 aim = m.c;
  if (rs == RaceState::created || rs == RaceState::free_sailing) {
    free_sailing(x, a, m);
  } else if (!m.rb.started && !m.rb.ocs_scored) {
    // A pre-start penalty is taken before the start when clear (rules.md §9.3), not in the last 20 s.
    if ((x.t_race < -20.0f || x.race.after_gun(x.n) || a.pen_on)) {
      if (penalty_turns(x, a, m)) {
        rules_overlay(x, a, m, m.c);
        return;
      }
      if (a.pen_prepare && !x.race.after_gun(x.n)) {
        // Speed and clear water for the turn: a broad reach (100°) on her present tack, away from the line, sails in
        // (not round onto starboard: a big boat's loop through a gybe loses the way the turn needs).
        a.tactic = AiTactic::PenaltyTurn;
        a.psi_target = heading_for(m.twd, (m.tack != 0.0f ? m.tack : 1.0f) * 100.0f * DEG);
        const bool obj_turn = avoid_objects(x, a, m, -1);
        if (!land_check(x, a, m)) rules_overlay(x, a, m, m.c, obj_turn);
        return;
      }
    }
    if (!x.race.after_gun(x.n)) prestart(x, a, m);
    else after_gun(x, a, m);
    aim = a.dbg.spot;
  } else {
    racing(x, a, m);
    aim = a.dbg.aim;
  }
  const bool obj_turn = avoid_objects(x, a, m, a.tactic == AiTactic::Rounding ? a.round_mark : -1);
  if (m.rb.started) pinned_escape(x, a, m);
  // Pinned (§6.5): no other plan can steer her until she is off it.
  if (x.now < a.pin_until) return;
  if (!land_check(x, a, m)) rules_overlay(x, a, m, aim, obj_turn);
}

}  // namespace wm::ai_detail
