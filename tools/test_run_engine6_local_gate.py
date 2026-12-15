import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from run_engine6_local_gate import validate_marker,read_aux,compare_aux,read_current_contract,compare_recovery,RECOVERY_KEYS
from run_engine6_map_operations import SCENARIOS
import json
import copy

class LocalGateTests(unittest.TestCase):
    def test_markers(self):
        with TemporaryDirectory() as tmp:
            log=Path(tmp)/"x.log"
            log.write_text("UNIT_FX checks=200 failures=0 rendered=false\n")
            self.assertEqual(validate_marker(log,"UNIT_FX",100,True),200)
            log.write_text("SPARSE_GRID checks=488 failures=0 before={}\n")
            self.assertEqual(validate_marker(log,"SPARSE_GRID",488),488)
    def test_rejections(self):
        with TemporaryDirectory() as tmp:
            log=Path(tmp)/"x.log"
            good="UNIT_FX checks=200 failures=0 rendered=false"
            for line in ("",good.replace("200","99"),good.replace("false","true"),good.replace("failures=0","failures=1"),good+"\n"+good,good+"\nSCRIPT ERROR: bad",good+"\nTIMEOUT: incomplete"):
                log.write_text(line)
                with self.subTest(line=line),self.assertRaises(ValueError):
                    validate_marker(log,"UNIT_FX",100,True)

class AuxiliaryTests(unittest.TestCase):
    def test_coverage_and_regression(self):
        with TemporaryDirectory() as tmp:
            log=Path(tmp)/"aux.log"
            rows={k:{"wall":{"build_entries":4,"queries":3,"rejected":1,"skipped_walls":9},"sprite":10} for k in SCENARIOS}
            lines=[f"WALL_ROW_WORK {k} {json.dumps(v['wall'])}\nSPRITE_LOOKUP_WORK {k} {v['sprite']}" for k,v in rows.items()]
            log.write_text("\n".join(lines))
            self.assertEqual(read_aux(log),rows)
            work={"work_rows":[{"label":k,"work":{"projectile.wall_candidates":1}} for k in rows]}
            ref={"accepted":rows,"wall_candidates_accepted":{k:1 for k in rows}}
            self.assertEqual(len(compare_aux(rows,rows,ref,work)),8)
            changed=copy.deepcopy(rows);changed["boss1"]["sprite"]+=1
            with self.assertRaises(ValueError):compare_aux(changed,changed,ref,work)
            with self.assertRaises(ValueError):compare_aux(rows,changed,ref,work)
            log.write_text("\n".join(lines[:-1]))
            with self.assertRaises(ValueError):read_aux(log)

class CurrentContractTests(unittest.TestCase):
    def test_pinned_reference(self):
        contract=read_current_contract()
        self.assertEqual(set(contract["recovery"]),set(SCENARIOS))
        self.assertEqual(set(contract["shield_terms"]),set(SCENARIOS))
    def test_recovery_regression(self):
        rows={k:{metric:0 for metric in RECOVERY_KEYS} for k in SCENARIOS}
        self.assertEqual(compare_recovery(rows,rows,rows),rows)
        changed=copy.deepcopy(rows);changed["hall"]["geometry_checks"]=1
        with self.assertRaises(ValueError):compare_recovery(rows,changed,changed)
        with self.assertRaises(ValueError):compare_recovery(rows,rows,changed)
    def test_output_coverage(self):
        rows={k:{metric:1 for metric in RECOVERY_KEYS} for k in SCENARIOS}
        changed=copy.deepcopy(rows);changed["hall"]["targets"]=0
        with self.assertRaises(ValueError):compare_recovery(rows,changed,changed)

if __name__=="__main__":unittest.main()
