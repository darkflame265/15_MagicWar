import copy
import json
from pathlib import Path
import unittest

from run_engine6_work_cost import validate,compare

REFERENCE=Path(__file__).resolve().parents[1]/"report/engine6_evidence/engine6_work_cost_reference_v1.json"

class WorkCostGateTest(unittest.TestCase):
    def setUp(self):
        self.a=json.loads(REFERENCE.read_text(encoding="utf-8"))
        self.b=copy.deepcopy(self.a)
    def test_exact(self):
        self.assertEqual(compare(self.a,self.b,True),([],[]))
    def test_times_not_count_gate(self):
        for r in self.b["work_rows"]:
            for t in r["timings"].values():
                t["cpu_ns"]*=2;t["cycles"]*=3
                if "wall_us" in t:t["wall_us"]*=5
        self.assertEqual(compare(self.a,self.b,True),([],[]))
    def test_work_regression(self):
        self.b["work_rows"][-1]["work"]["projectile.grid_row_queries"]+=1
        issues,changes=compare(self.a,self.b,False)
        self.assertEqual(len(issues),1);self.assertEqual(len(changes),1)
    def test_work_reduction(self):
        self.b["work_rows"][-1]["work"]["projectile.grid_row_queries"]-=1
        self.assertEqual(len(compare(self.a,self.b,False)[0]),0)
        self.assertEqual(len(compare(self.a,self.b,True)[0]),1)
    def test_trace_mismatch(self):
        self.b["rows"][0]["trace_sha256"]="0"*64
        self.assertTrue(compare(self.a,self.b,False)[0])
    def test_missing_scope(self):
        del self.b["work_rows"][0]["timings"]["native_compute"]
        with self.assertRaises(ValueError):validate(self.b)
    def test_counter_accounting(self):
        self.b["work_rows"][0]["work"]["native.render_draw_commands"]+=1
        with self.assertRaises(ValueError):validate(self.b)
    def test_incomplete_timing(self):
        self.b["work_rows"][0]["timings"]["native_compute"]["cycle_samples"]-=1
        with self.assertRaises(ValueError):validate(self.b)
    def test_missing_map(self):
        self.b["work_rows"].pop()
        with self.assertRaises(ValueError):validate(self.b)
    def test_route_policy(self):
        self.b["route_policy"]="production_wall_time"
        with self.assertRaises(ValueError):compare(self.a,self.b,False)

if __name__=="__main__":unittest.main()
