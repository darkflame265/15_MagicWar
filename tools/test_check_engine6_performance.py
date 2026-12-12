import copy
import unittest
from check_engine6_performance import check


def fixture():
    row = {"window":"(2560, 1440)", "requested_s":8, "start_units":77,
           "min_units":77, "end_units":77, "physics_ticks":600, "peak_bullets":800,
           "phase_ticks":{"1":600}, "start_checksum":"123", "native":{"legacy_ai_ticks":0}}
    return ({"renderer":"GL Compatibility", "cap":0, "vsync":0, "rendered_failed":False},
            {"boss1":(row,{"mean_ms":1.25,"p99_ms":3.0})})


class PerformanceGate(unittest.TestCase):
    def test_unchanged(self):
        a = fixture()
        self.assertEqual(check(a, copy.deepcopy(a), True), [])

    def test_regression(self):
        a = fixture()
        b = copy.deepcopy(a)
        b[1]["boss1"][1].update(mean_ms=1.4, p99_ms=3.5)
        issues = check(a,b,True)
        self.assertEqual(len(issues),3)

    def test_workload(self):
        a = fixture()
        b = copy.deepcopy(a)
        b[1]["boss1"][0]["peak_bullets"] = 1000
        self.assertTrue(any("workload mismatch" in x for x in check(a,b)))

    def test_missing_new_scenario(self):
        a = fixture()
        b = copy.deepcopy(a)
        b[1]["new_map"] = b[1]["boss1"]
        self.assertTrue(any("missing comparable scenario" in x for x in check(a,b)))

    def test_native_and_cap(self):
        a = fixture()
        b = copy.deepcopy(a)
        b[0]["cap"] = 120
        b[1]["boss1"][0]["native"]["legacy_ai_ticks"] = 1
        self.assertEqual(len(check(a,b)),3)

    def test_mismatch_is_not_timed_regression(self):
        a=fixture()
        b=copy.deepcopy(a)
        b[1]["boss1"][0]["peak_bullets"]=1000
        b[1]["boss1"][1].update(mean_ms=1.9,p99_ms=5.0)
        issues=check(a,b,True)
        self.assertTrue(any("workload mismatch" in x for x in issues))
        self.assertTrue(any("below 800" in x for x in issues))
        self.assertFalse(any("ms regression" in x for x in issues))

    def test_optional_workload_fields(self):
        a=fixture()
        b=copy.deepcopy(a)
        a[1]["boss1"][0]["shots"]=3
        b[1]["boss1"][0]["shots"]=5
        self.assertTrue(any("workload mismatch" in x for x in check(a,b)))

    def test_renderer_mismatch_not_timed_regression(self):
        a=fixture()
        b=copy.deepcopy(a)
        b[0]["renderer"]="other"
        b[1]["boss1"][1].update(mean_ms=2,p99_ms=5)
        issues=check(a,b,True)
        self.assertTrue(any("metadata mismatch" in x for x in issues))
        self.assertFalse(any("ms regression" in x for x in issues))


if __name__ == "__main__":
    unittest.main()
