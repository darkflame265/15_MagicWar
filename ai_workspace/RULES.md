# AI Workbench operating rules

AGENTS.md and PERFORMANCE_CONTRACT.md remain authoritative. These rules apply to tooling only.

1. Start with status and inspect only relevant code. Query history before repeating a rejected method. Read evidence for any proposed reuse.
2. Prefer fixed 60 Hz ticks for simulation/functional checks. Durable-HP fixtures are not balance or human-play evidence. Do not alter the actual game's physics or time scale.
3. For candidate performance, first run quick affected checks, then exact A/B state/raster and fixed workload comparison. If workload or environment differs, mark inconclusive. Never infer causality from independent live FPS.
4. Rendered tests require explicit permission. Use bounded isolated runs; no GUI when concurrent-play restrictions apply. Never replace the user's live DLL to compare versions.
5. Preserve the pinned references; no automatic rebaselining, quality cuts, false pass or bypass. Quick selection is conservative and never release certification.
6. Record runtime, coverage, error and evidence per run. Investigate slow/repeated tasks with metrics. Add only measured useful tools; test tool changes, document their limitations and retain failed experiments. Avoid reimplementing the actual combat engine.
7. Preserve user files, editor, saves, staged changes and unrelated work. No autonomous background agent, self-modifying model or automatic commit/push. Scope and review any deployment or Git action explicitly.

8. For dense changes, use dense-match control and allowlisted switch screening before expensive live measurements. Keep detailed profiler switches off for acceptance. For attribution use local visible/hidden/visible brackets, preserve noisy/failed results, and distinguish exact state/draw-call evidence from timing variability. A fixed-tick P99 cannot certify the real-time dense target.

9. Read persistent local play-mode before execution. Keep diagnostic audio Dummy; do not bypass guarded concurrent-play restrictions or treat concurrent timings as acceptance. GPU offscreen output and physical resource isolation are distinct requirements.

10. For concurrent optimization triage prefer work/work-compare and saved work-state; report matched deterministic counters only. Replayed canonical fixtures are not full snapshots; reused evidence is not fresh verification. Never certify GPU performance or actual FPS from headless work.
