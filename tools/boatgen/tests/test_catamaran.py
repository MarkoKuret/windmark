"""A catamaran class (boatgen/cat.py, docs/specs/data_format.md 3.9): two hulls, each floating half the sailing
mass, the sidecar's outline round both hulls, hull points on both, the heel attitude of the pair, and the game
model's nodes.

Run from tools/boatgen: python3 -m unittest discover -s tests
"""
import os
import unittest

import numpy as np

from boatgen import cat, classfile, physics
from boatgen.build import make_boat

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
WMC = os.path.join(REPO, "data", "classes", "wmc.boat.json")


class CatamaranTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        np.seterr(all="ignore")
        cls.boat = make_boat(classfile.load(WMC), log=lambda *a: None)

    def test_two_hulls_float_the_boat(self):
        b = self.boat
        self.assertIsInstance(b, cat.CatBoat)
        h = cat.hydrostatics(b)
        self.assertLess(abs(h["displacement_error_pct"]), 0.5)
        self.assertAlmostEqual(h["hull_spacing_m"], b.cls["multihull"]["spacing"], places=3)

    def test_outline_and_hull_points(self):
        b = self.boat
        p = cat.perf_inputs(b)
        col = p["collision"]
        self.assertTrue(col["convex_ccw"])
        P = np.array(col["outline"])
        beam = b.cls["multihull"]["beam_overall"]
        self.assertAlmostEqual(P[:, 1].max() - P[:, 1].min(), beam, delta=0.05)
        hp = np.array(p["hull_points"])
        self.assertTrue(np.allclose(np.abs(hp[:, 1]), b.c))
        self.assertLessEqual(len(hp), 64)

    def test_heel_lifts_the_windward_hull(self):
        """Heeled, the boat floats on the leeward hull: the centreline rises (boat.md 5.6)."""
        a = cat.perf_inputs(self.boat)["heel_attitude"]
        rise = np.array(a["rise"])
        self.assertEqual(rise[0], 0.0)
        self.assertTrue((np.diff(rise) > 0).all())
        # by 15 deg the windward hull is clear: the centreline has risen about c sin(15) less the leeward hull's sinkage
        i = a["heel"].index(round(np.radians(15), 5))
        self.assertGreater(rise[i], 0.5 * self.boat.c * np.sin(np.radians(15)))

    def test_game_model(self):
        b = self.boat
        parts = b.game_parts()
        names = [n for n in parts if not n.startswith("sail_")]
        self.assertEqual(names, ["body", "boom", "mainsheet"])
        static, boom, rudder = b.shadow_proxy()
        self.assertGreater(static.tri_count(), 0)
        self.assertLess(static.tri_count() + boom.tri_count(), 1000)
        rig = cat.rig_data(b)
        self.assertEqual(len(rig["rudders"]), 2)
        self.assertIn("headsail", rig["sheet_leads"])

    def test_monohull_unaffected(self):
        c = classfile.load(os.path.join(REPO, "data", "classes", "wm7.boat.json"))
        self.assertIsNone(c["multihull"])
        self.assertIn("keel", c)


if __name__ == "__main__":
    unittest.main()
