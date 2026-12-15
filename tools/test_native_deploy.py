"""Native deployment transaction tests: all processes and DLLs are fakes."""
import contextlib
import io
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
import deploy_native as deploy


def packet_log(build="abc", mode="exercised", checks=300, failures=0):
    return (f"ENGINE7_LOADED_BUILD {build}\n"
            f"ENGINE7_NATIVE_V2 {mode}\n"
            f"ENGINE7_PACKET checks={checks} failures={failures} native_ticks=6 "
            "builds=7 repeated=56 bytes=128 gpu_verified=false\n")


class NativeDeployTests(unittest.TestCase):
    def test_strict_packet_evidence(self):
        deploy.validate_engine7_probe(packet_log(), "abc")
        deploy.validate_engine7_probe(packet_log(checks=403)+"ENGINE7_NATIVE_DRAW exercised\n", "abc", True)
        for output in (packet_log(checks=403), packet_log(checks=402)+"ENGINE7_NATIVE_DRAW exercised\n", packet_log(checks=403)+"ENGINE7_NATIVE_DRAW missing\n"):
            with self.assertRaises(RuntimeError):
                deploy.validate_engine7_probe(output, "abc", True)
        for output in (packet_log(build="wrong"), packet_log(mode="legacy_dll"),
                       packet_log(checks=246), packet_log(failures=1),
                       packet_log()+packet_log(), packet_log()+"SCRIPT ERROR: failure\n",
                       packet_log()+"FAIL bad field\n", ""):
            with self.subTest(output=output), self.assertRaises(RuntimeError):
                deploy.validate_engine7_probe(output, "abc")

    def test_active_play_guard_before_any_io(self):
        with patch.object(deploy, "play_mode", return_value=True), \
             patch.object(deploy, "source_id") as source, \
             patch.object(deploy, "run") as run, \
             patch.object(deploy, "probe") as probe, \
             patch.object(sys, "argv", ["deploy_native.py"]), \
             contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(deploy.main(), 1)
            source.assert_not_called()
            run.assert_not_called()
            probe.assert_not_called()
            with self.assertRaises(RuntimeError):
                deploy.require_deploy_allowed()

    def test_candidate_and_installed_transaction(self):
        for failure in ("candidate", "installed", "source_changed", "concurrent", None):
            with self.subTest(failure=failure), tempfile.TemporaryDirectory() as tmp:
                root=Path(tmp)
                native=root/"native"
                native.mkdir()
                cache=native/".objects"
                logs=root/"logs"
                live=native/"bullet_simulation.dll"
                live.write_bytes(b"original")
                (native/"engine7_state_stream.hpp").write_text("// candidate")
                candidate=cache/"deploy_candidate"/live.name
                sdk=root/"sdk"
                sdk.mkdir()
                (sdk/"SConstruct").touch()
                calls=[]
                playing=[False]
                fingerprint=["fixture-v1"]
                def build(*args, **kwargs):
                    calls.append("build")
                    candidate.write_bytes(b"new candidate")
                def probe(dll, build_id, log, engine7_log=None):
                    phase="candidate" if dll==candidate else "installed"
                    calls.append(phase)
                    self.assertIsNotNone(engine7_log)
                    self.assertEqual(live.read_bytes(), b"original" if phase=="candidate" else b"new candidate")
                    if phase==failure:
                        raise RuntimeError("fake failed native probe")
                    if phase=="candidate" and failure=="source_changed":
                        fingerprint[0]="fixture-v2"
                    if phase=="candidate" and failure=="concurrent":
                        playing[0]=True
                with patch.multiple(deploy, ROOT=root, NATIVE=native, CACHE=cache, LIVE=live,
                                    CANDIDATE=candidate, LOGS=logs), \
                     patch.object(deploy,"play_mode",side_effect=lambda:playing[0]), \
                     patch.object(deploy,"engine7_inputs_id",side_effect=lambda:fingerprint[0]), \
                     patch.object(deploy,"run",side_effect=build), \
                     patch.object(deploy,"probe",side_effect=probe), \
                     patch.dict(os.environ,{"MAGICWAR_GODOT_CPP":str(sdk)}), \
                     patch.object(sys,"argv",["deploy_native.py"]), \
                     contextlib.redirect_stdout(io.StringIO()):
                    self.assertEqual(deploy.main(), 0 if failure is None else 1)
                self.assertEqual(live.read_bytes(), b"new candidate" if failure is None else b"original")
                self.assertEqual(calls, ["build","candidate","installed"] if failure in (None,"installed") else ["build","candidate"])
                self.assertFalse((cache/"deploy.lock").exists())
                self.assertEqual((cache/"deployed_build_id.txt").exists(), failure is None)


if __name__=="__main__":
    unittest.main()
