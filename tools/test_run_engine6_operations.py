import copy
import json
import unittest
from run_engine6_operations import BASELINE, compare, validate


class OperationGate(unittest.TestCase):
    def setUp(self):
        self.base=json.loads(BASELINE.read_text(encoding="utf-8"))

    def test_equal(self):
        self.assertEqual(compare(self.base,copy.deepcopy(self.base),exact=True),([],[]))

    def test_lower_counter(self):
        candidate=copy.deepcopy(self.base)
        candidate["rows"][1]["counts"]["forest.point_evaluations"]-=1
        self.assertFalse(compare(self.base,candidate)[0])
        self.assertTrue(compare(self.base,candidate,exact=True)[0])

    def test_increase(self):
        candidate=copy.deepcopy(self.base)
        candidate["rows"][1]["counts"]["forest.point_evaluations"]+=1
        self.assertTrue(compare(self.base,candidate)[0])

    def test_invariant(self):
        candidate=copy.deepcopy(self.base)
        candidate["rows"][1]["counts"]["forest.traveler_dispatches"]-=1
        self.assertTrue(compare(self.base,candidate)[0])

    def test_output_mismatch(self):
        candidate=copy.deepcopy(self.base)
        candidate["rows"][4]["output_sha256"]="0"*64
        self.assertTrue(compare(self.base,candidate)[0])

    def test_invalid_counter(self):
        for value in [-1,True,1.5]:
            candidate=copy.deepcopy(self.base)
            candidate["rows"][1]["counts"]["forest.point_evaluations"]=value
            with self.assertRaises(ValueError):validate(candidate)
        candidate=copy.deepcopy(self.base)
        del candidate["rows"][1]["counts"]["forest.point_evaluations"]
        with self.assertRaises(ValueError):validate(candidate)

    def test_missing_duplicate_or_failed(self):
        for action in ("missing","duplicate","failed"):
            candidate=copy.deepcopy(self.base)
            if action=="missing":candidate["rows"].pop()
            elif action=="duplicate":candidate["rows"].append(candidate["rows"][0])
            else:candidate["failures"]=1
            with self.assertRaises(ValueError):validate(candidate)

    def test_variant_mismatch(self):
        candidate=copy.deepcopy(self.base)
        candidate["rows"][1]["input_sha256"]="0"*64
        with self.assertRaises(ValueError):validate(candidate)

    def test_incomplete_native(self):
        candidate=copy.deepcopy(self.base)
        candidate["rows"][4]["counts"]["native.completed"]=59
        with self.assertRaises(ValueError):validate(candidate)


if __name__=="__main__":
    unittest.main()
