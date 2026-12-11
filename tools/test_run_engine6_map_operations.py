import copy
import json
import unittest
from run_engine6_map_operations import BASELINE, compare, validate


class MapOperationGate(unittest.TestCase):
    def setUp(self):
        self.base=json.loads(BASELINE.read_text(encoding="utf-8"))

    def test_equal_reverse_order(self):
        b=copy.deepcopy(self.base)
        b["rows"].reverse()
        self.assertEqual(compare(self.base,b,exact=True),([],[]))

    def test_increase(self):
        b=copy.deepcopy(self.base)
        b["rows"][0]["counts"]["native.director_cells"]+=1
        self.assertTrue(compare(self.base,b)[0])

    def test_reduction(self):
        b=copy.deepcopy(self.base)
        b["rows"][0]["counts"]["native.director_cells"]-=1
        self.assertFalse(compare(self.base,b)[0])
        self.assertTrue(compare(self.base,b,exact=True)[0])

    def test_coverage_invariant(self):
        b=copy.deepcopy(self.base)
        b["rows"][-1]["counts"]["map.bullet_samples"]-=1
        self.assertTrue(compare(self.base,b)[0])
        b=copy.deepcopy(self.base)
        b["rows"][-1]["counts"]["native.duel_shots"]-=1
        self.assertTrue(compare(self.base,b)[0])

    def test_sampled_output_changes(self):
        for field in ("input_sha256","trace_sha256","visual_sha256"):
            b=copy.deepcopy(self.base)
            b["rows"][0][field]="0"*64
            self.assertTrue(compare(self.base,b)[0])

    def test_missing_duplicate(self):
        for duplicate in (False,True):
            b=copy.deepcopy(self.base)
            if duplicate:b["rows"].append(b["rows"][0])
            else:b["rows"].pop()
            with self.assertRaises(ValueError):validate(b)

    def test_incomplete_ticks(self):
        b=copy.deepcopy(self.base)
        b["rows"][0]["counts"]["native.completed"]=239
        with self.assertRaises(ValueError):validate(b)

    def test_counter_validation(self):
        for value in (True,-1,1.5):
            b=copy.deepcopy(self.base)
            b["rows"][0]["counts"]["native.director_cells"]=value
            with self.assertRaises(ValueError):validate(b)
        b=copy.deepcopy(self.base)
        del b["rows"][0]["counts"]["native.director_cells"]
        with self.assertRaises(ValueError):validate(b)

    def test_boss_coverage(self):
        b=copy.deepcopy(self.base)
        b["rows"][-1]["counts"]["map.bullet_samples"]=0
        with self.assertRaises(ValueError):validate(b)

    def test_fixture_policy(self):
        b=copy.deepcopy(self.base)
        b["rows"][2]["civilian_budget_fixture"]=False
        with self.assertRaises(ValueError):validate(b)


if __name__=="__main__":
    unittest.main()
