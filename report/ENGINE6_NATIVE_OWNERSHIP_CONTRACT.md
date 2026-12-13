# Native ownership contract and regression prevention

**Historical checkpoint:** superseded for Hall activation and DBD status by ENGINE6_HALL_NATIVE_RESTORATION.md; contract and strict ownership requirements remain in effect.
Base 7a14870. User explicitly rejects replacing the existing C++ engine with GDScript for feature work. Earlier 5b872cb temporary compatibility decision bypassed native simulation and world/unit presentation because DBD prevented compilation of the new API. This was avoidable: extend C++ and stage until allowed to build. User did not approve the ownership substitution.

## Applied
- Mandatory policy at top of AGENTS.md supersedes historic notes. Existing scoped specialist adapters/peaceful/settle are legitimate, but whole-room script substitution, silent native fallback, disabling proven rendering and quality changes are not automatic feature-work decisions. Build restrictions require staging, not engine replacement.
- Native roster import failure now explicitly stops physics, and _physics_process also guards the failed native state. Explicit alternate engine choice is separate. HUD labels failed import as stopped and current Hall script owner as temporary compatibility, not generic legacy special encounter. Intentional tradeoff: a failed native setup now stops rather than attempting automatic gameplay recovery. Failure path reviewed, not fault-injected in this checkpoint.
- Strict normal default route flag --require-native-owner independently checks actual seven map owners, native step count, one import, zero legacy AI ticks, ordered coverage. Hall requires direct native portal release, no compatibility or muster, actual safe-boundary start before reserve drain, enemy movement before first ally, allied motion while queue pending, early-clear reserve accounting and one export. Shared with opt-in native route test, which remains unexecuted on current DLL. Strict mode disallows other user flags to prevent opt-in/historical false acceptance.
- Integrated rendered gate first runs strict default headless route, aborts on nonzero exit, error or missing/duplicate/incomplete success marker. Existing-log only historical comparison, cannot certify final 800 target. This is a local mandatory validation gate, not a GitHub branch-protection service; it cannot prevent someone from deliberately skipping the gate.
- Current Hall compatibility owner retained ONLY as known temporary debt; removal now would restore rejected formation wait with old DLL. Normal F5 still uses it. No new fallback, no expansion, no new C++ build or FPS measurements. Release remains blocked by strict gate. Do not count the compatibility smoke as native restoration.

## Verification
Python gate6/6, strict default actual route intentionally fails with exit1: 85 checks/2 failures, native forest/entrance/village/gate/courtyard verified, rejects Hall, boss not reached. No script errors. Ordinary smoke103/103 through boss, unchanged immediate Hall action; forced early clear18 released/44 carried, not natural victory proof. Initial source-edit script assertion due to indentation corrected before tests. No native fault-injection, compiled candidate, live rendering or performance proof. DBD mode remains active.

## Next
Explicit gameplay release/build authorization: quiet single-job build, focused --require-native pending/clearance tests, real opt-in Hall route including enemy activity before first wave and prolonged release, fix native issues, default native activation and remove compatibility. Run strict default gate to green without alternate flags, then phase-specific FPS and visual acceptance and scope expansion. Do not restore muster or claim success from source alone. Existing baseline migration remains intentional and separate.

Evidence: report/engine6_evidence/engine6_native_ownership_contract.json

Current override (2026-12-12): the retired knight Iron Will skill must not return in any native or specialist/legacy presentation. Native presentation revision2 required; no compatibility fallback. Report ENGINE6_TROOP_PARITY_AND_KNIGHT_RETIREMENT.md records the tested removal and current visual scope.

2026-12-12 update: native presentation ABI3 required. Shield protected and HP danger display derived from real authoritative state; no retired skill restored. Keep all failed/deferred diagnostic optimization modes off until exact visuals and matched frame/tail benefit proven.

Measurement policy: fixed-work gate complements strict default owner and rendered release gates. No gameplay ownership, route defaults or retired features changed. See ENGINE6_DETERMINISTIC_WORK_COST.md.

2026-12-12: compact projectile capacity and static scenery spatial index are presentation-only; native ownership, exact projectile interpolation and all retired-feature exclusions unchanged. Rect batch/lazy ring diagnostic OFF. Work preflight and rendered compact test complement release gates, current full FPS gate not satisfied.

User-directed everyday acceptance: use serial headless local work gate irrespective of concurrent apps. Exact CPU behavior changes may be locally accepted with strict owner, matched outputs/coverage and nonregressing operation counts. GPU-visible changes require separate rendered validation; original rendered release gate stays strict. No FPS evaluation during routine development. Row-span optimization preserves native specialist owner; no retirement reversal.

Wall rows and sprite lookup reuse are exact CPU-only local optimizations. Original ownership, stage progression and E unchanged. Auxiliary ceiling complements fixed-work gate, no release certification.

Victory recruitment quotas are settlement-only, not an alternate combat owner. Native handoff/death eligibility, one-shot rewards and carry pipeline unchanged. F10 historical workload remains explicit development context; F5 production recruitment reduced.

Run item effects applied at peaceful reward/shop boundary using existing weapon/skill configuration; no ownership change, no inventory processing per battle tick. Normal F5 new modal progression, F10 fixed work stays historical. No native DLL changes.

Shared director recovery extends existing C++ AI only; production default true, pre-tick historical fixture opt-out is explicitly limited to preserved old-work comparison, not an alternate combat owner. New behavioral work trace is separately repeat-validated.
