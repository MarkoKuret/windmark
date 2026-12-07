// Racing rules scenarios (rules.md §13): two or three scripted boats, headless, with the expected obligation,
// states and penalties.
#include <cmath>
#include <string>
#include <vector>

#include "course/geometry.h"
#include "rules_harness.h"

using namespace wm_test;
using wm::KcState;
using wm::RuleCode;
using wm::Vec2;

namespace {

constexpr float kBeat = 45.0f * 0.0174532924f;

// Starboard boat S (0) at (0, 400) close-hauled; port boat P (1) close-hauled on a course that meets S's track
// `lead` seconds after S passes the meeting point (negative: P arrives first).
RulesRig port_starboard(float lead, float v = 3.0f) {
  RulesRig rig(2);
  const float ps = heading_for(0.0f, kBeat), pp = heading_for(0.0f, -kBeat);
  const float T = 12.0f;
  const Vec2 S0{0.0f, 400.0f};
  const Vec2 meet = wm::v_add(S0, wm::v_scale(wm::dir(ps), v * T));
  const Vec2 P0 = wm::v_sub(meet, wm::v_scale(wm::dir(pp), v * (T + lead)));
  rig.b[0] = {S0, ps, v, 0.0f};
  rig.b[1] = {P0, pp, v, 0.0f};
  rig.to_prep();
  return rig;
}

}  // namespace

TEST_CASE("rules: port and starboard on a beat") {
  SUBCASE("port boat ducks: clear") {
    RulesRig rig = port_starboard(4.0f);
    rig.watch(25.0f);
    const wm::PairRecord* r = nullptr;
    (void)r;
    CHECK(rig.max_kc(0, 1) == KcState::clear);
    CHECK(rig.penalties(1) == 0);
    CHECK(rig.penalties(0) == 0);
  }
  SUBCASE("port boat on a collision course, crosses ahead after the warning: no penalty") {
    RulesRig rig = port_starboard(0.0f);
    // Warned 1 to 4 s out, the port boat bears away hard to pass astern.
    bool warned = false;
    for (int k = 0; k < 500; ++k) {
      rig.watch_step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (!warned && r != nullptr && r->kc_state == KcState::warning) {
        warned = true;
        CHECK(r->kc_giver == 1);
        CHECK(r->kc_rule == RuleCode::r10);
        rig.b[1].psi = wm::wrap_2pi(rig.b[1].psi + 60.0f * wm::DEG);  // bears away onto a reach, well clear
      }
    }
    CHECK(warned);
    CHECK(rig.max_kc(0, 1) == KcState::warning);
    CHECK(rig.count(wm::RulesEventKind::rule_warning, 1) >= 1);
    CHECK(rig.penalties(1) == 0);
  }
  SUBCASE("port boat forces starboard to bear away: rule 10") {
    RulesRig rig = port_starboard(0.0f);
    for (int k = 0; k < 500; ++k) {
      rig.watch_step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (r != nullptr && r->kc_state == KcState::breach && rig.b[0].r == 0.0f && rig.penalties(1) == 0) {
        // S keeps her course a little, then bears away to avoid the collision.
      }
      if (rig.penalties(1) > 0 && rig.b[0].r == 0.0f) rig.b[0].r = -20.0f * wm::DEG;
      if (std::fabs(wm::angle_diff(rig.b[0].psi, heading_for(0.0f, kBeat))) > 60.0f * wm::DEG) rig.b[0].r = 0.0f;
    }
    CHECK(rig.max_kc(0, 1) == KcState::breach);
    CHECK(rig.penalties(1, RuleCode::r10) == 1);
    CHECK(rig.penalties(0) == 0);
    CHECK(rig.rules.boat(1).pending.size() == 1);
  }
  SUBCASE("collision: rule 10 at once") {
    RulesRig rig = port_starboard(0.0f);
    int since_breach = -1;
    for (int k = 0; k < 500; ++k) {
      rig.watch_step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (since_breach < 0 && r != nullptr && r->kc_state == KcState::breach) since_breach = 0;
      if (since_breach < 0) continue;
      if (since_breach == 0) rig.touch(0, wm::ContactKind::boat, 1, 2.5f);
      ++since_breach;
    }
    REQUIRE(since_breach > 0);
    CHECK(rig.penalties(1, RuleCode::r10) == 1);
    // A damaging contact on the first tick of the breach: the starboard boat had no time to act, no rule 14
    // (with time and no action she gets it, below).
    CHECK(rig.penalties(0, RuleCode::r14) == 0);
    bool contact_incident = false;
    for (const wm::RulesEvent& e : rig.events) {
      if (e.kind == wm::RulesEventKind::incident && e.boat == 1 && e.contact) contact_incident = true;
    }
    CHECK(contact_incident);
  }
  SUBCASE("hard collision whose bounce slows the starboard boat: still rule 14 (WM-157)") {
    // The rules see the contact on the tick after the collision step, when the bounce has already cut the
    // starboard boat's speed and turned her: that is not her acting to avoid the contact.
    RulesRig rig = port_starboard(0.0f, 3.9f);
    int since_breach = -1;
    for (int k = 0; k < 500; ++k) {
      rig.watch_step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (since_breach < 0 && r != nullptr && r->kc_state == KcState::breach) since_breach = 0;
      if (since_breach < 0) continue;
      if (since_breach == 22) {
        rig.touch(0, wm::ContactKind::boat, 1, 3.9f);
        rig.b[0].v *= 0.5f;
        rig.b[0].psi = wm::wrap_2pi(rig.b[0].psi + 15.0f * wm::DEG);
        rig.b[1].v *= 0.5f;
      }
      ++since_breach;
    }
    REQUIRE(since_breach > 22);
    CHECK(rig.penalties(1, RuleCode::r10) == 1);
    CHECK(rig.penalties(0, RuleCode::r14) == 1);
  }
  SUBCASE("starboard boat bore away before a hard collision: no rule 14") {
    RulesRig rig = port_starboard(0.0f, 3.9f);
    int since_breach = -1;
    for (int k = 0; k < 500; ++k) {
      rig.watch_step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (since_breach < 0 && r != nullptr && r->kc_state == KcState::breach) since_breach = 0;
      if (since_breach < 0) continue;
      // She acts once it is clear P is not keeping clear: 12 degrees down in 0.6 s; the contact 1.1 s after.
      if (since_breach == 0) rig.b[0].r = -20.0f * wm::DEG;
      if (since_breach == 12) rig.b[0].r = 0.0f;
      if (since_breach == 22) rig.touch(0, wm::ContactKind::boat, 1, 3.9f);
      ++since_breach;
    }
    REQUIRE(since_breach > 22);
    CHECK(rig.penalties(1, RuleCode::r10) == 1);
    CHECK(rig.penalties(0, RuleCode::r14) == 0);
    CHECK(rig.penalties(0) == 0);
  }
  SUBCASE("hard collision too soon after the breach began for her to act: no rule 14") {
    // The port boat only gets onto the collision course 0.4 s before the contact (here she tacks onto port right
    // under the starboard boat's bow): the starboard boat had no time to see it and act.
    RulesRig rig = port_starboard(0.0f, 3.9f);
    int since_breach = -1;
    for (int k = 0; k < 500; ++k) {
      rig.watch_step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (since_breach < 0 && r != nullptr && r->kc_state == KcState::breach) since_breach = 0;
      if (since_breach < 0) continue;
      if (since_breach == 8) rig.touch(0, wm::ContactKind::boat, 1, 3.9f);
      ++since_breach;
    }
    REQUIRE(since_breach > 8);
    CHECK(rig.penalties(1, RuleCode::r10) == 1);
    CHECK(rig.penalties(0) == 0);
  }
}

TEST_CASE("rules: rule 16, the starboard boat changing course") {
  SUBCASE("bears away onto a ducking port boat: 16.2") {
    RulesRig rig = port_starboard(2.5f);
    rig.watch(8.0f);  // 4 s before S passes the meeting point
    REQUIRE(rig.max_kc(0, 1) == KcState::clear);
    rig.b[0].r = -15.0f * wm::DEG;
    rig.watch(2.0f);
    rig.b[0].r = 0.0f;
    rig.watch(10.0f);
    CHECK(rig.penalties(0, RuleCode::r16_2) == 1);
    CHECK(rig.penalties(1) == 0);
  }
  SUBCASE("luffs into a port boat crossing ahead with no escape: 16.1") {
    RulesRig rig = port_starboard(-4.0f);
    rig.watch(8.5f);
    REQUIRE(rig.max_kc(0, 1) != KcState::breach);
    rig.b[0].r = 40.0f * wm::DEG;
    rig.watch(1.0f);
    rig.b[0].r = 0.0f;
    rig.watch(10.0f);
    CHECK(rig.penalties(0, RuleCode::r16_1) == 1);
    CHECK(rig.penalties(1) == 0);
  }
  SUBCASE("luffs earlier; the port boat could have kept clear: rule 10") {
    RulesRig rig = port_starboard(-4.0f);
    rig.watch(7.5f);
    rig.b[0].r = 40.0f * wm::DEG;
    rig.watch(1.0f);
    rig.b[0].r = 0.0f;
    rig.watch(10.0f);
    CHECK(rig.penalties(0) == 0);
    CHECK(rig.penalties(1, RuleCode::r10) == 1);
  }
}

TEST_CASE("rules: tacking too close") {
  // Both on port close-hauled; T (0) is ahead of Q (1), `ahead` m between the reference points and `right` m to
  // leeward, and tacks onto starboard across Q's bow.
  auto setup = [](float rate, float t_speed, float ahead, float right) {
    RulesRig rig(2);
    const float pp = heading_for(0.0f, -kBeat);
    const Vec2 f = wm::dir(pp);
    const Vec2 Q0{-20.0f, 380.0f};
    const Vec2 T0 = wm::v_add(wm::v_add(Q0, wm::v_scale(f, ahead)), wm::v_scale({f.y, -f.x}, right));
    rig.b[0] = {T0, pp, 3.0f, 0.0f};
    rig.b[1] = {Q0, pp, 3.5f, 0.0f};
    rig.to_prep();
    rig.b[0].r = -rate;  // turning to port, through the wind
    rig.b[0].v = t_speed;
    return rig;
  };
  SUBCASE("the port boat cannot avoid her while she tacks: 13") {
    RulesRig rig = setup(15.0f * wm::DEG, 1.0f, 14.4f, 0.0f);
    bool tacking_seen = false;
    for (int k = 0; k < 400; ++k) {
      rig.watch_step();
      tacking_seen = tacking_seen || rig.rules.boat(0).tacking;
      if (std::fabs(wm::angle_diff(rig.b[0].psi, heading_for(0.0f, kBeat))) < 2.0f * wm::DEG) rig.b[0].r = 0.0f;
    }
    CHECK(tacking_seen);
    CHECK(rig.penalties(0, RuleCode::r13) == 1);
    CHECK(rig.penalties(1) == 0);
  }
  SUBCASE("tack completed farther ahead: the port boat could keep clear, rule 10") {
    RulesRig rig = setup(90.0f * wm::DEG, 1.5f, 12.0f, 3.0f);
    for (int k = 0; k < 400; ++k) {
      rig.watch_step();
      if (std::fabs(wm::angle_diff(rig.b[0].psi, heading_for(0.0f, kBeat))) < 5.0f * wm::DEG) {
        rig.b[0].r = 0.0f;
        rig.b[0].psi = heading_for(0.0f, kBeat);
      }
    }
    CHECK(rig.penalties(0) == 0);
    CHECK(rig.penalties(1, RuleCode::r10) == 1);
  }
  SUBCASE("tack completed, the port boat still has no escape: 15 against the tacker") {
    RulesRig rig = setup(90.0f * wm::DEG, 1.5f, 10.0f, 3.0f);
    for (int k = 0; k < 400; ++k) {
      rig.watch_step();
      if (std::fabs(wm::angle_diff(rig.b[0].psi, heading_for(0.0f, kBeat))) < 5.0f * wm::DEG) {
        rig.b[0].r = 0.0f;
        rig.b[0].psi = heading_for(0.0f, kBeat);
      }
    }
    CHECK(rig.penalties(0, RuleCode::r15) == 1);
    CHECK(rig.penalties(0, RuleCode::r13) == 0);
    CHECK(rig.penalties(1) == 0);
  }
}

TEST_CASE("rules: rule 17, proper course of a leeward boat from clear astern") {
  // Starboard tack close-hauled; the leeward boat L (1) comes up from clear astern to leeward of W (0). Racing
  // (after the start) unless `prestart`.
  auto setup = [](float lateral, float v_leeward, bool prestart = false) {
    RulesRig rig(2);
    const float ps = heading_for(0.0f, kBeat);
    const Vec2 f = wm::dir(ps);
    const Vec2 left{-f.y, f.x};  // leeward on starboard tack is to the left
    const Vec2 W0{50.0f, 300.0f};
    const Vec2 L0 = wm::v_add(wm::v_sub(W0, wm::v_scale(f, 12.0f)), wm::v_scale(left, lateral));
    if (prestart) {
      rig.b[0] = {W0, ps, 3.0f, 0.0f};
      rig.b[1] = {L0, ps, v_leeward, 0.0f};
      rig.to_prep();
    } else {
      rig.start_at({{W0, ps, 3.0f, 0.0f}, {L0, ps, v_leeward, 0.0f}});
    }
    return rig;
  };
  auto luff_from_overlap = [](RulesRig& rig) {
    for (int k = 0; k < 400 && rig.rules.pair(0, 1) == nullptr; ++k) rig.step();
    int flagged = 0;
    for (int k = 0; k < 600; ++k) {
      rig.watch_step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (r != nullptr && r->rule17_holder == 1) ++flagged;
      if (flagged == 20 && rig.b[1].r == 0.0f) rig.b[1].r = 10.0f * wm::DEG;  // luff to 25 degrees
      if (std::fabs(wm::wrap_pi(0.0f - rig.b[1].psi)) < 25.0f * wm::DEG) rig.b[1].r = 0.0f;
      if (rig.penalties(1) > 0 || rig.penalties(0) > 0) break;
    }
    return flagged;
  };
  SUBCASE("overlap within 2 L, then luffs above her proper course: 17") {
    RulesRig rig = setup(9.0f, 4.0f);
    CHECK(luff_from_overlap(rig) > 0);
    CHECK(rig.penalties(1, RuleCode::r17) == 1);
    CHECK(rig.penalties(0) == 0);
  }
  SUBCASE("the same before the starting signal: no proper course, no 17; the windward boat keeps clear") {
    RulesRig rig = setup(9.0f, 4.0f, true);
    CHECK(luff_from_overlap(rig) > 0);
    CHECK(rig.penalties(1) == 0);
    CHECK(rig.penalties(0, RuleCode::r11) == 1);
  }
  SUBCASE("overlap established from 3 L to leeward: no flag, she may luff") {
    RulesRig rig = setup(22.0f, 3.3f);
    bool flagged = false;
    for (int k = 0; k < 400; ++k) {
      rig.watch_step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (r != nullptr && r->rule17_holder >= 0) flagged = true;
    }
    CHECK(!flagged);
    rig.b[1].r = 10.0f * wm::DEG;
    for (int k = 0; k < 600; ++k) {
      rig.watch_step();
      if (std::fabs(wm::wrap_pi(0.0f - rig.b[1].psi)) < 25.0f * wm::DEG) rig.b[1].r = 0.0f;
    }
    CHECK(rig.penalties(1) == 0);
    CHECK(rig.penalties(0, RuleCode::r11) == 1);  // the windward boat did not keep clear
  }
  SUBCASE("the overlap begins while the windward boat is tacking: flagged (no tacking exception since 2025)") {
    RulesRig rig(2);
    const Vec2 W0{50.0f, 300.0f};
    // W tacks slowly from port onto starboard; L comes from astern on starboard, to leeward.
    rig.start_at({{W0, 3.0f * wm::DEG, 2.5f, 0.0f}, {{W0.x - 5.0f, W0.y - 13.0f}, heading_for(0.0f, 15.0f * wm::DEG), 4.0f, 0.0f}});
    rig.b[0].r = -2.0f * wm::DEG;
    bool flagged = false, w_tacking = false;
    for (int k = 0; k < 400 && !flagged; ++k) {
      rig.step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (r != nullptr && r->rule17_holder == 1) {
        flagged = true;
        w_tacking = rig.rules.boat(0).tacking;
      }
    }
    CHECK(flagged);
    CHECK(w_tacking);
  }
}

TEST_CASE("rules: barging at the committee boat") {
  // Before the start, starboard tack, running down the line towards the committee boat at (100, 0): the windward
  // boat W (0) squeezes in between the leeward boat L (1) and the committee boat.
  RulesRig rig(2);
  const float ps = heading_for(0.0f, kBeat);
  rig.b[1] = {{80.0f, -25.0f}, ps, 3.0f, 0.0f};
  rig.b[0] = {{88.0f, -19.0f}, wm::wrap_2pi(ps - 10.0f * wm::DEG), 3.2f, 0.0f};
  rig.to_prep();
  rig.watch(15.0f);
  CHECK(rig.penalties(0, RuleCode::r11) == 1);
  CHECK(rig.penalties(1) == 0);
  for (const wm::PairRecord& r : rig.rules.pairs()) CHECK(r.room_rule == RuleCode::none);
}

TEST_CASE("rules: rule 22") {
  SUBCASE("an OCS boat returning hits a starting boat: 22.1") {
    RulesRig rig(2);
    rig.b[0] = {{0.0f, -30.0f}, 0.0f, 0.0f, 0.0f};
    rig.b[1] = {{20.0f, -30.0f}, 0.0f, 0.0f, 0.0f};
    rig.to_prep();
    rig.b[0].p = {0.0f, 5.0f};  // over the line at the gun
    while (rig.n <= rig.gun()) rig.step();
    REQUIRE(rig.race.boat(0).ocs);
    rig.b[0] = {{0.0f, 5.0f}, wm::PI, 2.0f, 0.0f};       // returning, heading south
    rig.b[1] = {{1.5f, -12.0f}, 0.0f, 2.0f, 0.0f};       // starting, heading north
    bool hit = false;
    for (int k = 0; k < 200; ++k) {
      rig.watch_step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (r != nullptr && !hit && r->gap < 0.2f) {
        CHECK(r->kc_rule == RuleCode::r21_1);
        CHECK(r->kc_giver == 0);
        rig.touch(0, wm::ContactKind::boat, 1, 1.0f);
        hit = true;
      }
    }
    CHECK(hit);
    CHECK(rig.penalties(0, RuleCode::r21_1) == 1);
    CHECK(rig.penalties(1) == 0);
  }
  SUBCASE("a boat doing a penalty turn hits another: 22.2") {
    RulesRig rig(2);
    rig.b[0] = {{-40.0f, 300.0f}, heading_for(0.0f, kBeat), 3.0f, 0.0f};
    rig.b[1] = {{-40.0f, 330.0f}, heading_for(0.0f, kBeat), 3.0f, 0.0f};
    rig.to_prep();
    rig.touch(0, wm::ContactKind::mark, 2);  // not a mark she may touch yet: no penalty before her start
    rig.step();
    CHECK(rig.penalties(0) == 0);
    // Give boat 0 a penalty by touching the pin before starting (a starting mark).
    rig.touch(0, wm::ContactKind::mark, 1);
    rig.step();
    REQUIRE(rig.penalties(0, RuleCode::r31) == 1);
    rig.b[0].r = -20.0f * wm::DEG;
    bool turning = false;
    const std::uint32_t t_pen = rig.n;
    // Until then the turn is an ordinary bear-away and gybe: she keeps her rights (§9.3).
    for (int k = 0; k < 140; ++k) {
      rig.watch_step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (r != nullptr) CHECK(r->kc_rule != RuleCode::r21_2);
    }
    // She bears away from the beat: the gybe comes 135° into the turn and rule 21.2 90° after it (§9.3), 11 s in.
    for (int k = 0; k < 300; ++k) {
      rig.watch_step();
      turning = turning || rig.rules.boat(0).turning_for_penalty;
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (turning && r != nullptr && r->kc_rule == RuleCode::r21_2 && rig.n > t_pen + 70) {
        CHECK(r->kc_giver == 0);
        rig.touch(0, wm::ContactKind::boat, 1, 1.0f);
        rig.step();
        break;
      }
    }
    CHECK(turning);
    CHECK(rig.penalties(0, RuleCode::r21_2) == 1);
  }
}

TEST_CASE("rules: penalty turns, deadline and disqualification") {
  auto penalised = []() {
    RulesRig rig(1);
    rig.b[0] = {{-40.0f, -150.0f}, heading_for(0.0f, kBeat), 3.0f, 0.0f};
    rig.to_prep();
    rig.touch(0, wm::ContactKind::mark, 1);  // the pin before starting: rule 31
    rig.step();
    REQUIRE(rig.rules.boat(0).pending.size() == 1);
    return rig;
  };
  SUBCASE("a 360 with a tack and a gybe serves it") {
    RulesRig rig = penalised();
    rig.b[0].r = -20.0f * wm::DEG;
    rig.run(19.0f);
    CHECK(rig.count(wm::RulesEventKind::penalty_served, 0) == 1);
    CHECK(rig.rules.boat(0).pending.empty());
    CHECK(rig.rules.boat(0).served == 1);
  }
  SUBCASE("a 360 with a 4 s pause does not") {
    RulesRig rig = penalised();
    rig.b[0].r = -20.0f * wm::DEG;
    rig.run(9.0f);
    rig.b[0].r = 0.0f;
    rig.run(4.0f);
    rig.b[0].r = -20.0f * wm::DEG;
    rig.run(9.0f);
    CHECK(rig.count(wm::RulesEventKind::penalty_served, 0) == 0);
    CHECK(rig.rules.boat(0).pending.size() == 1);
  }
  SUBCASE("fleet race: a turn inside the zone of the next mark counts") {
    RulesRig rig(1);
    rig.start_at({{{0.0f, 990.0f}, heading_for(0.0f, kBeat), 3.0f, 0.0f}});
    rig.touch(0, wm::ContactKind::mark, 2);  // the windward mark, her next mark: rule 31
    rig.step();
    REQUIRE(rig.rules.boat(0).pending.size() == 1);
    rig.b[0].p = {12.0f, 985.0f};  // within 3 L of the mark
    rig.b[0].v = 1.0f;
    rig.b[0].r = -20.0f * wm::DEG;
    rig.run(19.0f);
    CHECK(rig.count(wm::RulesEventKind::penalty_served, 0) == 1);
  }
  SUBCASE("match race: a turn inside the zone of the next mark does not (Appendix C)") {
    wm::RaceSettings ms = quick_settings();
    ms.race_type = wm::RaceType::match;
    ms.sequence = wm::SequenceKind::match;
    RulesRig rig(2, ms);
    CHECK(rig.race.zone_lengths() == 2.0f);
    rig.start_at({{{0.0f, 990.0f}, heading_for(0.0f, kBeat), 3.0f, 0.0f},
                  {{-90.0f, 700.0f}, heading_for(0.0f, kBeat), 0.0f, 0.0f}});
    rig.run(0.5f);
    REQUIRE(rig.rules.boat(1).pending.empty());
    rig.touch(0, wm::ContactKind::mark, 2);  // the windward mark: rule 31
    rig.step();
    REQUIRE(rig.rules.boat(0).pending.size() == 1);
    CHECK(rig.rules.boat(0).deadline_s < 0.0f);  // one penalty in a match: no deadline
    rig.b[0].p = {8.0f, 988.0f};  // within 2 L of the mark
    rig.b[0].v = 1.0f;
    rig.b[0].r = -20.0f * wm::DEG;
    rig.run(19.0f);
    CHECK(rig.count(wm::RulesEventKind::penalty_served, 0) == 0);
  }
  SUBCASE("a pause only to keep clear under 21.2 does not reset the turn") {
    wm::RaceSettings ps = quick_settings();
    ps.umpire = wm::UmpireMode::protest;  // the 21.2 breach of the pause is not penalised on its own
    RulesRig rig(2, ps);
    rig.b[0] = {{-40.0f, -150.0f}, heading_for(0.0f, kBeat), 3.0f, 0.0f};
    rig.b[1] = {{60.0f, -150.0f}, 0.0f, 0.0f, 0.0f};
    rig.to_prep();
    rig.touch(0, wm::ContactKind::mark, 1);
    rig.step();
    REQUIRE(rig.rules.boat(0).pending.size() == 1);
    rig.b[0].r = -20.0f * wm::DEG;
    rig.run(13.0f);  // past the gybe (135°) and 90° on: taking the penalty (§9.3)
    REQUIRE(rig.rules.boat(0).turning_for_penalty);
    // Boat 1 comes slowly at her bow; she stops turning to keep clear for 4 s.
    rig.b[0].r = 0.0f;
    rig.b[0].v = 0.0f;
    const wm::Vec2 f = wm::dir(rig.b[0].psi);
    rig.b[1] = {wm::v_add(rig.b[0].p, wm::v_scale(f, 9.2f)), wm::wrap_2pi(rig.b[0].psi + wm::PI), 0.5f, 0.0f};
    bool kept_clear = false;
    for (int k = 0; k < 80; ++k) {
      rig.step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (r != nullptr && r->kc_rule == RuleCode::r21_2 && r->kc_giver == 0 && r->kc_state != KcState::clear)
        kept_clear = true;
    }
    CHECK(kept_clear);
    rig.b[1].v = 0.0f;
    rig.b[0].v = 3.0f;
    rig.b[0].r = -20.0f * wm::DEG;
    rig.run(10.0f);
    CHECK(rig.count(wm::RulesEventKind::penalty_served, 0) == 1);
    CHECK(rig.rules.boat(0).pending.empty());
  }
  SUBCASE("not completed within 120 s of the incident: disqualified, no extra penalty") {
    RulesRig rig = penalised();
    rig.run(110.0f);
    CHECK(rig.rules.boat(0).pending.size() == 1);
    CHECK(rig.rules.boat(0).deadline_s > 9.0f);
    CHECK(rig.rules.boat(0).deadline_s < 10.5f);
    // A turn still in progress when the time runs out does not save her.
    rig.b[0].r = -20.0f * wm::DEG;
    rig.run(10.5f);
    CHECK(rig.count(wm::RulesEventKind::penalty_served, 0) == 0);
    CHECK(rig.count(wm::RulesEventKind::penalty_late, 0) == 1);
    CHECK(rig.count(wm::RulesEventKind::disqualified, 0) == 1);
    CHECK(rig.penalties(0) == 1);
    CHECK(rig.rules.boat(0).dsq);
    CHECK(rig.race.boat(0).code == wm::ScoreCode::DSQ);
    for (const wm::RulesEvent& e : rig.events) {
      if (e.kind == wm::RulesEventKind::disqualified) CHECK(e.rule == RuleCode::late);
    }
  }
  SUBCASE("three pending: disqualified") {
    RulesRig rig = penalised();
    rig.run(3.5f);
    rig.touch(0, wm::ContactKind::course_object, 0);  // the committee boat, a starting mark
    rig.step();
    rig.run(3.5f);
    rig.run(10.0f);
    rig.touch(0, wm::ContactKind::mark, 1);  // the pin again, 10 s later
    rig.step();
    CHECK(rig.count(wm::RulesEventKind::disqualified, 0) == 1);
    CHECK(rig.rules.boat(0).dsq);
    CHECK(rig.race.boat(0).ghost);
    CHECK(rig.race.boat(0).code == wm::ScoreCode::DSQ);
  }
}

TEST_CASE("rules: penalty turn resets and the match-race zone flag (§9.3, §11.2)") {
  using wm::TurnReset;
  constexpr float kRate = 20.0f * wm::DEG;
  auto penalised = []() {
    RulesRig rig(1);
    rig.b[0] = {{-40.0f, -150.0f}, heading_for(0.0f, kBeat), 3.0f, 0.0f};
    rig.to_prep();
    rig.touch(0, wm::ContactKind::mark, 1);
    rig.step();
    REQUIRE(rig.rules.boat(0).pending.size() == 1);
    return rig;
  };
  // A match race, both boats started, boat 0 at `at` with a rule 31 penalty (the windward mark).
  auto match = [](const KBoat& at, wm::RaceType type) {
    wm::RaceSettings ms = quick_settings();
    ms.race_type = type;
    if (type == wm::RaceType::match) ms.sequence = wm::SequenceKind::match;
    RulesRig rig(2, ms);
    rig.start_at({at, {{-90.0f, 700.0f}, heading_for(0.0f, kBeat), 0.0f, 0.0f}});
    rig.run(0.5f);
    rig.touch(0, wm::ContactKind::mark, 2);
    rig.step();
    REQUIRE(rig.rules.boat(0).pending.size() == 1);
    return rig;
  };
  SUBCASE("a pause of more than 3 s: paused, with its tick") {
    RulesRig rig = penalised();
    rig.b[0].r = -kRate;
    rig.run(9.0f);
    REQUIRE(rig.rules.boat(0).turning_for_penalty);
    CHECK(rig.rules.boat(0).turn_reset == TurnReset::none);
    rig.b[0].r = 0.0f;
    const std::uint32_t n0 = rig.n;
    rig.run(4.0f);
    const wm::BoatRules& br = rig.rules.boat(0);
    CHECK(br.turn_reset == TurnReset::paused);
    CHECK(br.turn_reset_tick >= n0 + 60);
    CHECK(br.turn_reset_tick <= n0 + 63);
    CHECK_FALSE(br.turning_for_penalty);
    CHECK_FALSE(br.turn_in_zone);
  }
  SUBCASE("a reversal of more than 20°: reversed") {
    RulesRig rig = penalised();
    rig.b[0].r = -kRate;
    rig.run(9.0f);
    rig.b[0].r = kRate;
    const std::uint32_t n0 = rig.n;
    rig.run(2.0f);
    const wm::BoatRules& br = rig.rules.boat(0);
    CHECK(br.turn_reset == TurnReset::reversed);
    CHECK(br.turn_reset_tick > n0 + 15);
    CHECK(br.turn_reset_tick < n0 + 25);
  }
  SUBCASE("a served turn and a turn that never started report no reset") {
    RulesRig rig = penalised();
    rig.b[0].r = -kRate;
    rig.run(0.3f);  // under the 0.5 s start
    rig.b[0].r = 0.0f;
    rig.run(4.0f);
    CHECK(rig.rules.boat(0).turn_reset == TurnReset::none);
    rig.b[0].r = -kRate;
    rig.run(19.0f);
    REQUIRE(rig.count(wm::RulesEventKind::penalty_served, 0) == 1);
    CHECK(rig.rules.boat(0).turn_reset == TurnReset::none);
  }
  SUBCASE("match race: entering the zone of the next mark resets the turn and sets the zone flag") {
    RulesRig rig = match({{0.0f, 900.0f}, 0.0f, 1.0f, 0.0f}, wm::RaceType::match);
    rig.b[0].r = -kRate;
    rig.run(3.0f);
    REQUIRE(rig.rules.boat(0).turning_for_penalty);
    CHECK_FALSE(rig.rules.boat(0).turn_in_zone);
    rig.b[0].p = {8.0f, 988.0f};  // within 2 L of the windward mark
    const std::uint32_t n0 = rig.n;
    rig.step();
    const wm::BoatRules& br = rig.rules.boat(0);
    CHECK(br.turn_in_zone);
    CHECK(br.turn_reset == TurnReset::zone);
    CHECK(br.turn_reset_tick == n0);
    CHECK_FALSE(br.turning_for_penalty);
    rig.run(5.0f);  // still turning inside: nothing counts, nothing more is reset
    CHECK(rig.rules.boat(0).turn_in_zone);
    CHECK(rig.rules.boat(0).turn_reset_tick == n0);
    CHECK(std::fabs(rig.rules.boat(0).turn_progress) == 0.0f);
    rig.b[0].p = {0.0f, 900.0f};
    rig.step();
    CHECK_FALSE(rig.rules.boat(0).turn_in_zone);
  }
  SUBCASE("fleet race: the zone does not matter") {
    RulesRig rig = match({{0.0f, 900.0f}, 0.0f, 1.0f, 0.0f}, wm::RaceType::fleet);
    rig.b[0].r = -kRate;
    rig.run(3.0f);
    rig.b[0].p = {8.0f, 988.0f};
    rig.run(1.0f);
    CHECK_FALSE(rig.rules.boat(0).turn_in_zone);
    CHECK(rig.rules.boat(0).turn_reset == TurnReset::none);
    CHECK(rig.rules.boat(0).turning_for_penalty);
  }
  SUBCASE("match race: rounding a mark outside its zone resets the turn") {
    // A wide circle (40 m) around the windward mark, left to port: she rounds it during the turn.
    RulesRig rig = match({{40.0f, 1000.0f}, 0.0f, 40.0f * kRate, -kRate}, wm::RaceType::match);
    bool rounded = false;
    std::uint32_t n_round = 0;
    for (int k = 0; k < 400 && !rounded; ++k) {
      const std::uint32_t n0 = rig.n;
      rig.step();
      if (rig.race.boat(0).last_rounded == 1) {
        rounded = true;
        n_round = n0;
      }
    }
    REQUIRE(rounded);
    const wm::BoatRules& br = rig.rules.boat(0);
    CHECK(br.turn_reset == TurnReset::rounded);
    CHECK(br.turn_reset_tick == n_round);
    CHECK_FALSE(br.turn_in_zone);
    CHECK(rig.count(wm::RulesEventKind::penalty_served, 0) == 0);
  }
}

TEST_CASE("rules: mark touches") {
  RulesRig rig(1);
  rig.start_at({{{0.0f, 900.0f}, heading_for(0.0f, kBeat), 3.0f, 0.0f}});
  rig.touch(0, wm::ContactKind::mark, 3);  // l, not a mark of her leg
  rig.step();
  CHECK(rig.penalties(0) == 0);
  rig.touch(0, wm::ContactKind::mark, 2);  // w, her next mark
  rig.step();
  CHECK(rig.penalties(0, RuleCode::r31) == 1);
  CHECK(rig.count(wm::RulesEventKind::mark_touch, 0) == 1 + 0);
  rig.run(4.0f);
  rig.touch(0, wm::ContactKind::mark, 2);  // again within 10 s: no second penalty
  rig.step();
  CHECK(rig.penalties(0, RuleCode::r31) == 1);
}

TEST_CASE("rules: a mark touch and a Part 2 breach in one incident owe the Part 2 penalty (44.1(a))") {
  RulesRig rig = port_starboard(-1.0f);
  rig.touch(1, wm::ContactKind::mark, 1);  // the port boat touches the pin before starting: rule 31
  rig.step();
  REQUIRE(rig.penalties(1, RuleCode::r31) == 1);
  const std::uint32_t t31 = rig.rules.boat(1).pending.front().tick;
  rig.run(1.0f);
  rig.touch(1, wm::ContactKind::boat, 0);  // and hits the starboard boat 1 s later: rule 10
  rig.step();
  CHECK(rig.penalties(1, RuleCode::r10) == 1);
  CHECK(rig.count(wm::RulesEventKind::penalty_cancelled, 1) == 1);
  REQUIRE(rig.rules.boat(1).pending.size() == 1);
  CHECK(rig.rules.boat(1).pending.front().rule == RuleCode::r10);
  CHECK(rig.rules.boat(1).pending.front().tick == t31);
  CHECK(rig.rules.boat(1).pending.front().count == 1);
  CHECK(rig.rules.boat(1).received == 1);
}

TEST_CASE("rules: the same scenario gives the same events") {
  auto run = []() {
    RulesRig rig = port_starboard(-1.0f);
    rig.b[0].r = 4.0f * wm::DEG;
    rig.run(30.0f);
    std::vector<std::uint64_t> sig;
    for (const wm::RulesEvent& e : rig.events) {
      sig.push_back((static_cast<std::uint64_t>(e.tick) << 24) ^ (static_cast<std::uint64_t>(e.kind) << 16) ^
                    (static_cast<std::uint64_t>(e.rule) << 8) ^ static_cast<std::uint64_t>(e.boat + 1));
    }
    return sig;
  };
  const std::vector<std::uint64_t> a = run(), b = run();
  CHECK(!a.empty());
  CHECK(a == b);
}


namespace {

// One mark m (0, 300) to port, approached running south from above; the finish line is at y = 600.
std::string mark_course() {
  return R"({"schema": "windmark.course/1", "id": "t", "name": "T", "venue": "v", "frame": "world",
    "marks": [{"id": "rc", "type": "buoy", "at": {"x": 100, "y": 0}},
              {"id": "pin", "type": "buoy", "at": {"x": -100, "y": 0}},
              {"id": "m", "type": "buoy", "at": {"x": 0, "y": 300}},
              {"id": "f1", "type": "buoy", "at": {"x": -60, "y": 600}},
              {"id": "f2", "type": "buoy", "at": {"x": 60, "y": 600}}],
    "start": {"ends": ["pin", "rc"]}, "finish": {"ends": ["f1", "f2"]},
    "sequence": [{"mark": "m", "round": "port"}]})";
}

}  // namespace

// Two boats on port tack broad-reaching (heading 150) to m, to be left to port: the inside boat 0 on a track `off`
// m to the right of the mark, the outside boat 1 `lat` m further right and `back` m behind.
struct Reach {
  Vec2 inside, outside;
  float h;
};
Reach reach(float off, float lat, float back, float dist = 45.0f) {
  const float h = 150.0f * wm::DEG;
  const Vec2 d = wm::dir(h), right{d.y, -d.x};
  const Vec2 M{0.0f, 300.0f};
  const Vec2 I0 = wm::v_add(wm::v_sub(M, wm::v_scale(d, dist)), wm::v_scale(right, off));
  const Vec2 O0 = wm::v_sub(wm::v_add(I0, wm::v_scale(right, lat)), wm::v_scale(d, back));
  return {I0, O0, h};
}

TEST_CASE("rules: mark-room at a port-rounding mark") {
  const Vec2 M{0.0f, 300.0f};
  SUBCASE("overlapped at the zone, the outside boat squeezes the inside: 18.2") {
    RulesRig rig(2, quick_settings(), mark_course());
    const Reach g = reach(4.0f, 6.0f, -1.0f, 18.0f);
    const Vec2 d = wm::dir(g.h), right{d.y, -d.x};
    const float hi = wm::compass(wm::v_sub(wm::v_add(M, wm::v_scale(right, 4.0f)), g.inside));
    const float ho = wm::compass(wm::v_sub(wm::v_add(M, wm::v_scale(right, 1.0f)), g.outside));
    rig.start_at({{g.inside, hi, 3.0f, 0.0f}, {g.outside, ho, 3.0f, 0.0f}});
    rig.step();
    const wm::PairRecord* r = rig.rules.pair(0, 1);
    REQUIRE(r != nullptr);
    CHECK(r->room_entitled == 0);
    CHECK(r->room_giver == 1);
    CHECK(r->room_rule == RuleCode::r18_2);
    CHECK(r->kc_giver == 0);  // the inside boat is windward: she keeps clear under 11 but is owed mark-room
    rig.run(8.0f);
    CHECK(rig.penalties(1, RuleCode::r18_2) == 1);
    CHECK(rig.penalties(0) == 0);
  }
  SUBCASE("the inside boat sails wide outside her corridor and hits: no exoneration") {
    RulesRig rig(2, quick_settings(), mark_course());
    const Reach g = reach(8.0f, 6.0f, 0.0f);
    rig.start_at({{g.inside, g.h, 3.0f, 0.0f}, {g.outside, g.h, 3.0f, 0.0f}});
    rig.run(8.0f);
    const wm::PairRecord* r = rig.rules.pair(0, 1);
    REQUIRE(r != nullptr);
    CHECK(r->room_entitled == 0);
    rig.b[0].psi = g.h + 20.0f * wm::DEG;  // away from the mark, into the outside boat
    bool hit = false;
    for (int k = 0; k < 200; ++k) {
      rig.step();
      const wm::PairRecord* q = rig.rules.pair(0, 1);
      if (q != nullptr && !hit && q->gap < 0.2f) {
        rig.touch(0, wm::ContactKind::boat, 1, 1.0f);
        hit = true;
      }
    }
    CHECK(hit);
    CHECK(rig.penalties(0, RuleCode::r11) == 1);
    CHECK(rig.penalties(1) == 0);
  }
  SUBCASE("clear astern at the zone, inside overlap late: no mark-room") {
    RulesRig rig(2, quick_settings(), mark_course());
    const Reach g = reach(8.0f, 6.0f, -14.0f);  // the outside boat 14 m ahead
    rig.start_at({{g.inside, g.h, 4.0f, 0.0f}, {g.outside, g.h, 3.0f, 0.0f}});
    bool overlapped_late = false, inside_entitled = false;
    for (int k = 0; k < 300; ++k) {
      rig.step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      if (r == nullptr || r->room_rule == RuleCode::none) continue;
      if (r->room_entitled == 0) inside_entitled = true;
      if (r->relation == wm::Relation::overlapped && r->room_entitled == 1) overlapped_late = true;
    }
    CHECK(overlapped_late);
    CHECK(!inside_entitled);
  }
  SUBCASE("tacking onto starboard in the zone, forcing a starboard boat above close-hauled: 18.3") {
    const wm::PolarVmg v = wm::polar_vmg(perf("wm7"), 5.0f);
    RulesRig rig(2, quick_settings(), mark_course());
    const float hs = heading_for(0.0f, v.up_twa), hp = heading_for(0.0f, -v.up_twa);
    const Vec2 T0{10.0f, 292.0f};
    const Vec2 S0 = wm::v_sub(T0, wm::v_scale(wm::dir(hs), 9.0f));
    rig.start_at({{T0, hp, 2.5f, 0.0f}, {S0, hs, 3.0f, 0.0f}});
    rig.b[0].r = -90.0f * wm::DEG;
    rig.b[0].v = 1.0f;
    for (int k = 0; k < 200; ++k) {
      rig.step();
      if (std::fabs(wm::angle_diff(rig.b[0].psi, hs)) < 5.0f * wm::DEG) {
        rig.b[0].r = 0.0f;
        rig.b[0].psi = hs;
      }
    }
    CHECK(rig.penalties(0, RuleCode::r18_3) == 1);
    CHECK(rig.penalties(1) == 0);
  }
}

namespace {

// A course whose first step is `seq` near (20, 300), approached running south from above, with the finish line to
// the north-west (so the beat after the mark is on starboard tack); `extra` adds marks.
std::string leeward_course(const std::string& seq, const std::string& extra) {
  return R"({"schema": "windmark.course/1", "id": "t", "name": "T", "venue": "v", "frame": "world",
    "marks": [{"id": "rc", "type": "buoy", "at": {"x": 100, "y": 0}},
              {"id": "pin", "type": "buoy", "at": {"x": -100, "y": 0}},
              {"id": "f1", "type": "buoy", "at": {"x": -260, "y": 600}},
              {"id": "f2", "type": "buoy", "at": {"x": -140, "y": 600}})" +
         extra + R"(],
    "start": {"ends": ["pin", "rc"]}, "finish": {"ends": ["f1", "f2"]},
    "sequence": [)" + seq + "]}";
}

// Two boats running south on port tack towards a mark at (20, 300) left to starboard: the inside leeward boat 0
// (right of way) on a track 6 m from it, the outside boat 1 alongside 4 m further out. 10 m before the mark both
// bear away from it together and sail on, away from the mark, still in the zone.
RulesRig sail_wide_past(const std::string& course) {
  RulesRig rig(2, quick_settings(), course);
  const float h = 178.0f * wm::DEG;
  rig.start_at({{{26.0f, 345.0f}, h, 3.0f, 0.0f}, {{30.0f, 345.0f}, h, 3.0f, 0.0f}});
  for (int k = 0; k < 2000 && rig.b[0].p.y > 310.0f; ++k) rig.step();
  rig.b[0].psi = rig.b[1].psi = 150.0f * wm::DEG;
  rig.run(10.0f);
  return rig;
}

}  // namespace

TEST_CASE("rules: 18.4, an inside right-of-way boat sailing wide before she gybes") {
  SUBCASE("at a mark: 18.4") {
    RulesRig rig = sail_wide_past(leeward_course(R"({"mark": "m", "round": "starboard"})",
                                                 R"(, {"id": "m", "type": "buoy", "at": {"x": 20, "y": 300}})"));
    CHECK(rig.penalties(0, RuleCode::r18_4) == 1);
    CHECK(rig.penalties(1) == 0);
  }
  SUBCASE("at a gate buoy: no 18.4") {
    // The other buoy far up the course, so that the boats stay assigned to g2 as they sail away from it.
    RulesRig rig = sail_wide_past(leeward_course(R"({"gate": ["g1", "g2"]})",
                                                 R"(, {"id": "g1", "type": "buoy", "at": {"x": 20, "y": 700}},
                                                      {"id": "g2", "type": "buoy", "at": {"x": 20, "y": 300}})"));
    CHECK(rig.penalties(0) == 0);
    CHECK(rig.penalties(1) == 0);
  }
}

TEST_CASE("rules: 18.2(b), the status ends only when the entitled boat leaves the zone") {
  // Overlapped on the approach, the outside boat 1 five metres ahead reaches the zone first (she is ahead; the inside
  // boat 0 is nearer the mark laterally but still outside). The inside boat is entitled from that tick, while she has
  // yet to reach the zone, and stays entitled when she enters; the outside boat squeezing her is penalised.
  const Vec2 M{0.0f, 300.0f};
  RulesRig rig(2, quick_settings(), mark_course());
  const Reach g = reach(4.0f, 6.0f, -5.0f, 34.0f);
  const Vec2 d = wm::dir(g.h), right{d.y, -d.x};
  const float hi = wm::compass(wm::v_sub(wm::v_add(M, wm::v_scale(right, 4.0f)), g.inside));
  const float ho = wm::compass(wm::v_sub(wm::v_add(M, wm::v_scale(right, 1.0f)), g.outside));
  rig.start_at({{g.inside, hi, 3.0f, 0.0f}, {g.outside, ho, 3.0f, 0.0f}});
  const float Z = 3.0f * rig.race.boat(0).L + 0.8f;
  int first = -1, held = 0;
  float d_inside_at_first = 0.0f;
  for (int k = 0; k < 200; ++k) {
    rig.step();
    const wm::PairRecord* r = rig.rules.pair(0, 1);
    const bool room = r != nullptr && r->room_rule == RuleCode::r18_2 && r->room_entitled == 0 && r->room_giver == 1;
    if (first < 0 && room) {
      first = k;
      d_inside_at_first = wm::v_dist(rig.b[0].p, M);
    }
    if (first >= 0 && room) ++held;
    if (first >= 0 && k - first >= 40) break;
  }
  REQUIRE(first >= 0);
  CHECK(d_inside_at_first > Z + 3.5f);  // the inside boat's bow was still outside the zone when the status was set
  CHECK(held >= 40);                    // and the status held through her entry (not dropped the next tick)
  rig.run(8.0f);
  CHECK(rig.penalties(1, RuleCode::r18_2) == 1);
  CHECK(rig.penalties(0) == 0);
}

TEST_CASE("rules: 18.2(a)(2), not overlapped when the first boat reaches the zone") {
  // Boat 1 is clear ahead but wide of the mark; boat 0, clear astern on the line to it, reaches the zone first.
  RulesRig rig(2, quick_settings(), mark_course());
  const float h = 185.0f * wm::DEG;
  rig.start_at({{{-4.0f, 333.0f}, h, 3.0f, 0.0f}, {{-34.0f, 320.0f}, h, 3.0f, 0.0f}});
  std::int32_t entitled = -2;
  bool clear_astern_then = false;
  for (int k = 0; k < 200 && entitled == -2; ++k) {
    rig.step();
    const wm::PairRecord* r = rig.rules.pair(0, 1);
    if (r != nullptr && r->room_rule == RuleCode::r18_2) {
      entitled = r->room_entitled;
      clear_astern_then = r->relation == wm::Relation::i_astern;
    }
  }
  CHECK(clear_astern_then);
  CHECK(entitled == 0);
}

TEST_CASE("rules: the zone is measured from the mark (its radius counts)") {
  auto course = [](float radius) {
    return R"({"schema": "windmark.course/1", "id": "t", "name": "T", "venue": "v", "frame": "world",
      "marks": [{"id": "rc", "type": "buoy", "at": {"x": 100, "y": 0}},
                {"id": "pin", "type": "buoy", "at": {"x": -100, "y": 0}},
                {"id": "m", "type": "buoy", "at": {"x": 0, "y": 300}, "radius": )" + std::to_string(radius) + R"(},
                {"id": "f1", "type": "buoy", "at": {"x": -60, "y": 600}},
                {"id": "f2", "type": "buoy", "at": {"x": 60, "y": 600}}],
      "start": {"ends": ["pin", "rc"]}, "finish": {"ends": ["f1", "f2"]},
      "sequence": [{"mark": "m", "round": "port"}]})";
  };
  // Two boats side by side, bows 3 m outside 3 L of the mark's centre, stopped.
  auto room_after = [&](float radius) {
    RulesRig rig(2, quick_settings(), course(radius));
    const float Z = 3.0f * rig.race.boat(0).L;
    const float bow = 3.455f;  // the wm7 outline's bow ahead of the reference point
    // Approached from the south (the start's jump to the place must not pass the mark).
    rig.start_at({{{-4.0f, 300.0f - Z - 3.0f - bow}, 0.0f, 0.0f, 0.0f},
                  {{-9.0f, 300.0f - Z - 3.0f - bow}, 0.0f, 0.0f, 0.0f}});
    rig.step();
    const wm::PairRecord* r = rig.rules.pair(0, 1);
    return r != nullptr ? r->room_rule : RuleCode::none;
  };
  CHECK(room_after(0.8f) == RuleCode::none);
  CHECK(room_after(6.0f) == RuleCode::r18_2);
}

TEST_CASE("rules: 18.3 only at a mark left to port") {
  // The 18.3 scenario of the port-rounding test with the mark moved to the right of the starboard boat's track, 4 m
  // off it 20 m ahead: she fetches it as a mark to be left to starboard.
  const wm::PolarVmg v = wm::polar_vmg(perf("wm7"), 5.0f);
  const float hs = heading_for(0.0f, v.up_twa), hp = heading_for(0.0f, -v.up_twa);
  const Vec2 f = wm::dir(hs);
  const std::string course = R"({"schema": "windmark.course/1", "id": "t", "name": "T", "venue": "v", "frame": "world",
    "marks": [{"id": "rc", "type": "buoy", "at": {"x": 100, "y": 0}},
              {"id": "pin", "type": "buoy", "at": {"x": -100, "y": 0}},
              {"id": "m", "type": "buoy", "at": {"x": 5.3, "y": 302.75}},
              {"id": "f1", "type": "buoy", "at": {"x": -60, "y": 600}},
              {"id": "f2", "type": "buoy", "at": {"x": 60, "y": 600}}],
    "start": {"ends": ["pin", "rc"]}, "finish": {"ends": ["f1", "f2"]},
    "sequence": [{"mark": "m", "round": "starboard"}]})";
  RulesRig rig(2, quick_settings(), course);
  const Vec2 T0{10.0f, 292.0f};
  const Vec2 S0 = wm::v_sub(T0, wm::v_scale(f, 9.0f));
  const Vec2 M{5.3f, 302.75f}, right{f.y, -f.x};
  REQUIRE(wm::v_dot(wm::v_sub(M, S0), right) > 2.0f);  // the mark is to the right of her track
  rig.start_at({{T0, hp, 2.5f, 0.0f}, {S0, hs, 3.0f, 0.0f}});
  rig.b[0].r = -90.0f * wm::DEG;
  rig.b[0].v = 1.0f;
  bool r183_room = false;
  for (int k = 0; k < 200; ++k) {
    rig.step();
    if (std::fabs(wm::angle_diff(rig.b[0].psi, hs)) < 5.0f * wm::DEG) {
      rig.b[0].r = 0.0f;
      rig.b[0].psi = hs;
    }
    const wm::PairRecord* r = rig.rules.pair(0, 1);
    if (r != nullptr && r->room_rule == RuleCode::r18_3) r183_room = true;
  }
  CHECK(!r183_room);
  CHECK(rig.penalties(0, RuleCode::r18_3) == 0);
}

TEST_CASE("rules: 18.1(a)(2), opposite tacks where one must tack at the mark and the other need not") {
  // Windward mark w (0, 1000) to port: a starboard boat beating to it (no tack needed to round) and a port boat
  // reaching in from the west (she must tack to round): rule 18 does not apply between them.
  RulesRig rig(2);
  rig.start_at({{{10.0f, 990.0f}, heading_for(0.0f, kBeat), 3.0f, 0.0f}, {{-15.0f, 995.0f}, 90.0f * wm::DEG, 3.0f, 0.0f}});
  rig.step();
  const wm::PairRecord* r = rig.rules.pair(0, 1);
  REQUIRE(r != nullptr);
  CHECK(r->room_rule == RuleCode::none);
}

TEST_CASE("rules: rule 18 at a finishing mark") {
  // Mark m (0, 200) to port, then the finish line y = 400 (x -60 .. 60); wind from the east, reaching north. Both
  // pass m, then approach the finish end f2 (60, 400), left to starboard: the inside boat 0 aims 4 m inside it, the
  // outside boat 1 squeezes towards 1 m inside it.
  const std::string course = R"({"schema": "windmark.course/1", "id": "t", "name": "T", "venue": "v", "frame": "world",
    "marks": [{"id": "rc", "type": "buoy", "at": {"x": 100, "y": 0}},
              {"id": "pin", "type": "buoy", "at": {"x": -100, "y": 0}},
              {"id": "m", "type": "buoy", "at": {"x": 0, "y": 200}},
              {"id": "f1", "type": "buoy", "at": {"x": -60, "y": 400}},
              {"id": "f2", "type": "buoy", "at": {"x": 60, "y": 400}}],
    "start": {"ends": ["pin", "rc"]}, "finish": {"ends": ["f1", "f2"]},
    "sequence": [{"mark": "m", "round": "port"}]})";
  RulesRig rig(2, quick_settings(), course);
  rig.twd = 0.5f * wm::PI;
  rig.start_at({{{52.0f, 170.0f}, 0.0f, 3.0f, 0.0f}, {{46.0f, 170.0f}, 0.0f, 3.0f, 0.0f}});
  for (int k = 0; k < 4000 && rig.b[0].p.y < 368.0f; ++k) rig.step();
  REQUIRE(rig.race.boat(0).next == 2);
  REQUIRE(rig.race.boat(1).next == 2);
  const Vec2 F2{60.0f, 400.0f};
  rig.b[0].psi = wm::compass(wm::v_sub(Vec2{F2.x - 4.0f, F2.y}, rig.b[0].p));
  rig.b[1].psi = wm::compass(wm::v_sub(Vec2{F2.x - 1.0f, F2.y}, rig.b[1].p));
  bool entitled = false;
  for (int k = 0; k < 200; ++k) {
    rig.step();
    const wm::PairRecord* r = rig.rules.pair(0, 1);
    if (r != nullptr && r->room_rule == RuleCode::r18_2 && r->room_entitled == 0 && r->room_giver == 1) entitled = true;
  }
  CHECK(entitled);
  CHECK(rig.penalties(1, RuleCode::r18_2) == 1);
  CHECK(rig.penalties(0) == 0);
}

TEST_CASE("rules: 18.2(d), an outside boat unable to give mark-room from the start of the overlap") {
  // Mark m (0, 300) to port, boats heading south. A status is set and ends (the entitled boat leaves the zone, the
  // other stays in it), then a new overlap begins (18.2(c)): the inside boat 0 at (-5, 320) moving at 3 m/s, the
  // outside boat 1 stopped across her mark-room path at (-8, 315), heading 135, so that she cannot give room.
  // `from_astern` says which boat came from clear astern into the overlap.
  auto overlap = [](int from_astern) {
    RulesRig rig(2, quick_settings(), mark_course());
    rig.start_at({{{-60.0f, 250.0f}, wm::PI, 0.0f, 0.0f}, {{-75.0f, 250.0f}, wm::PI, 0.0f, 0.0f}});
    const Vec2 E{-5.0f, 320.0f}, G{-8.0f, 315.0f};
    const float hG = 135.0f * wm::DEG;
    // The boat that will come from astern is in the zone alone and entitled; then she is out and the other in.
    const std::size_t k = static_cast<std::size_t>(from_astern), o = 1 - k;
    rig.b[k] = {{-5.0f, 312.0f}, wm::PI, 0.0f, 0.0f};
    rig.b[o] = {{-8.0f, 345.0f}, wm::PI, 0.0f, 0.0f};
    rig.run(0.1f);
    rig.b[0] = {E, wm::PI, 0.0f, 0.0f};
    rig.b[1] = {G, hG, 0.0f, 0.0f};
    rig.b[k].p.y = rig.b[k].p.y + 14.0f;  // clear astern of the other, out of the zone
    rig.run(0.1f);
    const wm::PairRecord* before = rig.rules.pair(0, 1);
    REQUIRE(before != nullptr);
    REQUIRE(before->room_rule == RuleCode::none);
    rig.b[0] = {E, wm::PI, 3.0f, 0.0f};
    rig.b[1] = {G, hG, 0.0f, 0.0f};
    rig.step();
    const wm::PairRecord* r = rig.rules.pair(0, 1);
    REQUIRE(r != nullptr);
    REQUIRE(r->relation == wm::Relation::overlapped);
    return std::make_pair(r->room_rule, r->room_entitled);
  };
  SUBCASE("the inside boat came from clear astern: no duty") {
    CHECK(overlap(0).first == RuleCode::none);
  }
  SUBCASE("the outside boat came from clear astern: she owes mark-room all the same") {
    const auto [rule, entitled] = overlap(1);
    CHECK(rule == RuleCode::r18_2);
    CHECK(entitled == 0);
  }
}

TEST_CASE("rules: overlap measured with the bowsprit in normal position") {
  // Two boats on starboard close-hauled, A (0) 0.8 m clear astern of B (1) by hull: her sprit (1.65 m, sail set)
  // reaches past B's stern line and makes them overlapped.
  auto relation = [](float sprit) {
    RulesRig rig(2);
    const float ps = heading_for(0.0f, kBeat);
    const Vec2 f = wm::dir(ps), left{-f.y, f.x};
    const Vec2 B0{50.0f, 300.0f};
    const float gap = 3.745f + 3.455f + 0.8f;  // wm7 stern and bow from the reference point, plus 0.8 m
    const Vec2 A0 = wm::v_add(wm::v_sub(B0, wm::v_scale(f, gap)), wm::v_scale(left, 4.0f));
    rig.start_at({{A0, ps, 3.0f, 0.0f}, {B0, ps, 3.0f, 0.0f}});
    rig.b[0].sprit = sprit;
    rig.step();
    const wm::PairRecord* r = rig.rules.pair(0, 1);
    REQUIRE(r != nullptr);
    return r->relation;
  };
  CHECK(relation(0.0f) == wm::Relation::i_astern);
  CHECK(relation(1.65f) == wm::Relation::overlapped);
}

TEST_CASE("rules: 18.2(d) at the zone, an inside overlap the outside boat could never answer (WM-177)") {
  // Mark m (0, 300) to port, boats running south. The outside boat G (1) creeps at 0.5 m/s towards the mark with her
  // bow 0.2 m outside the zone; the inside boat E (0) comes in at 5 m/s, overlapped inside her, on a mark-room path
  // that runs through G's hull. G reaches the zone first, 0.4 s after the overlap began (outside the 0.25 s doubt
  // window), and with her way off can neither turn nor slow out of the path. `from_astern` is the boat that was
  // clear astern before the overlap began.
  auto at_zone = [](int from_astern) {
    RulesRig rig(2, quick_settings(), mark_course());
    const Vec2 M{0.0f, 300.0f};
    const float Z = 3.0f * rig.race.boat(1).L + 0.8f;
    const float hG = 185.0f * wm::DEG;
    const Vec2 G{3.0f, 300.0f + Z + 0.2f + 3.455f};
    const Vec2 E{6.5f, G.y + 5.0f};
    const float hE = wm::compass(wm::v_sub(Vec2{-3.4f, 300.0f}, E));
    auto g_bow = [&]() { return wm::v_add(rig.b[1].p, wm::v_scale(wm::dir(rig.b[1].psi), 3.455f)); };
    rig.start_at({{{-60.0f, 250.0f}, wm::PI, 0.0f, 0.0f}, {{-75.0f, 250.0f}, wm::PI, 0.0f, 0.0f}});
    // A few ticks in the order before the overlap: the boat from astern further back.
    rig.b[0] = {E, hE, 0.0f, 0.0f};
    rig.b[1] = {G, hG, 0.0f, 0.0f};
    if (from_astern == 0) rig.b[0].p.y += 8.0f;
    else rig.b[1].p.y += 16.0f;
    rig.run(0.1f);
    const wm::PairRecord* before = rig.rules.pair(0, 1);
    REQUIRE(before != nullptr);
    REQUIRE(before->relation == (from_astern == 0 ? wm::Relation::i_astern : wm::Relation::i_ahead));
    REQUIRE(before->room_rule == RuleCode::none);
    rig.b[0] = {E, hE, 5.0f, 0.0f};
    rig.b[1] = {G, hG, 0.5f, 0.0f};
    int k_overlap = -1, k_zone = -1;
    RuleCode rule = RuleCode::none;
    std::int32_t entitled = -1;
    for (int k = 0; k < 20; ++k) {
      if (k_zone < 0 && wm::v_dist(g_bow(), M) <= Z) k_zone = k;  // G's bow in the zone on this tick
      rig.step();
      const wm::PairRecord* r = rig.rules.pair(0, 1);
      REQUIRE(r != nullptr);
      if (k_overlap < 0 && r->relation == wm::Relation::overlapped) k_overlap = k;
      if (k_zone >= 0 && k == k_zone + 2) {
        rule = r->room_rule;
        entitled = r->room_entitled;
        CHECK(r->relation == wm::Relation::overlapped);
        CHECK(wm::v_dist(rig.b[0].p, M) > Z + 3.5f);  // E's hull is still outside the zone: G reached it first
        break;
      }
    }
    CHECK(k_overlap == 0);
    CHECK(k_zone > 5);  // after the doubt window
    return std::make_pair(rule, entitled);
  };
  SUBCASE("the inside boat came from clear astern: no mark-room at the zone") {
    CHECK(at_zone(0).first == RuleCode::none);
  }
  SUBCASE("the outside boat came from clear astern: the inside boat is entitled at the zone") {
    const auto [rule, entitled] = at_zone(1);
    CHECK(rule == RuleCode::r18_2);
    CHECK(entitled == 0);
  }
}
