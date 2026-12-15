import copy
import unittest
from check_engine6_performance import check, fixed_trace_check, live_target_check
from test_run_engine6_fixed_trace import fixture as trace_fixture
from check_engine6_content_contract import ROOT, validate, compare_scale
import json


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


class ContractTests(unittest.TestCase):
    def fixed(self):
        return {"rows":trace_fixture(),"complete":True,"failed":False,"cap":0,"vsync":0,
                "renderer":"GL test","machine":"same machine","profile_schema":"fixed_trace_canvas_v2"}

    def test_contract(self):
        self.assertEqual(validate()["stages"],7)

    def test_missing_stage_and_role(self):
        c=json.loads((ROOT/"tools/engine6_content_contract.json").read_text())
        a=copy.deepcopy(c)
        a["stages"].pop()
        with self.assertRaises(ValueError):validate(contract=a)
        a=copy.deepcopy(c)
        a["roles"].pop()
        with self.assertRaises(ValueError):validate(contract=a)

    def test_fixed_exact(self):
        a=self.fixed()
        self.assertEqual(fixed_trace_check(a,copy.deepcopy(a)),[])

    def test_fixed_regression(self):
        a=self.fixed()
        b=copy.deepcopy(a)
        for r in b["rows"]:r["frame"].update(mean_ms=1.1,p99_ms=2.3)
        self.assertEqual(len(fixed_trace_check(a,b)),16)

    def test_fixed_mismatch_not_regression(self):
        a=self.fixed()
        b=copy.deepcopy(a)
        for r in b["rows"][:2]:
            r["trace"][1][0]=9
            r["frame"]["mean_ms"]=2.0
        issues=fixed_trace_check(a,b)
        self.assertEqual(len(issues),1)
        self.assertIn("workload mismatch",issues[0])

    def test_fixed_machine(self):
        a=self.fixed()
        b=copy.deepcopy(a)
        b["machine"]="other"
        b["rows"][0]["frame"]["mean_ms"]=2.0
        self.assertEqual(fixed_trace_check(a,b),["metadata mismatch or missing: machine"])

    def test_live_checkpoint(self):
        a=json.loads((ROOT/"report/engine6_evidence/engine6_live_checkpoint_083d0de.json").read_text())
        self.assertEqual(live_target_check(a,500),[])
        self.assertEqual(len(live_target_check(a,650)),5)
        a["live"].pop()
        with self.assertRaises(ValueError):live_target_check(a,500)


    def test_missing_skill(self):
        c=json.loads((ROOT/"tools/engine6_content_contract.json").read_text())
        c["hud_skills"].pop()
        with self.assertRaises(ValueError):validate(contract=c)

    def test_scale_reference(self):
        a=json.loads((ROOT/"report/engine6_evidence/engine6_scale_work_reference_v1.json").read_text())
        self.assertEqual(compare_scale(a,copy.deepcopy(a)),[])
        b=copy.deepcopy(a)
        b["rows"][0]["render_commands"]+=1
        self.assertTrue(any("work regression" in x for x in compare_scale(a,b)))
        b["rows"][0]["checksum"]="changed"
        self.assertTrue(any("workload mismatch" in x for x in compare_scale(a,b)))
        b["rows"].pop()
        with self.assertRaises(ValueError):compare_scale(a,b)


    def test_wrong_runtime_capability(self):
        c=json.loads((ROOT/"tools/engine6_content_contract.json").read_text())
        c["stages"][0]["native_mode"]="STANDARD"
        with self.assertRaises(ValueError):validate(contract=c)


if __name__ == "__main__":
    unittest.main()
