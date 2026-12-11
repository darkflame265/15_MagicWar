import copy
import json
import unittest
from run_engine6_native_operations import BASELINE, LEGACY_BASELINE, WALL_BASELINE, TOUCHED_BASELINE, SPARSE_BASELINE, FILTER_METRICS, GRID_METRICS, SPARSE_METRICS, compare, compare_filter, compare_grid, compare_sparse, validate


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

    def test_filter_migration(self):
        old=json.loads(LEGACY_BASELINE.read_text(encoding="utf-8"))
        for row in old["native_rows"]:row["collision"].update({k:0 for k in FILTER_METRICS|GRID_METRICS|SPARSE_METRICS})
        wall=json.loads(WALL_BASELINE.read_text(encoding="utf-8"))
        for row in wall["native_rows"]:row["collision"].update({k:0 for k in GRID_METRICS|SPARSE_METRICS})
        self.assertFalse(compare_filter(old,wall)[0])
        b=copy.deepcopy(wall)
        b["native_rows"][-1]["collision"]["grid_clears"]-=1
        self.assertTrue(compare_filter(old,b)[0])
        b=copy.deepcopy(wall)
        b["native_rows"][-1]["collision"]["wall_filter_checks"]=10000000
        self.assertTrue(compare_filter(old,b)[0])

    def test_grid_migration(self):
        old=json.loads(WALL_BASELINE.read_text(encoding="utf-8"))
        for row in old["native_rows"]:row["collision"].update({k:0 for k in GRID_METRICS|SPARSE_METRICS})
        touched=json.loads(TOUCHED_BASELINE.read_text(encoding="utf-8"))
        for row in touched["native_rows"]:row["collision"].update({k:0 for k in SPARSE_METRICS})
        self.assertFalse(compare_grid(old,touched)[0])
        b=copy.deepcopy(touched)
        b["native_rows"][-1]["collision"]["wall_candidates"]-=1
        self.assertTrue(compare_grid(old,b)[0])
        b=copy.deepcopy(touched)
        b["native_rows"][-1]["collision"]["grid_clears"]=1152000
        self.assertTrue(compare_grid(old,b)[0])

    def test_grid_counter_bounds(self):
        b=copy.deepcopy(self.base)
        b["native_rows"][-1]["collision"]["grid_touch_records"]=20000
        with self.assertRaises(ValueError):validate(b)

    def test_sparse_migration(self):
        old=json.loads(TOUCHED_BASELINE.read_text(encoding="utf-8"))
        for row in old["native_rows"]:row["collision"].update({k:0 for k in SPARSE_METRICS})
        sparse=json.loads(SPARSE_BASELINE.read_text(encoding="utf-8"))
        self.assertFalse(compare_sparse(old,sparse)[0])
        b=copy.deepcopy(sparse)
        b["native_rows"][-1]["collision"]["body_candidates"]-=1
        self.assertTrue(compare_sparse(old,b)[0])
        b=copy.deepcopy(sparse)
        b["native_rows"][-1]["collision"]["grid_row_queries"]=1032906
        self.assertTrue(compare_sparse(old,b)[0])

    def test_sparse_bounds(self):
        b=copy.deepcopy(self.base)
        b["native_rows"][-1]["collision"]["grid_mask_writes"]=20000
        with self.assertRaises(ValueError):validate(b)


if __name__=="__main__":
    unittest.main()
