import copy
import unittest
from run_engine6_fixed_trace import SCENARIOS, compare, cross_run_matches


def fixture():
    rows=[]
    for label in sorted(SCENARIOS):
        for visit in range(2):
            rows.append({"label":label,"pass":visit,"start_state":[0]*15,
                         "trace":[[0]*15,[1]*15],"trace_sha256":"sample",
                         "physics_ticks":2,"warmup_ticks":1,"frames_per_tick":2,
                         "window":"(2560, 1440)","shots":0,
                         "frame":{"mean_ms":1.0,"p99_ms":2.0,"samples":2},
                         "native":{"legacy_ai_ticks":0},"start_unix":100,"end_unix":101,
                         "memory":{"texture_bytes":100}})
    return rows


class FixedTraceTests(unittest.TestCase):
    def test_same_and_different_trace(self):
        rows=fixture()
        self.assertTrue(all(p["matched"] for p in compare(rows)))
        rows[1]["trace"][1][6]=9
        pair=compare(rows)[0]
        self.assertFalse(pair["matched"])
        self.assertEqual(pair["first_different_tick"],1)
        self.assertEqual(pair["first_different_fields"],["bullet_count"])

    def test_incomplete_trace(self):
        rows=fixture()
        rows[0]["trace"].pop()
        with self.assertRaises(ValueError):compare(rows)

    def test_missing_scenario(self):
        with self.assertRaises(ValueError):compare(fixture()[2:])

    def test_duplicate_pass(self):
        rows=fixture()
        rows[1]["pass"]=0
        with self.assertRaises(ValueError):compare(rows)

    def test_frame_count_and_native(self):
        rows=fixture()
        rows[0]["frame"]["samples"]=1
        with self.assertRaises(ValueError):compare(rows)
        rows=fixture()
        rows[0]["native"]["legacy_ai_ticks"]=1
        with self.assertRaises(ValueError):compare(rows)

    def test_cross_run(self):
        a=fixture()
        b=copy.deepcopy(a)
        for r in b[:2]:r["trace"][1][0]=2
        self.assertTrue(all(r["matched"] for r in compare(b)))
        self.assertFalse(cross_run_matches([{"rows":a},{"rows":b}])[0]["matched"])


if __name__=="__main__":
    unittest.main()
