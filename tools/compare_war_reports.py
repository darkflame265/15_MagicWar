"""Compare repeated MagicWar reports without mixing incompatible test conditions."""
from collections import defaultdict
from pathlib import Path
from statistics import median
import argparse
import json

def load_reports(root):
    for path in sorted(root.glob("battle_*.json")):
        try:
            report = json.loads(path.read_text(encoding="utf-8-sig"))
            meta = report.get("metadata", {})
            if meta.get("campaign_stage"):
                continue  # tools/compare_campaign_reports.py handles real stage fixtures.
            if meta.get("independent_core") and (
                not meta.get("core_fixture_valid")
                or not meta.get("independent_core_counts", {}).get("completed", 0)
                or report.get("peak_units", 0) <= 0
            ):
                print(f"SKIP {path.name}: independent core ran no valid battle")
                continue
            if meta.get("suite") and report.get("metrics", {}).get("frame_interval"):
                yield report
        except (OSError, ValueError) as exc:
            print(f"SKIP {path.name}: {exc}")

def condition(report):
    meta = report["metadata"]
    return (meta["suite"], report["initial_units"], report.get("physics_hz"),
            meta.get("seed"), meta.get("window"), meta.get("renderer"),
            meta.get("fps_cap"), meta.get("vsync"), meta.get("replenish"),
            meta.get("debug_build"), meta.get("editor_feature"),
            meta.get("profile_revision"), meta.get("native_dll_sha256"))

def summarize(report):
    metrics = report["metrics"]
    frame = metrics["frame_interval"]
    tick_count = metrics.get("battle_ai_total", {}).get("samples", 0)
    rows = report.get("frame_rows", [])
    meta = report.get("metadata", {})
    ward = meta.get("ward_native_counts", {})
    retained = meta.get("retained_counts", {})
    world = meta.get("native_world_counts", {})
    skeleton = meta.get("skeleton_runtime_counts", {})
    core = meta.get("independent_core_counts", {})
    canvas = meta.get("persistent_canvas_counts", {})
    render_total = sum(metrics.get(k, {}).get("total_ms", 0) for k in
                       ["world_draw_cpu", "engine2_render_prepare", "engine2_render_background",
                        "engine2_render_floor", "engine2_render_base", "engine2_render_fallback",
                        "engine2_render_overlay"])
    frame_count = frame["samples"]
    return {
        "fps": frame["avg_fps"], "p95": frame["p95_ms"], "p99": frame["p99_ms"],
        "over60": 100 * frame.get("over_16_67_ms", sum(r["frame_ms"] > 1000/60 for r in rows)) / max(1, frame["samples"]),
        "ai": metrics.get("battle_ai_total", {}).get("mean_ms", 0),
        "world": render_total / max(1, frame_count) if meta.get("persistent_canvas") else metrics.get("world_draw_cpu", {}).get("mean_ms", 0),
        "over120": 100 * frame.get("over_8_33_ms", 0) / max(1, frame_count),
        "physics": metrics.get("physics_total", {}).get("mean_ms", 0),
        "physics99": metrics.get("physics_total", {}).get("p99_ms", 0),
        "diagnostic": int(bool(meta.get("diagnostic")) or bool(meta.get("independent_core"))),
        "core": int(bool(meta.get("independent_core"))),
        "core_valid": int(bool(meta.get("core_fixture_valid"))),
        "core_requested": core.get("requested_ticks", 0),
        "core_completed": core.get("completed", 0),
        "core_pending": core.get("pending_ticks", 0),
        "core_rejected": core.get("backpressure", 0),
        "core_backlog": core.get("max_backlog", 0),
        "core_compute": core.get("compute_us", 0) / max(1, core.get("completed", 0)) / 1000,
        "core_max": core.get("compute_max_us", 0) / 1000,
        "core_publish": core.get("publish_us", 0) / max(1, core.get("completed", 0)) / 1000,
        "core_present": metrics.get("engine5_core_present", {}).get("mean_ms", 0),
        "core_buffer_allocations": core.get("buffer_reallocations", 0),
        "core_events": core.get("events_drained", 0),
        "bridge_profile": int(bool(meta.get("bridge_profile"))),
        "bridge_pack": skeleton.get("bridge_pack_usec", 0) / 1000,
        "bridge_call": skeleton.get("bridge_call_usec", 0) / 1000,
        "bridge_apply": skeleton.get("bridge_apply_usec", 0) / 1000,
        "bridge_scan": skeleton.get("bridge_scan_including_pack_usec", 0) / 1000,
        "bridge_roster": skeleton.get("bridge_roster_usec", 0) / 1000,
        "bridge_plan": skeleton.get("bridge_planning_usec", 0) / 1000,
        "bridge_ticks": skeleton.get("published", 0),
        "frame_only": int(meta.get("instrumentation") == "frame_only"),
        "world_phases": world.get("phases", 0),
        "world_queries": world.get("queries", 0),
        "world_parallel": world.get("parallel_phases", 0),
        "world_compared": world.get("shadow_comparisons", 0),
        "world_mismatch": world.get("shadow_mismatches", 0),
        "world_motion_runs": world.get("motion_runs", 0),
        "world_motion_members": world.get("motion_members", 0),
        "motion_compared": world.get("motion_comparisons", 0),
        "motion_mismatch": world.get("motion_mismatches", 0),
        "canvas_visible": canvas.get("visible", 0),
        "skeleton_runs": skeleton.get("runs", 0),
        "skeleton_units": skeleton.get("units", 0),
        "skeleton_uploads": skeleton.get("brain_uploads", 0),
        "skeleton_reuses": skeleton.get("brain_reuses", 0),
        "skeleton_compared": skeleton.get("comparisons", 0),
        "skeleton_mismatch": skeleton.get("mismatches", 0),
        "skeleton_replans": skeleton.get("replans", 0),
        "skeleton_strikes": skeleton.get("strike_events", 0),
        "skeleton_fallbacks": skeleton.get("fallbacks", 0),
        "skeleton_threads": skeleton.get("worker_runs", 0),
        "skeleton_wait": skeleton.get("worker_wait_usec", 0) / 1000,
        "direct_pose_reads": canvas.get("direct_pose_reads", 0),
        "direct_pose_fallbacks": canvas.get("direct_pose_fallbacks", 0),
        "direct_body_reads": canvas.get("direct_body_reads", 0),
        "invalid_skeleton": int(meta.get("skeleton_runtime_valid") is False),
        "slot_moves": canvas.get("slot_moves", 0),
        "reparents": canvas.get("reparents", 0),
        "render_frames": canvas.get("render_frames", 0),
        "batch_draws": canvas.get("batch_draws", 0),
        "batch_sprites": canvas.get("batch_sprites", 0),
        "pose_checks": canvas.get("pose_checks", 0),
        "pose_mismatches": canvas.get("pose_mismatches", 0),
        "pre_draws": canvas.get("pre_draws", 0),
        "post_draws": canvas.get("post_draws", 0),
        "pre_reuses": canvas.get("pre_reuses", 0),
        "post_reuses": canvas.get("post_reuses", 0),
        "motion_squad_syncs": world.get("motion_squad_syncs", 0),
        "motion_patches": world.get("motion_patches", 0),
        "async_phases": world.get("async_phases", 0),
        "async_wait_ms": world.get("async_wait_usec", 0) / 1000.0,
        "canvas_failed": canvas.get("submit_failures", 0),
        "invalid_canvas": int(meta.get("persistent_canvas_valid") is False),
        "canvas_updates": canvas.get("command_updates", 0),
        "canvas_transforms": canvas.get("transforms", 0),
        "canvas_submits": canvas.get("submits", 0),
        "native_pose_updates": canvas.get("native_pose_updates", 0),
        "native_pose_reuses": canvas.get("native_pose_reuses", 0),
        "floor_redraws": canvas.get("floor_redraws", 0),
        "snapshot_frames": canvas.get("snapshot_frames", 0),
        "indexed_cells": world.get("indexed_cells", 0),
        "ward99": metrics.get("ai_wards", {}).get("p99_ms", 0),
        "draw": sum(r.get("draw_calls", 0) for r in rows) / max(1, len(rows)),
        "min_units": report["min_units"], "ticks": tick_count,
        "victim_parallel": ward.get("victim_parallel_batches", 0),
        "score_parallel": ward.get("score_parallel_batches", 0),
        "squad_batches": meta.get("squad_melee_batches", 0),
        "squad_queries": meta.get("squad_melee_queries", 0),
        "approach_batches": meta.get("approach_batches", 0),
        "motion_batches": meta.get("squad_motion_batches", 0),
        "motion_queries": meta.get("squad_motion_queries", 0),
        "local_skipped": meta.get("local_queries_skipped", 0),
        "pose_hits": retained.get("pose_hits", 0),
        "pose_misses": retained.get("pose_misses", 0),
        "mesh_draws": retained.get("mesh_draws", 0),
    }

def compare(reports):
    suites = defaultdict(lambda: defaultdict(list))
    for report in reports:
        suites[condition(report)][report["variant"]].append(summarize(report))
    for key, variants in sorted(suites.items(), key=lambda item: str(item[0])):
        print("\nSUITE", key)
        baseline = variants.get("baseline", [])
        reference = median(r["fps"] for r in baseline) if baseline else None
        for name, runs in sorted(variants.items()):
            stats = {k: median(r[k] for r in runs) for k in runs[0]}
            change = f"{(stats['fps']/reference-1)*100:+.1f}%" if reference else "n/a"
            if stats["diagnostic"]:
                change = "diagnostic"
            if stats["invalid_canvas"]:
                change = "INVALID CANVAS"
            if stats["invalid_skeleton"]:
                change = "INVALID SKELETON"
            if stats["core"]:
                valid = "NON-PARITY DIAGNOSTIC" if stats["core_valid"] else "INVALID CORE"
                print(f"{name:24s} n={len(runs):2d} FPS={stats['fps']:6.2f} [{valid}] P99={stats['p99']:5.2f} >8.33ms={stats['over120']:5.1f}%")
                print(f"  completed/requested={stats['core_completed']:.0f}/{stats['core_requested']:.0f} pending={stats['core_pending']:.0f} backpressure={stats['core_rejected']:.0f} maxQueue={stats['core_backlog']:.0f} "
                      f"nativeTick={stats['core_compute']:.3f}ms max={stats['core_max']:.3f}ms publish={stats['core_publish']:.3f}ms present={stats['core_present']:.3f}ms "
                      f"snapshotAllocations={stats['core_buffer_allocations']:.0f} eventsDrained={stats['core_events']:.0f}")
                continue
            if stats["frame_only"]:
                print(f"{name:24s} n={len(runs):2d} FPS={stats['fps']:6.2f} ({change}) P99={stats['p99']:5.2f} >8.33ms={stats['over120']:5.1f}% [detailed phases unavailable]")
                continue
            print(f"{name:24s} n={len(runs):2d} FPS={stats['fps']:6.2f} ({change:>7s}) "
                  f"P95={stats['p95']:5.2f} P99={stats['p99']:5.2f} >8.33ms={stats['over120']:5.1f}% >16.67ms={stats['over60']:5.1f}% "
                  f"AI={stats['ai']:5.2f}ms World={stats['world']:5.2f}ms "
                  f"WardP99={stats['ward99']:5.2f}ms Draw={stats['draw']:6.1f} "
                  f"MinUnits={stats['min_units']:4.0f} Ticks={stats['ticks']:5.0f}")
            if key[-2] and key[-2] >= 4:
                print(f"  victimParallel={stats['victim_parallel']:.0f} scoreParallel={stats['score_parallel']:.0f} "
                      f"squadBatches={stats['squad_batches']:.0f} squadQueries={stats['squad_queries']:.0f} "
                      f"approachBatches={stats['approach_batches']:.0f} motionBatches={stats['motion_batches']:.0f} motionQueries={stats['motion_queries']:.0f} localSkipped={stats['local_skipped']:.0f} "
                      f"poseHits={stats['pose_hits']:.0f} poseMisses={stats['pose_misses']:.0f} meshDraws={stats['mesh_draws']:.0f}")
            if key[-2] and key[-2] >= 5:
                print(f"  Physics={stats['physics']:.2f}ms PhysicsP99={stats['physics99']:.2f}ms "
                      f"worldPhases={stats['world_phases']:.0f} worldQueries={stats['world_queries']:.0f} worldParallel={stats['world_parallel']:.0f} "
                      f"targetShadow={stats['world_mismatch']:.0f}/{stats['world_compared']:.0f} "
                      f"motionRuns={stats['world_motion_runs']:.0f} motionUnits={stats['world_motion_members']:.0f} "
                      f"motionShadow={stats['motion_mismatch']:.0f}/{stats['motion_compared']:.0f} "
                      f"canvasVisible={stats['canvas_visible']:.0f} commandUpdates={stats['canvas_updates']:.0f} transforms={stats['canvas_transforms']:.0f} "
                      f"canvasFrames={stats['canvas_submits']:.0f} canvasFailures={stats['canvas_failed']:.0f} nativePose={stats['native_pose_updates']:.0f}/{stats['native_pose_reuses']:.0f} floorRedraws={stats['floor_redraws']:.0f} snapshotFrames={stats['snapshot_frames']:.0f} indexedCells={stats['indexed_cells']:.0f}")
            if key[-2] and key[-2] >= 6:
                print(f"  fixedSlotMoves={stats['slot_moves']:.0f} reparents={stats['reparents']:.0f} nativeFrames={stats['render_frames']:.0f} "
                      f"batchDraws={stats['batch_draws']:.0f} batchSprites={stats['batch_sprites']:.0f} poseShadow={stats['pose_mismatches']:.0f}/{stats['pose_checks']:.0f} "
                      f"preEffects={stats['pre_draws']:.0f} postEffects={stats['post_draws']:.0f} effectReuse={stats['pre_reuses']:.0f}/{stats['post_reuses']:.0f} motionRosterSyncs={stats['motion_squad_syncs']:.0f} "
                      f"motionPatches={stats['motion_patches']:.0f} workerPhases={stats['async_phases']:.0f} workerWaitTotal={stats['async_wait_ms']:.2f}ms")
            if key[-2] and key[-2] >= 7:
                print(f"  skeletonRuns={stats['skeleton_runs']:.0f} units={stats['skeleton_units']:.0f} "
                      f"brainUploads={stats['skeleton_uploads']:.0f} brainReuses={stats['skeleton_reuses']:.0f} "
                      f"shadow={stats['skeleton_mismatch']:.0f}/{stats['skeleton_compared']:.0f} replans={stats['skeleton_replans']:.0f} "
                      f"strikes={stats['skeleton_strikes']:.0f} fallback={stats['skeleton_fallbacks']:.0f} "
                      f"workerRuns={stats['skeleton_threads']:.0f} workerWaitTotal={stats['skeleton_wait']:.2f}ms "
                      f"directPose={stats['direct_pose_reads']:.0f}/{stats['direct_pose_fallbacks']:.0f} directBody={stats['direct_body_reads']:.0f}")
            if stats["bridge_profile"]:
                t = max(1, stats["bridge_ticks"])
                print(f"  bridge per published tick: pack={stats['bridge_pack']/t:.3f}ms nativeCall={stats['bridge_call']/t:.3f}ms "
                      f"apply={stats['bridge_apply']/t:.3f}ms scanIncludingPack={stats['bridge_scan']/t:.3f}ms "
                      f"roster={stats['bridge_roster']/t:.3f}ms legacyPlan={stats['bridge_plan']/t:.3f}ms (scan overlaps pack)")
        if len(baseline) > 1:
            fps = [r["fps"] for r in baseline]
            print(f"Baseline drift: {min(fps):.2f}..{max(fps):.2f} FPS")
        elif baseline:
            print("Single baseline: repeat suite before choosing a winner.")

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, default=Path("performance_reports"))
    parser.add_argument("--latest", action="store_true")
    args = parser.parse_args()
    reports = list(load_reports(args.root))
    if args.latest and reports:
        latest = max(r["metadata"]["suite"] for r in reports)
        reports = [r for r in reports if r["metadata"]["suite"] == latest]
    compare(reports)
