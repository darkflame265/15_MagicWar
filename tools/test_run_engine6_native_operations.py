import copy
import json
import unittest
from run_engine6_native_operations import BASELINE, compare, validate


class NativeOperationGate(unittest.TestCase):
    def setUp(self):
        self.base=json.loads(BASELINE.read_text(encoding="utf-8"))

    def test_reverse_order(self):
        b=copy.deepcopy(self.base)
        b["native_rows"].reverse()
        b["rows"].reverse()
        self.assertFalse(compare(self.base,b))

    def test_counter_changed(self):
        b=copy.deepcopy(self.base)
        b["native_rows"][-1]["collision"]["wall_candidates"]-=1
        self.assertTrue(compare(self.base,b))

    def test_digest_changed(self):
        b=copy.deepcopy(self.base)
        b["native_rows"][-1]["render_sha256"]="0"*64
        self.assertTrue(compare(self.base,b))

    def test_missing_counter(self):
        b=copy.deepcopy(self.base)
        del b["native_rows"][-1]["collision"]["wall_candidates"]
        with self.assertRaises(ValueError):validate(b)

    def test_invalid_collision_coverage(self):
        b=copy.deepcopy(self.base)
        b["native_rows"][-1]["collision"]["ticks"]=239
        with self.assertRaises(ValueError):validate(b)

    def test_native_reference_parity(self):
        b=copy.deepcopy(self.base)
        b["native_rows"][-1]["render_counts"]["render.polygons"]-=1
        with self.assertRaises(ValueError):validate(b)

    def test_contact_invariant(self):
        b=copy.deepcopy(self.base)
        b["native_rows"][-1]["collision"]["contacts_queued"]+=1
        with self.assertRaises(ValueError):validate(b)

    def test_duplicate_missing(self):
        for duplicate in (False,True):
            b=copy.deepcopy(self.base)
            if duplicate:b["native_rows"].append(b["native_rows"][0])
            else:b["native_rows"].pop()
            with self.assertRaises(ValueError):validate(b)

    def test_disabled_scope(self):
        b=copy.deepcopy(self.base)
        b["native_rows"][0]["collision"]["bullet_visits"]=1
        with self.assertRaises(ValueError):validate(b)


if __name__=="__main__":
    unittest.main()
