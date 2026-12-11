import copy
import json
import unittest
from run_engine6_route_details import BASELINE, PREVIOUS_BASELINE, compare, compare_prepared, compare_previous, validate


class RouteDetailGate(unittest.TestCase):
    def setUp(self):self.base=json.loads(BASELINE.read_text(encoding="utf-8"))
    def test_order(self):
        b=copy.deepcopy(self.base)
        b["route_detail_rows"].reverse()
        self.assertFalse(compare(self.base,b))
    def test_changed_count(self):
        b=copy.deepcopy(self.base)
        b["route_detail_rows"][2]["counts"]["detail.footprint_bounds_tests"]+=1
        self.assertTrue(compare(self.base,b))
    def test_missing(self):
        b=copy.deepcopy(self.base)
        b["route_detail_rows"].pop()
        with self.assertRaises(ValueError):validate(b)
    def test_bad_graph(self):
        b=copy.deepcopy(self.base)
        b["route_detail_rows"][2]["counts"]["detail.graph_hits"]+=1
        with self.assertRaises(ValueError):validate(b)
    def test_narrowphase_bound(self):
        b=copy.deepcopy(self.base)
        b["route_detail_rows"][2]["counts"]["detail.footprint_bounds_tests"]=0
        with self.assertRaises(ValueError):validate(b)
    def test_state_mismatch(self):
        b=copy.deepcopy(self.base)
        b["rows"][0]["trace_sha256"]="0"*64
        self.assertTrue(compare(self.base,b))
    def test_invalid_counter(self):
        b=copy.deepcopy(self.base)
        b["route_detail_rows"][2]["counts"]["detail.grid_cells"]=-1
        with self.assertRaises(ValueError):validate(b)

    def test_previous_baseline(self):
        old=json.loads(PREVIOUS_BASELINE.read_text(encoding="utf-8"))
        self.assertFalse(compare_previous(old,self.base))
    def test_prepared_migration(self):
        old=copy.deepcopy(self.base)
        for row in old["route_detail_rows"]:
            c=row["counts"]
            c["detail.edge_length_calculations"]=c["detail.prepared_edge_uses"]
            c["detail.prepared_edge_uses"]=0
        self.assertFalse(compare_prepared(old,self.base)[0])
        b=copy.deepcopy(self.base)
        b["route_detail_rows"][2]["counts"]["detail.grid_cells"]+=1
        self.assertTrue(compare_prepared(old,b)[0])
    def test_edge_accounting(self):
        b=copy.deepcopy(self.base)
        b["route_detail_rows"][2]["counts"]["detail.prepared_edge_uses"]-=1
        with self.assertRaises(ValueError):validate(b)
    def test_repeat_accounting(self):
        b=copy.deepcopy(self.base)
        b["route_detail_rows"][2]["counts"]["detail.exact_sweep_repeats"]+=1
        with self.assertRaises(ValueError):validate(b)

if __name__=="__main__":unittest.main()
