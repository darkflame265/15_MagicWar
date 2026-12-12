import copy
import unittest
from audit_engine6_saved_performance import audit, fixed_groups, active_repeat, bottlenecks, read, spread

class SavedEvidenceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.fixed=read("engine6_fixed_trace_and_atlas.json")["final_released_atlas"]["runs"]
        cls.packet=read("engine6_village_actor_packet_review.json")
    def test_actual_groups(self):
        r={r["label"]:r for r in fixed_groups(self.fixed)}
        self.assertEqual(sum(x["all_visits_match"] for x in r.values()),7)
        self.assertEqual(len(r["village"]["trace_groups"]),3)
        self.assertEqual(len(r["forest"]["trace_groups"][0]["visits"]),4)
        self.assertGreater(r["entrance"]["trace_groups"][0]["fps_spread"]["range_pct_of_min"],50)
    def test_hash_alone_not_enough(self):
        x=copy.deepcopy(self.fixed)
        x[0]["rows"][0]["trace"][0][0]="different"
        self.assertFalse(next(r for r in fixed_groups(x) if r["label"]==x[0]["rows"][0]["label"])["all_visits_match"])
    def test_missing_visit(self):
        x=copy.deepcopy(self.fixed)
        x[0]["rows"].pop()
        with self.assertRaises(ValueError):fixed_groups(x)
    def test_different_renderer(self):
        x=copy.deepcopy(self.fixed)
        x[1]["renderer"]="different"
        with self.assertRaises(ValueError):fixed_groups(x)
    def test_focused_match_not_proof(self):
        rows=active_repeat(self.packet["final_active"],self.packet["focused_repeat"])
        self.assertTrue(all(r["classification"]=="same_metadata_only" for r in rows))
        self.assertGreater(rows[0]["delta_fps"],100)
    def test_incomplete_focused_repeat(self):
        x=copy.deepcopy(self.packet["focused_repeat"])
        x["rows"].pop()
        with self.assertRaises(ValueError):active_repeat(self.packet["final_active"],x)
    def test_workload_diff(self):
        x=copy.deepcopy(self.packet["focused_repeat"])
        x["rows"][0]["peak_bullets"]+=1
        self.assertIn("peak_bullets",active_repeat(self.packet["final_active"],x)[0]["workload_metadata_differences"])
    def test_missing_scope(self):
        x=copy.deepcopy(self.packet["final_active"])
        del x["rows"][0]["metrics"]["render_server_cpu"]
        self.assertNotIn("render_server_cpu",bottlenecks(x)[0]["scope_ms_per_display_frame"])
    def test_invalid_sample(self):
        with self.assertRaises(ValueError):spread([0,1])
    def test_audit_no_live_claim(self):
        x=audit()
        self.assertFalse(x["current_runtime_measured"])
        self.assertTrue(x["analysis_only"])
        self.assertEqual(len(x["latest_active_bottlenecks"]),8)
        self.assertTrue(all(r["scope_rank"][0]=="render_server_cpu" for r in x["latest_active_bottlenecks"]))

if __name__=="__main__":unittest.main()
