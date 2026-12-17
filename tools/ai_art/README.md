# MagicWar AI art production

## 필수 절차 (모든 채팅, WebGPT/Codex 공통)

1. AGENTS.md와 대상 가이드(`art/style_guide.md`, 체형/환경 가이드, 플레이어는 `art/units/player/animation_guide.md`)를 읽는다. `art_job.py prepare`로 고유 작업 폴더를 생성한다. 승인된 실제 원화/가이드 해시, 실제 PNG 첨부용 파일, 프롬프트를 준비한다. 새 유닛/환경은 대상과 같은 종류의 승인 원화를 추가 지정한다.
2. 생성 도구에 **실제 준비된 이미지 파일**을 참조로 전달한다. 경로 문자열, 텍스트 설명, 화면에서 본 것만으로는 전달 완료가 아니다. 도구의 실제 첨부/참조 수락을 확인할 수 없으면 생성·적용을 중지하고 차단 요인을 기록한다. 프로젝트 파일과 채팅 이미지 생성기의 접근 범위는 다르다. 유료 API 사용 금지.
3. 원화는 독립 포즈로 제작한다. 기존 캐릭터 수정은 같은 방향 원본을 항상 포함하고 이전 승인 프레임은 보조 참조로만 사용한다. 한 방향 1~4프레임. 새 캐릭터처럼 재해석 금지. 투명도 정리·균일 배율·피벗 정렬 후 규정 셀의 가로 한 줄 PNG를 준비한다.
4. `inspect`로 후보의 셀 크기·알파·잘림·중복 검사와 실제 기준 이미지 비교판을 생성한다. 기술 검사를 통과해도 스타일 일치가 보장되는 것은 아니다. AI 담당자가 비교판을 **실제 이미지로** 열어 외형/장비, 붓질/재질/광원, 시점/비례, 알파/피벗, 동작/인게임 크기를 모두 판단한다. 불일치는 불합격으로 남기고 새 작업 ID로 다시 준비한다. 자동 또는 빈 형식적 승인은 금지.
5. 실제 참조 전달 증거(도구/첨부 이름/수락 확인)와 5개 항목의 구체적 검수 근거를 기록한 JSON을 작성하고 `approve`를 사용한다. 사람이든 AI든 검수자가 사실을 명시한다. 이 기록은 자체 진술이며 생성기가 실제로 어떤 픽셀을 사용했는지 자동 증명하지는 않는다.
6. `import_asset.py import ... --review .../approval.json`만 사용한다. 일치하는 검수 기록이 없거나 후보·원본·가이드가 바뀌면 CLI에서 차단한다. 기존 파일 덮어쓰기는 기본 금지. 개별 프레임 검수가 끝난 뒤 아틀라스는 승인된 셀만으로 조립하고 별도 전체 시트 검수 후 연결한다. 원본/실패 시안/사용자 파일을 보존한다. 실제 적용은 씬/코드 연결, 충돌/가림/리소스 로드 검사와 구분한다.

### 예시 — 플레이어 동쪽 이동 시작 2프레임

```powershell
python -B tools/ai_art/art_job.py prepare player_e_start_001 --kind player --target art/units/player/archmage_move_start_east.webp --direction east --frames 2 --action "Anticipation and acceleration, existing mage identity"
python -B tools/ai_art/art_job.py inspect .design/ai_art/jobs/player_e_start_001 path/to/aligned_candidate.png
python -B tools/ai_art/art_job.py approve .design/ai_art/jobs/player_e_start_001 --delivery "<actual attachment receipt and filenames>" --visual-json path/to/review.json --reviewer "<reviewer>"
python -B tools/ai_art/import_asset.py import path/to/aligned_candidate.png art/units/player/archmage_move_start_east.webp --review .design/ai_art/jobs/player_e_start_001/approval.json
```

검수 JSON 키: `identity_and_equipment`, `paint_material_light`, `camera_and_proportion`, `alpha_and_pivot`, `motion_and_game_scale`. 각각 실제 비교 근거를 적는다. 자리표시자를 그대로 승인 입력으로 쓰지 않는다. 플레이어 기준 192px 셀, 그 외에는 `--cell`로 지정. 불투명 지면만 `--opaque` 사용. 비플레이어는 `--reference`로 대상 기준 원화 추가(환경은 2개 이상). 비플레이어 비교판 축소는 참고용이며 실제 월드 배율 비교가 별도로 필요하다.

## Environment reference pilot (WanGP)

For a prepared one-asset environment job (768 or 1024 square), the local adapter now accepts at least two actual approved environment attachments. Optional `--environment-crop X Y SIZE` must be supplied once per subject reference in manifest order; each square crop is saved losslessly and verified pixel-for-pixel against the original before inference. The full references remain in the manifest. This avoids forcing the wide architecture reference composition onto a ground material. No approval or runtime import is automatic.

```powershell
python -B tools/ai_art/local_art.py prepare .design/ai_art/jobs/reaper_floor_20261217_02 --seed 1817 --environment-crop 740 570 230 --environment-crop 840 320 280
```

Run only a new prepared job with `local_art.py run <job> --generate` and follow the existing inspection and approval gate. The model can choose an output aspect ratio based on reference images despite requested resolution. Three actual Reaper Realm drafts were generated; floor 01 failed dimensions and composition, floor 02 passed dimensions but failed seam/style review, portal 01 requires alpha and footprint correction. None is approved or active. Local job receipts, rejection reasons and draft board are preserved. Next investigate a complete independently painted horizontal floor strip (not repeated square tiles), then separated wall/pillar, brazier, crystal and portal artwork at game scale. Actual current in-game view and final visual review are required before activation.

## Single-sheet reference handoff (player)

When the local project is not directly accessible to the image generator, use a single lossless PNG instead of manually attaching four files:

```powershell
python -B tools/ai_art/art_job.py pack .design/ai_art/jobs/player_east_start_20261216
python -B tools/ai_art/art_job.py verify-pack .design/ai_art/jobs/player_east_start_20261216
```

The generated `reference_sheet.png` contains A: canonical full atlas; B: exact direction idle; C: exact direction cast; D: battlefield composition/scale, without resizing or changing their RGBA pixels. `reference_sheet.json` records regions and hashes. It is a reference, never a new game asset. For a received attachment that can be accessed as a file, add `--received <actual received image path>` to verify-pack. This verifies exact reference pixels, NOT acceptance by an image generation tool. A valid local sheet alone does not authorize generation or approval.

If no verified automatic attachment route is available in a chat, ask the user to attach this ONE PNG using the normal attachment UI. Use A/B/C to preserve the identity and render style and D for scale only; do not reproduce the reference panel or captions in the candidate. Keep the actual attachment in the image generation request. Record its accepted attachment identity and reference-delivery evidence in the review. If the generator cannot accept the reference, stop without replacing existing art. The existing browser extension is an output-to-local inbox only, not an input upload mechanism. Do not claim automated upload based on the presence of the extension.

## Dedicated chat attachment folder (required)

Run `python -B tools/ai_art/art_job.py handoff <job-folder>` after preparing a job. It copies only the actual reference attachment PNG(s) into `.design/ai_art/handoff/<job-id>/` and verifies the originals. Give the user that folder path, not the internal jobs folder. Never overwrite changed copies or delete unexpected user files. For player jobs the folder contains exactly one reference_sheet.png. Use the actual uploaded attachment as the generator reference; an uploaded WebP may be recompressed by the chat service, so record the received format and do not claim byte/pixel equality without verification.

For a retry after the full reference sheet has already been attached, add `--focus` to the handoff command. The separate `<job-id>-focus` directory contains only the exact 192x192 direction.png, as a supplemental close-up; keep the full canonical reference in context. A single direction crop is not a replacement for the canonical style references when starting a new chat.

## Local AI-operated image editing (WanGP pilot)

Prefer this route when the approved local image files need to be passed to an image editor without asking the user to upload them into ChatGPT. The project uses the existing WanGP installation (WanGP Python API, not a ChatGPT upload API). No browser UI automation, paid API, or credential access is required.

```powershell
python -B tools/ai_art/local_art.py status
python -B tools/ai_art/art_job.py prepare player_east_local_001 --kind player --target art/units/player/archmage_move_start_east_01.webp --direction east --frames 1 --action "Subtle anticipation, preserve identity"
python -B tools/ai_art/local_art.py prepare .design/ai_art/jobs/player_east_local_001
python -B tools/ai_art/local_art.py run .design/ai_art/jobs/player_east_local_001 --generate
```

Use a unique job ID for each retry. The first actual local job is already prepared. The adapter uses installed WanGP's documented Python API and FLUX.2 Klein 4B as an initial, unvalidated candidate for an 8GB GPU. It reads actual direction.png and the original atlas directly from the local verified job, with the battlefield concept used for review only. Defaults are loaded from the API, then fixed seed, 768 square, one image and four inference steps are applied. Status is a conservative on-disk check; real model capability/availability checks precede submission. Missing weights block generation; no implicit download, no automatic model selection or fallback to text-only. Heavy inference requires an explicit generation request and no concurrent play. Model installation is a separate, one-time prerequisite. Install the exact pinned model bundle (about 8.84 GB) with python -B tools/ai_art/install_local_model.py --download. This checks size and available SHA-256, does not replace mismatched existing files, and limits each download invocation. FLUX.2 Klein 4B upstream is Apache-2.0; see https://huggingface.co/black-forest-labs/FLUX.2-klein-4B. The local WanGP v20.21 installation completed the pinned bundle on 2026-12-16.

The source image and candidate remain local. The output and receipt are isolated to the job; the receipt documents supplied reference hashes and generation result, not artistic identity. The output may be opaque and require background cleanup, uniform resizing and pivot alignment before the existing inspect/approve/import gate. Do not automatically approve or activate any frame. Use the same model/version/settings for reproducibility trials; no guarantee of identical pixels or approved quality. Actual RTX 3060 Ti inference succeeded for player_east_local_002 and player_east_local_003 (768x768 RGB JPEG, 4 steps, seed 1731). Both visual reviews rejected the results: first too close to idle, second changed the viewing angle and details. No approved art. Preserve the raw output and review; improve pose conditioning and alpha cleanup only after a suitable pose. The initial 001 runtime attempt failed on the API metadata wrapper; fixed without removing its receipt. Do not ask for repeated chat attachments if the local route is usable.

### Focused pose and matte pilot

For the east-facing pilot only, `local_art.py prepare <job> --focus --seed 1731` passes the exact direction crop alone to the local editor, to avoid mixing the other angles in the full atlas. The full atlas and all canonical references remain in the verified manifest and review. This is an experimental conditioning path, not a relaxation of the production art gate. A job-specific copied WanGP configuration uses lossless PNG, absolute existing checkpoint paths, and offline inference; never commit the local config.

```powershell
python -B tools/ai_art/normalize_sprite.py .design/ai_art/jobs/player_east_local_004
python -B tools/ai_art/art_job.py inspect .design/ai_art/jobs/player_east_local_004 .design/ai_art/jobs/player_east_local_004/aligned_candidate.png
```

The matte tool requires NumPy and SciPy (already present on the tested PC), a uniform background and one dominant subject. It checks border color, separates the exterior background, decontaminates a narrow edge fringe, uniformly resizes the entire canvas to 192px, and preserves the fixed (96,98) pivot. No silhouette-fit rescale, warp, synthesized pose, or automatic art approval. A small explicit translation is available only after landmark review. Technical geometry does not certify anatomical alignment or art quality; review the real image at world scale. Nonuniform backgrounds, clipped/fragmented sprites and excessive scale differences are rejected.

Actual focused results 004 and 005 both generated 768px PNGs and passed normalization/technical inspection; rejected visually (004 brighter navy, too close to idle; 005 running legs/changed robe incompatible with hover). The single-reference mode is not yet a production solution. Next experiment should constrain the pose spatially (local edit mask or independently authored pose reference) without deforming the original or hiding required details. Do not mass-produce 424 frames or wire unapproved art into gameplay.

### Masked robe edit pilot

For an east-facing cloth-only frame, prepare a one-frame player job and use `local_art.py prepare <job> --masked --seed 1732`. This derives a 768px flat-background guide and a binary lower-left robe mask from the canonical 192px crop. WanGP FLUX.2 inpainting mode 2, VAG, masked denoising mode 0 is used with the guide and mask. The mask is intentionally local, not a general full-body animation solution. The normalized output uses newly generated pixels inside the mask and a narrow inward feather; protected RGBA outside it is copied exactly without rotation, displacement or warping. The fixed mask, guide, request and output are verified; no automatic artistic approval.

Actual jobs player_east_mask_001 and 002 both completed generation, alpha normalization and inspection. In each, 32137 protected pixels were unchanged in the final saved RGBA. 001 rejected for inadequate move-start motion. 002 accepted as one **still cloth-only glide keyframe**, after visual inspection at 192px on light/dark backgrounds and 54px game scale. Its approved source was imported losslessly as `art/units/player/archmage_glide_east_01.webp` (SHA256 5ee872b6273c3338557713ca041fdd84f59402ab8e57fcfbc378b73401341ebb); local review/approval and raw images are in the matching job directory. No runtime connection, animation-loop approval, or full body anticipation claim. Next: generate complementary cloth frames, compare the actual sequence, and develop a separately reviewed pose-edit strategy for start/stop/turn without freezing necessary body motion. Do not activate incomplete clips.

### East glide three-frame pilot

Jobs player_east_glide_002/003 generated two complementary cloth-only poses with the same canonical mask. Each had one detached translucent island below the robe; the new cleanup removes only tiny nonopaque islands wholly inside the edit mask, away from the main silhouette. Exactly 15 pixels removed per candidate. Initial candidate, raw output and initial comparison/inspection (initial_review/) are retained; refined candidates inspected and individually approved. Imported losslessly as archmage_glide_east_02.webp and _03.webp. The three approved still frames are distinct and preserve all 32137 protected pixels across every transition, including wraparound. The preview at .design/ai_art/previews/player_east_glide_20261216/glide_preview.gif contains 3 frames of 90ms each, loop=0; file timing verified, not a visual motion-quality or in-game certification. sequence_review.json records hashes and transition counts. No active renderer changes. Next review actual temporal continuity, then develop authored body anticipation/braking/turn poses and integrate validated clips only.

### Upper-body and independent pose-layout experiments

East-only experimental `--upper` (schema 3) edits hood/shoulders/upper torso with a separate mask while retaining the lower robe and feet. Existing schema 2 robe jobs are unchanged. Actual upper_001/002 generated and passed matte/technical inspection with 21509 protected RGBA pixels unchanged each. Both rejected visually: face opening/hood changed and intended anticipation/braking not legible. `--layout` (schema 4) uses exact direction PNG plus an independently drawn geometric pose sketch (pose_layout.py), not a transformed original or production sprite. Actual player_east_layout_001 generated and passed technical inspection; forward inclination more apparent but identity, face, gold edging and robe drifted, rejected. All three visual review records retained. These methods are experimental, not approved production paths. Do not mass-generate using them or activate incomplete clips. Further pose work needs finer identity/landmark constraints or a different authoring model; three previously approved east-glide cloth stills remain unchanged.

### East effort trial (not an approved production path)

Existing FLUX.2 masked editor, schema 5 / --effort, protects the face/front rim, chest, hand and feet while repainting rear hood, mantle and robe. Three actual candidates player_east_effort_001..003 (0.75, 0.75, 1.0 denoising) passed technical inspection with 22971 protected pixels unchanged in each. All rejected visually: near-idle body, no readable anticipation/propulsion, edge artifacts or small cloth-only changes. Retain local evidence; do not repeatedly retry this fixed-face profile for full-body move_start. Existing 2D art remains canonical. User explicitly declined Blender/3D and requested the original 2D plan: east start, stop, turn, east full movement review, other seven directions, combat, idle, then final game review. No new production environment or new model installed. No incomplete activation.

### Same-direction cast reference and adaptive failure policy

--cast-reference uses exact idle and existing same-direction cast as anatomy/style references, not the cast action itself. Actual player_east_castref_001 generated/normalized/inspected; rejected for face/material drift and visible baked floor shadow, although the gathered-arm pose is more apparent. Do not use the candidate in gameplay. See report/AI_ADAPTIVE_ART_WORKFLOW_20261216.md and the policy at the start of WORK_STATE.md. After repeated equivalent failures, change the hypothesis or advance independent production work, not just prompt/seed. Do not lower the art gate. Existing hashed guide files are unchanged so previous manifests remain valid.

### Southeast glide expansion

Schema 6 extends the existing masked robe editor to the canonical southeast crop, using a reviewed direction-specific polygon rather than mirroring or reusing the east art. Old schemas remain intact. Local jobs player_se_glide_001..004 all generated and passed technical inspection; 001/002 individually approved and losslessly imported (rounded curl and relaxed fold), 003 rejected for excessively long pointed gold flap, 004 rejected for sleeve-like tubular opening. All 33065 protected RGBA pixels preserved. Southeast stills 2/3, east 3/3. Do not enable an incomplete clip. Stop equivalent third-frame retries; use stronger silhouette/cloth shape guidance or advance independent directions within the original 2D plan.

## WebGPT (ChatGPT + Windows MCP)

기존 Chrome 확장 기능: chrome://extensions → 개발자 모드 → 압축해제 확장 로드(`C:\15_MagicWar\tools\ai_art\browser`). ChatGPT에서 생성 이미지 우클릭 → Save image to MagicWar inbox. 선택 이미지에 한정. 기본 Downloads/MagicWarInbox. 화면 픽셀 PNG이므로 원본 바이트 보존은 보장하지 않는다. 공식 다운로드를 대체 경로로 쓸 수 있다. 확장이 실제 설치됐는지 확인하지 않고 전송 완료를 주장하지 않는다.

```powershell
python -B tools/ai_art/import_asset.py list
```

로컬 수신 파일을 확인한 뒤 정렬·검수한다. 이미지가 로컬에 존재하지 않으면 적용 완료가 아니다. 사용자가 직접 파일 전달해야 하는 경우가 있다.

## Codex (local)

실제로 사용 가능한 생성 도구 및 참조 전달을 확인한다. 로컬 PNG 원본을 확보하여 같은 검수 절차 사용. 현재 유료 API 설정이나 로컬 생성기 설치는 확인되지 않았다.

## 저장과 테스트

원본은 `.design/ai_art/sources`에 SHA-256 이름으로 보관한다. 검수 작업 기록은 `.design/ai_art/jobs`에 로컬 보존한다. 프로젝트 가이드와 도구는 Git으로 공유된다. 검수 완료한 원화와 관련 코드만 커밋한다. WebP는 무손실 exact 모드 및 RGBA 왕복 검사. `import_asset` 함수는 변환 단위 테스트/기존 로컬 프로그래밍용 저수준 함수이며, AI 생성물의 검수 절차 우회에 사용하지 않는다.

```powershell
python -m unittest discover -s tools/ai_art -p 'test_*.py' -v
```
