import copy
import json
import unittest
from run_engine6_render_commands import BASELINE, compare, validate


class CommandGate(unittest.TestCase):
    def setUp(self):
        self.base=json.loads(BASELINE.read_text(encoding="utf-8"))

    def test_repeat(self):
        self.assertEqual(compare(self.base,copy.deepcopy(self.base)),[])

    def test_changed_count(self):
        b=copy.deepcopy(self.base)
        b["rows"][0]["counts"]["render.transforms"]+=1
        self.assertTrue(compare(self.base,b))

    def test_changed_geometry(self):
        b=copy.deepcopy(self.base)
        b["rows"][0]["primitive_sha256"]="0"*64
        self.assertTrue(compare(self.base,b))

    def test_unmatched_input(self):
        b=copy.deepcopy(self.base)
        b["rows"][0]["input_sha256"]="0"*64
        with self.assertRaises(ValueError):validate(b)

    def test_wrong_primitive_count(self):
        b=copy.deepcopy(self.base)
        b["rows"][0]["counts"]["render.polygons"]-=1
        with self.assertRaises(ValueError):validate(b)

    def test_bad_counter(self):
        for value in (-1,True,1.5):
            b=copy.deepcopy(self.base)
            b["rows"][0]["counts"]["render.transforms"]=value
            with self.assertRaises(ValueError):validate(b)

    def test_incomplete_duplicate(self):
        for duplicate in (False,True):
            b=copy.deepcopy(self.base)
            if duplicate:b["rows"].append(b["rows"][0])
            else:b["rows"].pop()
            with self.assertRaises(ValueError):validate(b)

    def test_bad_world_error(self):
        b=copy.deepcopy(self.base)
        b["max_world_error"]=0.01
        with self.assertRaises(ValueError):validate(b)

    def test_packet_completion(self):
        b=copy.deepcopy(self.base)
        b["rows"][-1]["counts"]["packet.prepares"]=59
        with self.assertRaises(ValueError):validate(b)


if __name__=="__main__":
    unittest.main()
