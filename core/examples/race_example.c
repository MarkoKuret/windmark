/* A headless race through the C API only (include/windmark.h): the example venue and its windward-leeward
 * course, four boats of the shipped classes steered by a small scripted skipper in the step-2 controller, from
 * the spawn to the results. The race runs twice with the same seed and must give the same checksum; then one
 * boat sails freely in a world without a race, and two boats placed after the gun meet port and starboard. Then a fleet of AI skippers (ai.md) races the same course, one of
 * them a human entry taken over by an AI (ai.md §14); the world and the skippers' memory are saved a minute after
 * the gun and loaded into a new world, which must finish the race with the same ticks and checksum, and loaded
 * again into the world that ran on, which must do the same.
 *
 *   windmark_race_example [data_dir] [courses_dir] [quick]
 *
 * Exit code 0 when the races closed with every boat scored, both runs agree, the free-sailing boat moved, and the
 * AI race continued from its snapshot exactly. `quick` (the default test run) runs the scripted race once and the
 * AI race only to 60 s after the snapshot (two minutes after the gun, so the fleet has tacked on the beat), and
 * compares the continued runs there.
 * The skipper is example code, not the computer skipper of ai.md; its own arithmetic is plain C floats. */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "windmark.h"

#define N_BOATS 4
#define PI_F 3.14159274f
#define DEG_F 0.0174532924f

static float wrap_pi(float a) {
  while (a >= PI_F) a -= 2.0f * PI_F;
  while (a < -PI_F) a += 2.0f * PI_F;
  return a;
}
static float wrap_2pi(float a) {
  while (a >= 2.0f * PI_F) a -= 2.0f * PI_F;
  while (a < 0.0f) a += 2.0f * PI_F;
  return a;
}
static float compass(float vx, float vy) { return wrap_2pi(atan2f(vx, vy)); }
static float clampf(float x, float lo, float hi) { return x < lo ? lo : (x > hi ? hi : x); }

typedef struct skipper {
  int tack;             /* +1 starboard, -1 port, for beating */
  int turning;          /* doing a penalty turn */
  int ret_stage;        /* returning around an end: 0 out, 1 back below */
  float turn_dir;
  float turn_started;
  float slow_time, unstick_until;
} skipper;

typedef struct pilot {
  skipper b[N_BOATS];
} pilot;

static void helm_to(wm_world* w, int i, const wm_boat_state* s, float want, float limit) {
  const float e = wrap_pi(want - s->psi);
  const float h = clampf(2.5f * e, -limit, limit);
  wm_world_set_helm(w, i, s->v < 0.0f ? -h : h);
}

/* Toward a target, beating on the laylines when it is upwind. */
static void sail_to(wm_world* w, int i, skipper* k, const wm_boat_state* s, float tx, float ty, float twd,
                    float tws) {
  const wm_perf* perf = wm_world_boat_perf(w, i);
  float up_twa = 0.7f;
  wm_perf_polar_vmg(perf, tws > 0.5f ? tws : 4.0f, NULL, &up_twa, NULL, NULL);
  const float th = up_twa + 3.0f * DEG_F;
  const float beta = compass(tx - s->pos_x, ty - s->pos_y);
  const float twa_t = wrap_pi(twd - beta);
  const float cur_twa = wrap_pi(twd - s->psi);
  if (fabsf(twa_t) < th) {
    if (fabsf(cur_twa) < 0.5f * PI_F) k->tack = cur_twa >= 0.0f ? 1 : -1;
    if (k->tack == 1 && twa_t <= -(th - 6.0f * DEG_F)) k->tack = -1;
    if (k->tack == -1 && twa_t >= th - 6.0f * DEG_F) k->tack = 1;
    helm_to(w, i, s, wrap_2pi(twd - (float)k->tack * th), 0.7f);
    return;
  }
  float want = beta;
  if (fabsf(twa_t) > 170.0f * DEG_F) want = wrap_2pi(twd - (twa_t >= 0.0f ? 1.0f : -1.0f) * 170.0f * DEG_F);
  helm_to(w, i, s, want, 0.6f);
}

static void steer(wm_world* w, pilot* p, int i, float t) {
  skipper* k = &p->b[i];
  wm_boat_state s;
  wm_boat_env env;
  wm_race_boat rb;
  wm_boat_rules br;
  wm_world_boat_state(w, i, &s);
  wm_world_boat_env(w, i, &env);
  wm_world_race_boat(w, i, &rb);
  wm_world_boat_rules(w, i, &br);
  const float twd = env.wind_from_clean, tws = env.wind_speed_clean;

  wm_step start;
  wm_mark a, b;
  wm_world_course_step(w, 0, &start);
  wm_world_course_mark(w, start.marks[0], &a);
  wm_world_course_mark(w, start.marks[1], &b);
  const float mx = 0.5f * (a.x + b.x), my = 0.5f * (a.y + b.y);
  const float ul = sqrtf((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
  const float ux = (b.x - a.x) / ul, uy = (b.y - a.y) / ul;
  const float upx = -uy, upy = ux; /* toward the course side */

  if (rb.ghost || rb.finished) {
    helm_to(w, i, &s, compass(upx, upy), 0.6f);
    return;
  }
  /* In irons or pinned for 6 s: bear away onto a reach for 8 s. */
  k->slow_time = s.v < 0.4f ? k->slow_time + 0.05f : 0.0f;
  if (k->slow_time > 6.0f && !k->turning) {
    k->unstick_until = t + 8.0f;
    k->slow_time = 0.0f;
  }
  if (t < k->unstick_until) {
    const float twa = wrap_pi(twd - s.psi);
    helm_to(w, i, &s, wrap_2pi(twd - (twa >= 0.0f ? 1.0f : -1.0f) * 120.0f * DEG_F), 0.8f);
    return;
  }
  /* Penalty turns (rules.md §9.3), not while returning to start: a steady turn with way on, given up after 50 s. */
  if (br.pending > 0 && !(t >= 0.0f && !rb.started && (rb.ocs || rb.ocs_i || rb.returning))) {
    if (!k->turning && s.v > 1.2f) {
      const float twa0 = wrap_pi(twd - s.psi);
      const float toward = twa0 >= 0.0f ? 1.0f : -1.0f;
      k->turning = 1;
      k->turn_started = t;
      k->turn_dir = fabsf(twa0) < 100.0f * DEG_F ? toward : -toward;
    }
    if (k->turning && t - k->turn_started < 50.0f) {
      wm_world_set_helm(w, i, 0.6f * k->turn_dir);
      return;
    }
  }
  k->turning = 0;

  const float slot = 18.0f * (float)(i % 5 - 2);
  const float sx = mx + ux * slot, sy = my + uy * slot;
  if (!rb.started && !rb.ocs_scored) {
    if (t >= 0.0f && (rb.ocs || rb.ocs_i || rb.returning)) {
      /* Over early: under the I flag back around the nearer end (race.md §4.3), else straight back. */
      if (rb.ocs_i) {
        const int a_near = hypotf(s.pos_x - a.x, s.pos_y - a.y) < hypotf(s.pos_x - b.x, s.pos_y - b.y);
        const float ox = a_near ? -ux : ux, oy = a_near ? -uy : uy;
        const float ex = (a_near ? a.x : b.x) + ox * 25.0f, ey = (a_near ? a.y : b.y) + oy * 25.0f;
        if (k->ret_stage == 0 && hypotf(s.pos_x - (ex + upx * 10.0f), s.pos_y - (ey + upy * 10.0f)) < 12.0f)
          k->ret_stage = 1;
        if (k->ret_stage == 0) sail_to(w, i, k, &s, ex + upx * 10.0f, ey + upy * 10.0f, twd, tws);
        else sail_to(w, i, k, &s, ex - upx * 20.0f, ey - upy * 20.0f, twd, tws);
      } else {
        sail_to(w, i, k, &s, s.pos_x - upx * 30.0f, s.pos_y - upy * 30.0f, twd, tws);
      }
      return;
    }
    if (t >= 0.0f) {
      sail_to(w, i, k, &s, sx + upx * 40.0f, sy + upy * 40.0f, twd, tws);
      return;
    }
    if (t < -60.0f) {
      /* Reach back and forth below the line. */
      const float bx = sx - upx * 60.0f, by = sy - upy * 60.0f;
      if (hypotf(s.pos_x - bx, s.pos_y - by) > 60.0f) {
        sail_to(w, i, k, &s, bx, by, twd, tws);
      } else {
        const int west = ((long)floorf((t + 10000.0f) / 15.0f)) % 2 == 0;
        helm_to(w, i, &s, wrap_2pi(twd + (west ? -90.0f : 90.0f) * DEG_F), 0.6f);
      }
      return;
    }
    /* Timed approach: go when the distance to the line takes the time left, to cross just after the gun. */
    const float d = (s.pos_x - mx) * upx + (s.pos_y - my) * upy; /* < 0 below the line */
    const float v = s.v > 1.0f ? s.v : 1.0f;
    if (-d / v >= -t - 1.0f) {
      sail_to(w, i, k, &s, sx + upx * 20.0f, sy + upy * 20.0f, twd, tws);
    } else if (d > -30.0f) {
      helm_to(w, i, &s, wrap_2pi(twd - 30.0f * DEG_F), 0.4f);
    } else {
      sail_to(w, i, k, &s, sx - upx * 25.0f, sy - upy * 25.0f, twd, tws);
    }
    return;
  }

  wm_step st;
  wm_world_course_step(w, rb.next, &st);
  if (st.kind == WM_STEP_FINISH) {
    wm_mark fa, fb;
    wm_world_course_mark(w, st.marks[0], &fa);
    wm_world_course_mark(w, st.marks[1], &fb);
    const float fl = hypotf(fb.x - fa.x, fb.y - fa.y);
    const float fux = (fb.x - fa.x) / fl, fuy = (fb.y - fa.y) / fl;
    sail_to(w, i, k, &s, 0.5f * (fa.x + fb.x) + fuy * 40.0f, 0.5f * (fa.y + fb.y) - fux * 40.0f, twd, tws);
    return;
  }
  const int m = st.kind == WM_STEP_GATE && st.sides[1] == WM_SIDE_PORT ? 1 : 0;
  wm_mark mk;
  wm_world_course_mark(w, st.marks[m], &mk);
  const float sgn = st.sides[m] == WM_SIDE_PORT ? 1.0f : -1.0f;
  const float r = 14.0f;
  const float dist = hypotf(mk.x - s.pos_x, mk.y - s.pos_y);
  if (dist < 45.0f) {
    /* Orbit the mark in the rounding direction, aiming 50 degrees ahead on the circle. */
    const float ang = atan2f(s.pos_y - mk.y, s.pos_x - mk.x) + sgn * 50.0f * DEG_F;
    sail_to(w, i, k, &s, mk.x + r * cosf(ang), mk.y + r * sinf(ang), twd, tws);
  } else {
    const float dx = (mk.x - s.pos_x) / dist, dy = (mk.y - s.pos_y) / dist;
    sail_to(w, i, k, &s, mk.x + dy * sgn * r, mk.y - dx * sgn * r, twd, tws);
  }
}

static void controller(wm_world* w, void* user) {
  pilot* p = (pilot*)user;
  wm_race_info ri;
  if (wm_world_race(w, &ri) != WM_OK) return;
  for (int i = 0; i < wm_world_boat_count(w); ++i) steer(w, p, i, ri.race_time);
}

static const char* signal_name(int s) {
  static const char* n[] = {"warning", "prep up", "prep down", "start", "general recall", "X up", "X down"};
  return s >= 0 && s <= 6 ? n[s] : "?";
}

typedef struct outcome {
  int ok;
  uint64_t checksum;
  uint32_t ticks;
  int results;
} outcome;

static int check(wm_status s, const char* what) {
  if (s != WM_OK) fprintf(stderr, "%s: %s\n", what, wm_last_error());
  return s == WM_OK;
}

static outcome run_race(const char* data, const char* courses, int verbose) {
  outcome o = {0, 0, 0, 0};
  char path[1024];
  wm_perf* perf[2] = {NULL, NULL};
  wm_venue* venue = NULL;
  wm_course* course = NULL;
  wm_world* w = NULL;
  snprintf(path, sizeof path, "%s/perf/wm7.perf.json", data);
  if (!check(wm_perf_load(path, &perf[0]), "wm7")) goto done;
  snprintf(path, sizeof path, "%s/perf/wm12.perf.json", data);
  if (!check(wm_perf_load(path, &perf[1]), "wm12")) goto done;
  snprintf(path, sizeof path, "%s/venues/practice_waters.venue.json", data);
  if (!check(wm_venue_load(path, &venue), "venue")) goto done;
  snprintf(path, sizeof path, "%s/practice_waters/example_wl.course.json", courses);
  if (!check(wm_course_load(path, &course), "course")) goto done;

  wm_world_settings ws;
  wm_world_settings_init(&ws);
  ws.race_seed = 20260925;
  ws.wind_speed = 11.0f * 0.514444470f;
  ws.wind_from = 0.2f;
  ws.shift_preset = WM_SHIFT_STABLE;
  ws.free_sailing_s = 10.0f;
  if (!check(wm_world_create(&ws, venue, &w), "world")) goto done;
  /* The world keeps what it was given: the caller's handles can go now. */
  wm_venue_free(venue);
  venue = NULL;
  if (verbose) {
    wm_land land;
    wm_obstacle ob;
    float x0 = 0.0f, y0 = 0.0f;
    for (int32_t i = 0; i < wm_world_land_count(w); ++i) {
      if (!check(wm_world_land(w, i, &land), "land") || !check(wm_world_land_point(w, i, 0, &x0, &y0), "land point"))
        goto done;
      printf("land %s: %d points from (%.1f, %.1f)\n", land.id, land.point_count, (double)x0, (double)y0);
    }
    for (int32_t i = 0; i < wm_world_obstacle_count(w); ++i) {
      if (!check(wm_world_obstacle(w, i, &ob), "obstacle")) goto done;
      printf("obstacle %s: %s\n", ob.id, ob.kind == WM_OBSTACLE_CIRCLE ? "circle" : "polygon");
    }
  }
  for (int i = 0; i < N_BOATS; ++i) {
    wm_boat_entry e;
    wm_boat_entry_init(&e, perf[i == N_BOATS - 1 ? 1 : 0]);
    int32_t idx = -1;
    if (!check(wm_world_add_boat(w, &e, &idx), "add boat")) goto done;
  }
  if (!check(wm_world_create_race(w, course), "create race")) goto done;

  wm_course_info ci;
  wm_world_course(w, &ci);
  if (verbose) printf("course %s: %d marks, %d steps, axis %.3f rad, scale %.2f\n", ci.id, ci.mark_count,
                      ci.step_count, (double)ci.twd_c, (double)ci.k);

  pilot p;
  memset(&p, 0, sizeof p);
  for (int i = 0; i < N_BOATS; ++i) {
    p.b[i].tack = 1;
    p.b[i].unstick_until = -1e9f;
  }
  wm_world_set_controller(w, controller, &p);

  wm_race_info ri;
  wm_world_race(w, &ri);
  const int64_t gun = ri.n_gun;
  for (int k = 0; k < 80000; ++k) {
    wm_world_step(w);
    for (int e = 0; verbose && e < wm_world_race_event_count(w); ++e) {
      wm_race_event ev;
      wm_world_race_event(w, e, &ev);
      if (ev.kind == WM_EV_SIGNAL) printf("t %7.1f  signal %s\n", (double)((int64_t)ev.tick - gun) * 0.05, signal_name(ev.signal));
      if (ev.kind == WM_EV_STARTED) printf("t %7.1f  boat %d started\n", (double)((int64_t)ev.tick - gun) * 0.05, ev.boat);
      if (ev.kind == WM_EV_ROUNDED) printf("t %7.1f  boat %d rounded step %d\n", (double)((int64_t)ev.tick - gun) * 0.05, ev.boat, ev.step);
      if (ev.kind == WM_EV_FINISHED) printf("t %7.1f  boat %d finished, place %d\n", (double)((int64_t)ev.tick - gun) * 0.05, ev.boat, ev.place);
    }
    for (int e = 0; verbose && e < wm_world_rules_event_count(w); ++e) {
      wm_rules_event ev;
      wm_world_rules_event(w, e, &ev);
      if (ev.kind == WM_REV_PENALTY || ev.kind == WM_REV_PENALTY_SERVED)
        printf("t %7.1f  boat %d %s rule %s\n", (double)((int64_t)ev.tick - gun) * 0.05, ev.boat,
               ev.kind == WM_REV_PENALTY ? "penalty" : "served", wm_rule_code_name(ev.rule));
    }
    wm_world_race(w, &ri);
    if (ri.state == WM_RACE_CLOSED) break;
  }
  o.ticks = wm_world_tick(w);
  o.checksum = wm_world_checksum(w);
  wm_world_race(w, &ri);
  o.results = wm_world_result_count(w);
  if (verbose) {
    printf("race %s after %u ticks (%.1f s), checksum %016llx\n", ri.state == WM_RACE_CLOSED ? "closed" : "open",
           o.ticks, (double)o.ticks * 0.05, (unsigned long long)o.checksum);
    for (int r = 0; r < o.results; ++r) {
      wm_result res;
      wm_world_result(w, r, &res);
      printf("  boat %d  place %d  %s  points %.1f  time %.2f s\n", res.boat, res.place,
             wm_score_code_name(res.code), (double)res.points, (double)res.t_finish_us * 1e-6);
    }
  }
  o.ok = ri.state == WM_RACE_CLOSED && o.results == N_BOATS;
  for (int r = 0; r < o.results; ++r) {
    wm_result res;
    wm_world_result(w, r, &res);
    if (res.place <= 0 && res.code == WM_SCORE_NONE) o.ok = 0;
  }
  /* Splits (race.md §8.4): a finisher has one per step, in order, the last at her finish time; the start
   * status of the rules hull (race.md §3.3) is readable after the race. */
  for (int i = 0; i < N_BOATS; ++i) {
    wm_race_boat rb;
    wm_course_info ci;
    wm_start_status ss;
    wm_world_race_boat(w, i, &rb);
    wm_world_course(w, &ci);
    if (wm_world_race_start_status(w, i, &ss) != WM_OK || (ss.pre_start && ss.course_side)) {
      fprintf(stderr, "start status of boat %d\n", i);
      o.ok = 0;
    }
    if (!rb.finished) continue;
    float prev = -1.0f, t = 0.0f;
    for (int k = 0; k < ci.step_count; ++k) {
      if (wm_world_race_split(w, i, k, &t) != WM_OK || t < prev) {
        fprintf(stderr, "split %d of boat %d\n", k, i);
        o.ok = 0;
      }
      prev = t;
    }
    if (fabsf(t - (float)((double)rb.t_finish_us * 1e-6)) > 1e-3f) {
      fprintf(stderr, "finish split of boat %d: %f vs %f\n", i, (double)t, (double)rb.t_finish_us * 1e-6);
      o.ok = 0;
    }
  }
done:
  wm_world_free(w);
  wm_course_free(course);
  wm_venue_free(venue);
  wm_perf_free(perf[0]);
  wm_perf_free(perf[1]);
  return o;
}

/* One boat in a world without a race: open water, steady wind, helm on a close reach for a minute. */
static int free_sail(const char* data) {
  char path[1024];
  wm_perf* perf = NULL;
  wm_world* w = NULL;
  int ok = 0;
  snprintf(path, sizeof path, "%s/perf/wm7.perf.json", data);
  if (!check(wm_perf_load(path, &perf), "wm7")) return 0;
  wm_world_settings ws;
  wm_world_settings_init(&ws);
  ws.wind_speed = 12.0f * 0.514444470f;
  ws.shift_preset = WM_SHIFT_STEADY;
  ws.puffs = 0;
  if (check(wm_world_create(&ws, NULL, &w), "world")) {
    wm_boat_entry e;
    wm_boat_entry_init(&e, perf);
    int32_t b = -1;
    if (check(wm_world_add_boat(w, &e, &b), "add") && check(wm_world_place_boat(w, b, 0.0f, 0.0f, 1.2f), "place")) {
      wm_input_frame f = {0.0f, 0.5f, WM_SAIL_REQ_NONE, WM_INPUT_AUTO_TRIM};
      for (int k = 0; k < 1200; ++k) {
        wm_world_apply_input(w, b, &f, NULL);
        wm_world_step(w);
      }
      wm_boat_state s;
      wm_world_boat_state(w, b, &s);
      wm_render_pose rp;
      wm_world_render_pose(w, b, 0.5f, &rp);
      const float d = hypotf(s.pos_x, s.pos_y);
      printf("free sailing: 60 s on heading %.2f rad, %.1f m sailed, speed %.2f m/s, twa %.2f rad, has race %d\n",
             (double)s.psi, (double)d, (double)s.v, (double)s.twa, wm_world_has_race(w));
      ok = d > 100.0f && s.v > 2.0f && !wm_world_has_race(w) &&
           wm_world_create_race(w, NULL) == WM_ERR_ARG;
      /* The render pose lies between the last two states. */
      wm_boat_state s1;
      wm_world_step(w);
      wm_world_boat_state(w, b, &s1);
      wm_world_render_pose(w, b, 0.0f, &rp);
      ok = ok && rp.pos_x == s.pos_x && rp.pos_y == s.pos_y;
      wm_world_render_pose(w, b, 1.0f, &rp);
      ok = ok && rp.pos_x == s1.pos_x && rp.pos_y == s1.pos_y && rp.psi == s1.psi;
      /* A sail request is answered at once and takes effect in the next step. */
      wm_class_info ci;
      wm_perf_info(perf, &ci);
      int32_t kite = -1;
      for (int32_t i = 0; i < ci.sail_count; ++i) {
        wm_sail_info si;
        wm_perf_sail(perf, i, &si);
        if (si.type == WM_SAIL_SPINNAKER_SYM || si.type == WM_SAIL_SPINNAKER_ASYM) kite = i;
      }
      int32_t r1 = -2, r2 = -2;
      wm_input_frame hoist = {0.0f, 0.5f, (uint8_t)(kite + 1), WM_INPUT_AUTO_TRIM};
      uint8_t wire[6];
      wm_input_frame back;
      wm_input_encode(&hoist, wire);
      wm_input_decode(wire, &back);
      ok = ok && back.sail_req == hoist.sail_req && back.flags == hoist.flags && back.h_cmd == 0.0f &&
           fabsf(back.sheet_cmd - 0.5f) < 1e-4f;
      wm_world_apply_input(w, b, &back, &r1);
      wm_world_hoist(w, b, ci.main_sail, &r2);  /* the main is never hoisted */
      wm_world_step(w);
      wm_sails sv;
      wm_world_sails(w, b, &sv);
      ok = ok && r1 == WM_REQUEST_ACCEPTED && r2 == WM_REQUEST_REJECTED && sv.queue_len > 0;
      float ts = 0.0f;
      const wm_status tst = wm_world_trim_speed_at(w, b, s1.tws, fabsf(s1.awa), 0.1f, &ts);
      wm_wind_state wst;
      wm_world_wind_state(w, wm_world_time_ms(w), &wst);
      printf("free sailing: sail change %s, queue %d steps; trim_speed(eps 0.1) %s %.3f; wind %.2f m/s from %.2f\n",
             r1 == WM_REQUEST_ACCEPTED ? "accepted" : "rejected", sv.queue_len,
             tst == WM_OK ? "=" : "absent", (double)ts, (double)wst.base_speed, (double)wst.global_from);
      ok = ok && (tst == WM_OK || tst == WM_ERR_ABSENT);
      /* The same table by name, and one that does not exist. */
      float ts2 = 0.0f, x = 0.0f;
      int32_t rank = 0;
      wm_sails now;
      wm_world_sails(w, b, &now);
      const wm_status t2 = wm_perf_table(perf, now.front, "trim_speed", s1.tws, fabsf(s1.awa), 0.1f, &ts2, &rank);
      ok = ok && t2 == tst && (tst != WM_OK || (ts2 == ts && rank == 3)) &&
           wm_perf_table(perf, -1, "no_such_table", 0.0f, 0.0f, 0.0f, &x, NULL) == WM_ERR_ARG;
    }
  }
  wm_world_free(w);
  wm_perf_free(perf);
  return ok;
}

/* ---- a rules scenario (wm_world_scenario_place) ------------------------------------------------------------ */

typedef struct hold_pilot {
  float psi[2];
} hold_pilot;

/* Both boats hold their set-up heading. */
static void hold_controller(wm_world* w, void* user) {
  const hold_pilot* p = (const hold_pilot*)user;
  for (int i = 0; i < 2; ++i) {
    wm_boat_state s;
    wm_world_boat_state(w, i, &s);
    wm_world_set_helm(w, i, clampf(2.5f * wrap_pi(p->psi[i] - s.psi), -0.6f, 0.6f));
    wm_world_set_let_fly(w, i, 0);
  }
}

/* Two boats started at the gun by placing them across the line, then put on a port/starboard collision course on
 * the first beat: the port-tack boat must be the one to keep clear (rule 10) and take the penalty. */
static int scenario(const char* data, const char* courses) {
  char path[1024];
  wm_perf* perf = NULL;
  wm_venue* venue = NULL;
  wm_course* course = NULL;
  wm_world* w = NULL;
  int ok = 0;
  snprintf(path, sizeof path, "%s/perf/wm7.perf.json", data);
  if (!check(wm_perf_load(path, &perf), "wm7")) return 0;
  snprintf(path, sizeof path, "%s/venues/practice_waters.venue.json", data);
  if (!check(wm_venue_load(path, &venue), "venue")) return 0;
  snprintf(path, sizeof path, "%s/practice_waters/example_wl.course.json", courses);
  if (!check(wm_course_load(path, &course), "course")) return 0;
  wm_world_settings ws;
  wm_world_settings_init(&ws);
  ws.wind_speed = 12.0f * 0.514444470f;
  ws.shift_preset = WM_SHIFT_STEADY;
  ws.puffs = 0;
  ws.oscillation = 0;
  ws.free_sailing_s = 0.0f;
  ws.sequence = WM_SEQUENCE_3210;
  ws.prep_flag = WM_FLAG_P;
  if (check(wm_world_create(&ws, venue, &w), "scenario world")) {
    wm_boat_entry e;
    wm_boat_entry_init(&e, perf);
    int32_t b0 = -1, b1 = -1;
    hold_pilot hp;
    if (check(wm_world_add_boat(w, &e, &b0), "boat 0") && check(wm_world_add_boat(w, &e, &b1), "boat 1") &&
        check(wm_world_create_race(w, course), "race")) {
      wm_start_status st;
      wm_course_info ci;
      wm_world_race_start_status(w, 0, &st);
      wm_world_course(w, &ci);
      const float twd = ci.twd_c;
      const float ux = st.bx - st.ax, uy = st.by - st.ay, len = hypotf(ux, uy);
      const float nx = -uy / len, ny = ux / len; /* towards the course side */
      hp.psi[0] = wrap_2pi(twd - 45.0f * DEG_F);  /* starboard tack */
      hp.psi[1] = wrap_2pi(twd + 45.0f * DEG_F);  /* port tack */
      /* Held behind the line on their set-up headings until a race tick at or after the gun has seen them. */
      int seen = 0;
      while (!seen) {
        wm_race_info ri;
        wm_world_race(w, &ri);
        seen = ri.race_time >= 0.0f;
        for (int i = 0; i < 2; ++i) {
          const float u = 0.3f + 0.4f * (float)i;
          wm_world_scenario_place(w, i, st.ax + u * ux - 25.0f * nx, st.ay + u * uy - 25.0f * ny, hp.psi[i], 0.0f, -2);
        }
        wm_world_step(w);
      }
      for (int i = 0; i < 2; ++i) {
        const float u = 0.3f + 0.4f * (float)i;
        wm_world_scenario_place(w, i, st.ax + u * ux + 5.0f * nx, st.ay + u * uy + 5.0f * ny, hp.psi[i], 1.0f, -2);
      }
      wm_world_step(w);
      wm_race_boat rb0, rb1;
      wm_world_race_boat(w, 0, &rb0);
      wm_world_race_boat(w, 1, &rb1);
      ok = rb0.started && rb1.started;
      /* Bad placements are refused. */
      ok = ok && wm_world_scenario_place(w, 0, 0.0f, 0.0f, 0.0f, -1.0f, -2) == WM_ERR_ARG;
      wm_class_info cls;
      wm_perf_info(perf, &cls);
      ok = ok && wm_world_scenario_place(w, 0, 0.0f, 0.0f, 0.0f, 1.0f, cls.main_sail) == WM_ERR_ARG;
      ok = ok && wm_world_scenario_place(w, 9, 0.0f, 0.0f, 0.0f, 1.0f, -2) == WM_ERR_ARG;
      /* Set-up: each boat 20 s of polar speed back from a meeting point 300 m up the beat. */
      const float mx = 0.5f * (st.ax + st.bx) + 300.0f * sinf(twd), my = 0.5f * (st.ay + st.by) + 300.0f * cosf(twd);
      for (int i = 0; i < 2; ++i) {
        const float v = wm_perf_polar(perf, ws.wind_speed, wrap_pi(twd - hp.psi[i]), i == 1 ? -1 : cls.start_front_sail);
        const float vv = v > 0.5f ? v : 3.0f;
        ok = ok && check(wm_world_scenario_place(w, i, mx - 20.0f * vv * sinf(hp.psi[i]), my - 20.0f * vv * cosf(hp.psi[i]),
                                                 hp.psi[i], vv, i == 1 ? -1 : -2), "scenario place");
      }
      wm_sails sl;
      wm_world_sails(w, 1, &sl);
      ok = ok && sl.front == -1;
      wm_boat_state s1;
      wm_world_boat_state(w, 1, &s1);
      ok = ok && fabsf(wrap_pi(s1.psi - hp.psi[1])) < 1e-4f;
      wm_world_set_controller(w, hold_controller, &hp);
      int rule10_holder_ok = 0, penalty_port = 0, penalty_stbd = 0;
      for (int k = 0; k < 40 * 20; ++k) {
        wm_world_step(w);
        for (int32_t i = 0; i < wm_world_pair_count(w); ++i) {
          wm_pair pr;
          wm_world_pair(w, i, &pr);
          if (pr.kc_rule == WM_RULE_10 && pr.kc_giver == 1 && pr.kc_holder == 0) rule10_holder_ok = 1;
        }
        for (int32_t i = 0; i < wm_world_rules_event_count(w); ++i) {
          wm_rules_event re;
          wm_world_rules_event(w, i, &re);
          if (re.kind == WM_REV_PENALTY && re.rule == WM_RULE_10) {
            if (re.boat == 1) ++penalty_port;
            else ++penalty_stbd;
          }
        }
      }
      printf("scenario: both started %d, rule 10 port keeps clear %d, rule 10 penalties port %d starboard %d\n",
             rb0.started && rb1.started, rule10_holder_ok, penalty_port, penalty_stbd);
      ok = ok && rule10_holder_ok && penalty_port == 1 && penalty_stbd == 0;
    }
    wm_world_free(w);
  }
  wm_course_free(course);
  wm_venue_free(venue);
  wm_perf_free(perf);
  return ok;
}

/* ---- the AI fleet ---------------------------------------------------------------------------------------- */

#define N_AI 6

typedef struct ai_outcome {
  int ok;
  uint64_t checksum;
  uint32_t ticks;
} ai_outcome;

typedef struct ai_files {
  wm_perf* perf;
  wm_venue* venue;
  wm_course* course;
} ai_files;

/* A world with the AI fleet: boats 0..N_AI-2 AI of mixed levels, the last a human entry an AI sails. */
static wm_world* ai_world(const ai_files* f) {
  wm_world_settings ws;
  wm_world_settings_init(&ws);
  ws.race_seed = 7;
  ws.wind_speed = 11.0f * 0.514444470f;
  ws.shift_preset = WM_SHIFT_STABLE;
  ws.free_sailing_s = 10.0f;
  wm_world* w = NULL;
  if (!check(wm_world_create(&ws, f->venue, &w), "AI world")) return NULL;
  for (int i = 0; i < N_AI - 1; ++i) {
    int32_t idx = -1;
    if (!check(wm_world_add_ai_boat(w, f->perf, i % 2 == 0 ? WM_AI_EXPERT : WM_AI_INTERMEDIATE, 0, &idx), "AI boat")) {
      wm_world_free(w);
      return NULL;
    }
  }
  wm_boat_entry e;
  wm_boat_entry_init(&e, f->perf);
  int32_t h = -1;
  if (!check(wm_world_add_boat(w, &e, &h), "human boat") || !check(wm_world_ai_take_over(w, h), "take over")) {
    wm_world_free(w);
    return NULL;
  }
  return w;
}

static int race_closed(wm_world* w) {
  wm_race_info ri;
  return wm_world_race(w, &ri) == WM_OK && ri.state == WM_RACE_CLOSED;
}

/* To the close, or with `quick` to 60 s after the snapshot. */
static ai_outcome run_ai_race(const char* data, const char* courses, int quick) {
  ai_outcome o = {0, 0, 0};
  char path[1024];
  ai_files f = {NULL, NULL, NULL};
  wm_world *w = NULL, *w2 = NULL;
  uint8_t *snap = NULL, *mem = NULL;
  size_t snap_n = 0, mem_n = 0;
  uint32_t snap_tick = 0;
  snprintf(path, sizeof path, "%s/perf/wm7.perf.json", data);
  if (!check(wm_perf_load(path, &f.perf), "wm7")) goto done;
  snprintf(path, sizeof path, "%s/venues/practice_waters.venue.json", data);
  if (!check(wm_venue_load(path, &f.venue), "venue")) goto done;
  snprintf(path, sizeof path, "%s/practice_waters/example_wl.course.json", courses);
  if (!check(wm_course_load(path, &f.course), "course")) goto done;
  w = ai_world(&f);
  if (w == NULL || !check(wm_world_create_race(w, f.course), "create race")) goto done;
  if (wm_world_ai_count(w) != N_AI || !wm_world_ai_has(w, N_AI - 1)) {
    fprintf(stderr, "AI count %d\n", wm_world_ai_count(w));
    goto done;
  }
  wm_race_info ri;
  wm_world_race(w, &ri);
  const int64_t save_at = ri.n_gun + 1200; /* a minute after the gun */
  const uint32_t stop = quick ? (uint32_t)(save_at + 1200) : 0xFFFFFFFFu;
  for (int k = 0; k < 80000 && !race_closed(w) && wm_world_tick(w) < stop; ++k) {
    if ((int64_t)wm_world_tick(w) == save_at) {
      const uint8_t *a = NULL, *b = NULL;
      if (!check(wm_world_save(w, &a, &snap_n), "save") || !check(wm_world_ai_save(w, &b, &mem_n), "AI save")) goto done;
      snap = (uint8_t*)malloc(snap_n);
      mem = (uint8_t*)malloc(mem_n);
      memcpy(snap, a, snap_n);
      memcpy(mem, b, mem_n);
      snap_tick = wm_world_tick(w);
    }
    wm_world_step(w);
    /* The taken-over human is handed back for a moment and taken over again (a short reconnect). */
    if ((int64_t)wm_world_tick(w) == ri.n_gun - 600) {
      wm_world_ai_release(w, N_AI - 1);
      if (wm_world_ai_has(w, N_AI - 1)) goto done;
      wm_world_ai_take_over(w, N_AI - 1);
    }
  }
  o.ticks = wm_world_tick(w);
  o.checksum = wm_world_checksum(w);
  const int results = wm_world_result_count(w);
  int finished = 0;
  for (int r = 0; r < results; ++r) {
    wm_result res;
    wm_world_result(w, r, &res);
    if (res.code == WM_SCORE_NONE && res.place > 0) ++finished;
  }
  int tacks = 0, penalties = 0;
  for (int i = 0; i < N_AI; ++i) {
    wm_ai_telemetry t;
    wm_ai_debug d;
    if (!check(wm_world_ai_telemetry(w, i, &t), "telemetry") || !check(wm_world_ai_debug(w, i, &d), "debug")) goto done;
    tacks += t.tacks;
    penalties += t.penalties;
    if (t.start_delay < 0.0f && t.ocs == 0) printf("AI boat %d never started\n", i);
  }
  printf("AI race: %s after %u ticks, %d of %d finished, %.1f tacks and %.1f penalties per boat, checksum %016llx\n",
         race_closed(w) ? "closed" : "open", o.ticks, finished, results, (double)tacks / N_AI,
         (double)penalties / N_AI, (unsigned long long)o.checksum);

  /* Continue from the snapshot in a new world. */
  if (snap == NULL) goto done;
  w2 = ai_world(&f);
  if (w2 == NULL || !check(wm_world_load(w2, f.course, snap, snap_n), "load") ||
      !check(wm_world_ai_load(w2, mem, mem_n), "AI load"))
    goto done;
  const int bad_mem = wm_world_ai_load(w2, mem, mem_n - 1) == WM_ERR_LOAD; /* truncated: rejected */
  while (!race_closed(w2) && wm_world_tick(w2) < o.ticks) wm_world_step(w2);
  const uint64_t c2 = wm_world_checksum(w2);
  printf("AI race from the snapshot at tick %u: %u ticks, checksum %016llx (%s)\n", snap_tick, wm_world_tick(w2),
         (unsigned long long)c2, c2 == o.checksum && wm_world_tick(w2) == o.ticks ? "same" : "DIFFERENT");
  /* The world that ran on takes the snapshot too (it is reset first); a damaged one leaves it as it was. */
  const uint64_t before = wm_world_checksum(w);
  const int bad_snap = wm_world_load(w, f.course, snap, snap_n - 1) == WM_ERR_LOAD && wm_world_checksum(w) == before &&
                       wm_world_tick(w) == o.ticks;
  if (!check(wm_world_load(w, f.course, snap, snap_n), "reload") || !check(wm_world_ai_load(w, mem, mem_n), "AI reload"))
    goto done;
  while (!race_closed(w) && wm_world_tick(w) < o.ticks) wm_world_step(w);
  const uint64_t c3 = wm_world_checksum(w);
  printf("AI race reloaded into the first world: %u ticks, checksum %016llx (%s)\n", wm_world_tick(w),
         (unsigned long long)c3, c3 == o.checksum && wm_world_tick(w) == o.ticks ? "same" : "DIFFERENT");
  o.ok = (quick || (race_closed(w) && results == N_AI && finished >= N_AI / 2)) && c2 == o.checksum &&
         wm_world_tick(w2) == o.ticks && c3 == o.checksum && wm_world_tick(w) == o.ticks && bad_mem && bad_snap &&
         tacks > 0;
done:
  free(snap);
  free(mem);
  wm_world_free(w);
  wm_world_free(w2);
  wm_course_free(f.course);
  wm_venue_free(f.venue);
  wm_perf_free(f.perf);
  return o;
}

int main(int argc, char** argv) {
  const char* data = argc > 1 ? argv[1] : "data";
  const char* courses = argc > 2 ? argv[2] : "game/data/courses";
  if (wm_api_version() != WM_API_VERSION) {
    fprintf(stderr, "library API version %d, header %d\n", wm_api_version(), WM_API_VERSION);
    return 1;
  }
  const int quick = argc > 3 && strcmp(argv[3], "quick") == 0;
  const outcome a = run_race(data, courses, 1);
  const outcome b = quick ? a : run_race(data, courses, 0);
  const int same = a.checksum == b.checksum && a.ticks == b.ticks;
  if (!quick) printf("second run: %s\n", same ? "same ticks and checksum" : "DIFFERENT");
  const int fs = free_sail(data);
  const int sc = scenario(data, courses);
  const ai_outcome ai = run_ai_race(data, courses, quick);
  const int ok = a.ok && b.ok && same && fs && sc && ai.ok;
  printf("%s\n", ok ? "OK" : "FAILED");
  return ok ? 0 : 1;
}
