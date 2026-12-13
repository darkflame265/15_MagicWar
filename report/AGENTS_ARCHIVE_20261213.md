# MagicWar 프로젝트 지침

## 현재 작업 모드 (2026-12-13 KST)
- DBD 동시 플레이 모드 종료 (2026-12-13 15:28 KST, 사용자 명시). 일반 작업 정책으로 복귀한다.
- 일반 작업은 기존 일상 개발 정책을 따른다. 사용자가 명시적으로 요청한 성능 측정에 한해 격리된 Godot 렌더링 및 FPS 벤치마크를 순차 실행할 수 있다. 다른 프로세스는 조작하지 않는다.

## Current everyday development acceptance policy (user directive, 2026-12-12)
- User does not need to report DBD or other concurrent software. Assume the PC can be busy at any time. Default routine: serial headless below-normal priority, isolated user data, one-job native builds. Do not launch GUI, uncapped FPS, GPU stress, or manipulate other processes/settings during ordinary work. No FPS-based decision or performance conclusion from wall-clock watchdog failure.
- Use `python tools/run_engine6_local_gate.py --output performance_reports/local_work_next` (fresh directory). This runs strict native ownership, campaign, projectile/24k capacity, health command parity, village, headless FX and compact buffer tests, then fixed-work two orders against original v1 AND the explicit cumulative accepted work ceiling. Keep deterministic workload, output and coverage equal; count new overhead, not just reduced operations. CPU cycles/thread CPU time are supplemental, not absolute independent metrics. Never infer FPS from work counts.
- This policy supersedes historical demands for matched FPS before accepting a local exact-behavior CPU algorithm. New raster/compositing changes still need rendered visual verification before activation. The integrated rendered release gate and historical FPS baselines are retained for explicit later release/800-FPS certification only. No automatic rebaseline or release claim. Do not change engine ownership or revive retired skills.
- Latest accepted work ceiling: `report/engine6_evidence/engine6_work_cost_accepted_row_span_v1.json`; exact same traces and only decreased counters vs preceding accepted capture. Health style cache remains diagnostic OFF because total native presentation cycles are mixed and renderer submissions unchanged.

## Mandatory Engine 6 ownership contract (2026-12-12; overrides historical exceptions)

- Keep C++ authoritative for normal campaign battle AI, collisions/projectiles and native unit presentation. Feature work must extend the existing native owner and reuse accepted common render/HUD paths. Never substitute a whole-room GDScript/legacy owner, silently change engine selection, disable accepted optimization, or lower visual quality for convenience. Existing scoped specialist adapters and peaceful/settle ownership are legitimate; do not expand them into combat fallback.
- DBD/build restriction is not permission to change production ownership. Stage source changes behind a diagnostic opt-in until compiled and validated; keep prior stable default, disclose unavailable features and obtain explicit approval for any proposed ownership change. Do not claim unbuilt source is live gameplay.
- Hall restoration (2026-12-12): rebuilt native DLL, immediate portal release now default, removed stage-long script compatibility and its obsolete fixture. Missing portal ABI fails native setup; no automatic script or muster fallback. Historical march requires explicit diagnostic flag only. Focused native 300/300, default strict ownership 7/7 (109/109), development Hall 55/55, campaign 565/565. Exact portal command retention enabled after paired Hall 574.16->820.94 and 552.50->773.03 FPS, five exact pixel pairs, 573 checks; common native prefix only. Full rendered fixture 1385 checks passes, historical workload gate still fails; local default is not release acceptance.
- Native initialization failure must stop combat with explicit error, not silently fall back. Explicit diagnostic/rollback choice remains separate. HUD must disclose actual owner.
- Before accepting any normal campaign feature/release, execute the strict default route: `python tools/run_quiet.py --low-priority --timeout 45 --log performance_reports/quiet/native_owner.log godot -- --script res://tests/engine6_default_route_test.gd --quit-after 4800 -- --require-native-owner`. Require exit 0, no errors, `NATIVE_OWNERSHIP_GATE maps=7 failures=0`. No opt-in/historical flags; extend the required route list for actual new maps. A compatibility smoke pass does not satisfy it.
- Integrated `tools/run_engine6_gate.py` runs the strict ownership gate before rendered validation. Existing-log mode is historical analysis only, cannot certify final target. Require compiled DLL capability, actual boundary/native steps, class behavior during pending waves, single import/export, current matched FPS and visual gates before making candidate default/releasing. No weakening checks or rebaselining to hide failures. If a gate cannot run under gameplay restrictions, record it as blocked and defer activation rather than using a substitute owner.


## 단일 정식 시나리오 및 Practice 계약 (2026-12-13)
- 정식 시나리오는 하나다. Practice는 동일 시나리오의 시작 맵과 초기 병력/아이템/영혼/난수 등 상태만 구성하며 저장 격리와 명시적 테스트 단축키만 다르다. 동일 초기 상태/입력의 전투, 보상, 이동, AI, HUD, 렌더링 및 최적화 규칙은 같아야 한다.
- 일반 스테이지 생성, 다음 목적지, 진입 좌표 및 보상 분류는 battlefield/campaign_route.gd의 단일 경로를 사용한다. Practice 시작 데이터는 battlefield/diagnostics/practice_start.gd에 격리한다. 맵 추가 시 공통 규칙을 복제하거나 Practice 전용 전투 구현을 추가하지 않는다.
- 공통 기능 기본값은 공통 소유자/초기화 경계에서 지정한다. 맵 생성자의 선택적 활성화 플래그나 Practice 분기에 의존하지 않는다. 보스 등 의도된 콘텐츠 특수 규칙과 명시적 역사 진단은 별도 표시한다. C++ 소유권 계약 유지.
- 신규 공통 기능은 직접 API 단위 검사뿐 아니라 실제 F5 정식 경로와 F10 Practice 실제 진입/동작 회귀 검사를 모두 통과해야 한다. 동일 상태 비교에서 차이를 숨기는 모드별 테스트 보정, 강제 기능 활성화, 임의 재기준화는 금지한다. engine6_practice_pressure_test.gd 등 실제 동작 검사를 유지한다.
- 이전 엔진 및 렌더 비교 경로는 명시적 진단 전용이다. 일반 게임 UI에서 선택할 수 없게 유지하고, 현재 기능/테스트 의존성을 확인하기 전 무단 삭제하지 않는다. 공유 작업의 미커밋 변경을 보존한다.

- 기사 병과는 플레이어 전용 추격조와 일반 플레이어 어그로 편성에서 제외한다. 아군 유닛만 직접 공격하며, 아군이 전멸하면 직접 추격/공격하지 않는다. 아군 대상 회전 베기·돌진의 기존 범위 충돌 피해는 유지하고, 부활한 아군을 다시 공격한다. 모든 일반 맵과 Practice에 동일 적용한다.

- 마을 A 비전투 주민은 지정 대피소가 아니라 미인지 주민에게 경보를 전달하고, 안전한 전달 대상이 없으면 위협을 피해 도주한다. 기존 저항 주민/민간인 전문 행동 어댑터와 C++ 전투 소유권은 유지한다. 정상 진행과 Practice에서 같은 행동을 사용하고, 과거 대피소 방식은 명시적 역사 진단에만 유지한다.

- 모든 살아 있는 민간인 NPC(TRAVELER: 숲길 여행자, 마을 주민)의 기본 체력/공격력은 공통 상수 1/1로 고정한다. 비전투 주민은 공격 허용 여부를 별도로 유지하며, 부활하여 전투 병과로 편입된 아군의 능력치는 기존 병과 규칙을 따른다.

## 유닛 및 환경 리소스 경로 규칙

- 모든 유닛 이미지와 아틀라스는 `art/units/`에 저장한다. 플레이어는 `player/`, 전투 병력은 `troops/`, 민간인 및 직업 NPC는 `civilians/`를 사용한다. 향후 보스 등 새로운 분류가 필요하면 `units/` 아래에 추가한다.
- 민간인 이동·공격·작업·운반 애니메이션은 처음 등장한 맵과 무관하게 `units/civilians/`의 공용 파일을 참조한다. 캐릭터 제작용 원본은 `units/civilians/source/`에 보관한다. 맵마다 같은 유닛 이미지를 복제하지 않는다.
- 건물, 지면, 충돌 마스크, 환경 장애물, 작업 시설과 분리된 소품은 `art/environment/`에 유지한다. 맵별 배치와 등장 인원은 스테이지 데이터에서 관리한다.
- 파일 이동 시 모든 게임 코드, 씬, 제작 스크립트, 가이드의 참조를 갱신하고 Godot UID와 원본 이미지 바이트를 보존한다. 신규 리소스가 실제 로드되는지 검증한다.

## 전장 유닛 아트

- 플레이어 또는 유닛의 외형, 스프라이트, 애니메이션을 기획·생성·편집·적용하기 전에 [MagicWar 아트 스타일 가이드](art/style_guide.md)를 읽는다. 이미지만 생성하는 작업에도 적용한다.
- 이미지 생성 요청에 가이드의 기준 이미지를 함께 제공하고, 요청한 병과와 진영, 방향, 동작, 인게임 표시 크기와 4K 기준 원본 셀 크기를 명시한다. 기존 유닛을 수정할 때는 해당 유닛의 최신 적용 이미지도 참고한다.
- 전투 스프라이트와 전투 HUD용 아틀라스는 PNG로 제작·편집하고, 최종 게임 리소스는 가이드의 변환 도구로 RGBA를 완전히 보존한 무손실 WebP로 저장한다.

- 일반 인간형 전투 유닛 및 대응 스켈레톤 병과는 [인간형 전투 유닛 체형 가이드](art/unit_proportion_guide.md)를 반드시 추가로 따른다. 민간인 체형을 기준으로 동일 월드 스케일 비교 및 방향별 검수를 시행하고, 플레이어의 SD 체형을 일반 병력에 복제하지 않는다.

## 환경 오브젝트 및 건물 아트

- 건물, 환경 소품, 작업 오브젝트, 자연물 및 지면 아트를 기획·생성·편집·적용하기 전에 [MagicWar 환경 오브젝트 및 건물 작화 가이드](art/environment_style_guide.md)를 반드시 읽고 따른다. 이미지만 생성하는 작업에도 적용한다.
- 신규 주요 환경 에셋은 승인된 기존 에셋 두 개 이상을 실제 이미지로 참조한 AI 완성 원화를 원칙으로 한다. 기존 건물 재질의 잘라 붙이기, 반복 타일링, 원근 투영으로 새 건물을 만드는 방식은 금지한다.
- 가이드의 ‘승인된 기준 이미지’ 표에서 작업에 맞는 원화를 고르고, 생성 요청에 각 이미지에서 따를 시점·광원·재질을 명시한다. 적용 전에 같은 월드 배율의 비교 화면을 확인한다.
- 비교 화면에서 작화·시점·명암·색감·해상도를 검수한다. 시각적 기준을 충족한 후보를 적용한다. 생성이나 전송이 실패하면 기존 에셋을 보존하고 한계를 보고한다.
- 최종 환경 텍스처는 가이드의 변환 도구를 사용한 무손실 WebP로 저장하고, 필요한 충돌 마스크와 임포트 설정을 함께 검증한다. 기능 테스트 통과를 시각 품질 승인으로 대체하지 않는다.

## 공통 배경 장애물 및 가림 연출

- 모든 스테이지는 `BattleStage.background_obstacles`를 통해 배경에 포함된 실제 충돌 구조물을 등록한다. 신규 맵마다 `arena.gd`에 맵 이름별 반투명 분기를 추가하지 않는다. 배경 장애물이 없으면 등록하지 않는다.
- 신규 환경 원화는 장애물 아래까지 이어진 기본 지면, 투명 배경 장애물 파츠, 실제 접지 충돌 데이터로 분리한다. 파일 개수는 자유이며 아틀라스 사용도 허용한다. 단순 맵 경계와 비충돌 장식은 반투명 대상에서 제외한다.
- 배경 장애물에 접근하거나 접촉하면 해당 파츠 전체가 40% 불투명도로 전환되고 전체 충돌 외곽선이 표시된다. 이탈하면 복귀한다. 기본 접근 거리 40 월드 px, 전환 0.1초, 복귀 0.2초이며 기존 독립 오브젝트의 가림 연출은 유지한다.
- 기존 `FormationCover` 충돌 데이터를 재사용하고 중복 물리 충돌을 등록하지 않는다. 지면 → 유닛/전투 → 배경 장애물 → HUD 순서와 실제 접지선을 검수한다. 외곽선과 검사 범위는 사전 계산하고 현재 스테이지만 갱신한다. 원본의 가려진 지면 복원은 실제 원본과 불투명 합성 비교 및 반투명 시각 검수를 거친다.
- 제작/등록 절차는 [환경 아트 가이드](art/environment_style_guide.md)의 배경 장애물 레이어 규칙을 따른다. 신규 맵 완료 조건에 근접/접촉/이탈, 인접 파츠 독립성, 맵 전환 초기화, 충돌 디버그, FPS 검수를 포함한다.

## 스테이지 클리어와 병력 편입

- 전투 스테이지를 클리어하면 해당 스테이지에서 쓰러진 적 병사가 아군 언데드로 한 번만 편입된다. 플레이어와 아군의 처치에 같은 규칙을 적용한다. 병과는 유지하며, 민간인은 약골 스켈레톤으로 편입한다. 후방 경비병 병과는 폐기한다. 병과 번호 5는 호환성을 위한 예약 번호로 남기고 신규 유닛 생성에 사용하지 않는다.
- 신규 전투 스테이지는 아레나의 공통 클리어 처리와 `BattleStage.recruit_fallen_enemies()`를 사용한다. 성문 개방, 출구 표시, 이벤트 등 맵별 연출은 병력 편입과 독립적으로 처리한다. 초반에 E로 소생을 배우는 스테이지도 같은 병력 편입 규칙을 사용한다.
- 신규 병과는 `BattalionBattle.RECRUITED_ROLES`에 대응 병과를 등록한다. 편입에서 예외인 병사는 `recruitable_after_defeat`로 명시한다. 별도 패턴을 가진 보스는 전용 소생 규칙이 정해질 때까지 병사 편입 대상에서 제외한다.
- 자동 테스트에서 병과별 편입 수, 중복 방지, 다음 스테이지 인계를 확인한다. F10 직행 테스트는 앞 스테이지의 병력 데이터와 공통 병과 변환 규칙을 사용해 예상 편성을 검증한다.

## 작업 완결성 및 자동 적용 원칙

- "계획짜줘"는 조사와 계획, "이미지 후보 보여줘"는 시안 제작까지를 뜻한다. "적용해줘", "수정해줘", "만들어줘" 등 프로젝트 변경 요청은 실제 프로젝트 파일에 반영하는 것까지 포함한다. 이미 승인된 계획에 대해 불필요한 추가 계획이나 재승인을 요구하지 않는다.
- 이미지 생성, 코드 초안, 설명, 미리보기, 전송 파일 제작은 중간 단계다. 실제 적용 요청을 받은 경우 가능한 남은 단계를 현재 작업에서 이어서 수행하고, 생성만으로 종료하거나 적용 완료라고 보고하지 않는다.
- 에셋 작업은 지침 확인 → 승인 원화 참조 → 생성 파일 확보 → 동일 월드 배율 비교 → 투명 배경·접지·해상도 정리 → 무손실 WebP 변환 → 검증된 전송 → 실제 리소스와 코드/배치/충돌/가림 반영 → 가능한 인게임 검수 및 테스트 → Git Commit 순으로 진행한다.
- 이미 적합한 생성 원화가 있으면 우선 재사용한다. 도구로 직접 처리 가능한 다운로드, 파일 변환, 전송, 파일 이동, 코드 수정 및 테스트를 사용자에게 요구하지 않는다. 클라우드와 로컬 간 전송은 지원되는 파일 읽기와 Base64 전송 등 검증된 경로를 사용하고 해시로 무결성을 확인한다.
- 동일한 실패 방식을 반복하지 말고 실제 연결 상태와 파일 존재 여부를 확인한 뒤 대체 방법을 사용한다. 이미지 생성 응답이나 도구 제약으로 중단되었다면 다음 적용 요청에서 기존 파일과 작업 상태를 확인하고 남은 단계부터 재개한다.
- Godot 실행/테스트가 실제로 불가능하면 가능한 파일 적용과 정적 검증까지 진행한다. 실행하지 않은 테스트는 생략 사유를 명시하고 인게임 시각 승인은 보류한다. 검증 불가 또는 새 실패가 있으면 아래 Git 규칙에 따라 커밋을 보류한다.
- 완료 보고는 실제 파일 변경, 적용 여부, 검수 범위, 테스트 결과, 커밋 ID와 남은 한계를 구분한다. 연결 불가나 테스트 불가를 도구 확인 없이 추정하지 않는다.

## 바이브 코딩 실행 환경 구분: WebGPT / Codex

- 작업 시작 시 현재 실제 실행 환경을 확인한다. WebGPT는 ChatGPT의 이미지 생성 환경과 Windows MCP 터미널이 분리된 환경이다. Codex는 로컬 작업 디렉터리와 사용 가능한 이미지 생성 도구를 직접 확인하는 환경이다. 한 환경의 도구나 권한이 다른 환경에도 있다고 가정하지 않는다.
- WebGPT: ChatGPT에서 생성한 이미지를 브라우저 확장 MagicWar Art Import 또는 공식 다운로드 기능으로 로컬 수신함에 저장한다. 파일이 실제로 도착했는지 확인한 후 터미널에서 가져오기 도구를 실행한다. 브라우저 제어 권한이 없으면 사용자가 해당 이미지에서 저장 메뉴를 한 번 실행해야 할 수 있다. 다운로드 완료를 추정하지 않는다. Base64는 원본 바이트를 실제로 읽어 전달할 수 있을 때만 사용한다.
- Codex: 현재 사용 가능한 이미지 생성 도구/스킬을 확인하고, 지원되면 생성 원본을 로컬 파일로 직접 저장한다. 원본이 로컬에 있다면 브라우저 확장이나 Base64를 거치지 않는다. 이미지 생성 도구가 없으면 기존 승인 원본을 재사용하거나 사용자 승인된 제공자만 사용하며, 임시 도형을 완성 원화로 대체하지 않는다.
- 공통: [AI 아트 가져오기 안내](tools/ai_art/README.md)를 따른다. 원본 선택, 시각 검수, 대상 경로 지정 후 import_asset.py를 실행한다. 기존 파일 덮어쓰기는 해당 교체가 승인된 경우만 --replace로 명시한다. 소품 분리, 아틀라스 정렬, 충돌 및 가림 처리, 실제 씬 연결은 별도 수행한다. API 키, 유료 API, 외부 제공자 사용은 별도 승인 없이 활성화하지 않는다.
- WebGPT 작업에서는 사용자가 Godot 실행/테스트/프레임 측정을 제외하도록 지시한 경우 정적 검증까지만 한다. Codex 작업에서는 Godot와 관련 테스트가 실제 실행 가능하면 기존 검증 및 Git 규칙을 따른다. 명시적인 사용자 지시가 우선한다.
- 이미지 생성 결과 또는 브라우저 다운로드가 완료되지 않은 경우에는 적용 완료라고 보고하지 않는다. 프로젝트 파일의 존재, 실제 참조 경로와 검수 범위를 보고한다.

## 엔진 교체 및 최적화 기준

- Engine 6.0 등 엔진 교체의 기준은 현재 기본 캠페인에서 실제 활성화되고 실행되는 게임 기능과 밸런스다. 소스에 남아 있다는 이유로 폐기·비활성·실험용 기능을 이식하거나 재활성화하지 않는다. 신규 기능 또는 밸런스 변경은 사용자 별도 승인 없이는 금지한다.
- 각 이식 전에 현재 기본 실행의 설정, 호출 경로, 조건 분기, 맵별 활성화 여부를 확인하고 사용 중 / 비활성 / 폐기 / 실험 / 미확인으로 분류한다. 미확인 기능은 이식하지 않는다. 개발 메뉴와 벤치마크의 특수 실행 경로를 기본 캠페인 동작과 혼동하지 않는다.
- 현재 기준에서 궁수·마법병은 개별 이동 사격을 사용하며 강제 일제사격은 폐기되었다. 마법병의 병력 보호 방벽은 비활성화 상태이고 플레이어 방벽과 구분한다. 방패병은 개별 방어 위치를 결정한다. 기사 투사체 회피와 별도 방패병 우회 전술은 복원하지 않는다. 일반적인 이동 충돌 및 경로 처리는 별도로 유지한다.
- 신규 엔진 테스트는 현재 기본 엔진의 동작을 기준으로 작성한다. 폐기 기능이 실행되지 않는 것도 검증한다. 동일 기능·부하 조건의 비교를 우선하며, 기능·전투 부하가 다른 성능 측정은 명시한다. 기능 동등성과 실제 인게임 검수 전에는 기본 엔진 교체나 구형 코드 삭제를 하지 않는다.

- 강화·진화·아이템·스킬의 이식 여부는 코드의 존재나 조건문만으로 결정하지 않는다. 현재 기본 캠페인에서 실제 획득·장착·활성화 가능한 경로까지 확인한다. 과거 BattleGrowth 카드 진화처럼 테스트에서만 설정되는 기능은 기본 이식에서 제외한다.

## 아이템·유물 폐기 및 재설계 원칙

- 사용자의 2026-12-10 결정에 따라 기존 아이템 18종, 유물 3종, 아이템 유형별 2개/4개 조합 권능, 희귀 병사 보상, 아이템 획득·장착·보상 UI 및 모든 관련 효과를 폐기한다. 구형 엔진과 Engine 6.0 모두에 적용한다.
- 아이템은 횥후 사용자가 직접 정의한 것만 새로 구현한다. 과거 아이템·유물·세트 효과를 복원하거나 이식하지 않는다. 이전 보고서의 아이템/유물 이식 계획보다 본 결정이 우선한다.
- 일반 무기·스킬·플레이어 강화, 병력 등급·편성, 영혼·골드, 전투 클리어 병력 편입과 E 부활은 별개 시스템으로 유지한다.

## AI simplification and parity policy

- Preserve current combat rules, stats, skill conditions and role identity; do not require identical individual movement paths or exact casualty counts. Investigate material combat/quality differences instead of matching historical implementation blindly.
- Do not restore artificial attack target distribution quotas/load penalties, retired campaign mage ward planner/collision, fixed guard groups or forced volleys. Keep player RMB shield and ordinary shield soldiers distinct.
- For simplification of active behavior, compare matched fixtures, crowd quality and performance before adopting it. Exclusive melee approach leases currently reduce severe overlap relative to the tested no-lease variant; keep them until a better measured alternative exists. Earlier restoration reports are historical evidence, not instructions to restore complexity.

## Current campaign rollout priorities (user decision)

- Shields maintain the frontline, face combat targets and use ordinary spacing/terrain. No projectile prediction, reactive projectile-facing or precision rear-ally protection repositioning. Preserve directional shield collision and defense.
- F5 defaults to Engine 6 across all seven ordinary campaign maps. Ordinary combat uses native army and projectile authority. Early authored civilian decisions remain in a bounded script adapter; Lord duel uses native army AI and the existing boss-aware C++ projectile solver with original boss/player damage and phase rules. Never run duplicate troop AI or projectile simulation. --legacy-campaign remains a rollback/debug option. Do not claim full native boss replacement or every debug map migrated.
- Prefer grouped implementation and verification across remaining priorities within the user-requested maximum 30 minute task budget. Move directly to the next coherent task if validation and time allow, without requesting repeated approval. Prioritize actual campaign coverage and playable results over exact AI trajectories. Preserve working specialist behavior; no unchecked forced conversion. Keep final legacy code cleanup after verification.

## Retired passive support aura (user decision supersedes earlier reports)

- Player-centered passive shield, healing and power auras are retired, not postponed. Remove acquisition, equipment, runtime effect, visual and save state from both engines. Never restore or migrate them, even from old reports or tests.
- Preserve priest healing, E resurrection, player right-click shield, shield soldiers, ordinary damage batching and separate explicitly cast temporary support state. Do not reactivate dormant support skills.

## Performance regression tracking

- Record and reproduce material FPS regressions before blindly optimizing AI. Keep report/ENGINE6_PERFORMANCE_TRACKER.md and measured evidence up to date. Compare same map, roster, viewport, cap/VSync, renderer, combat/input and build; distinguish historical user FPS from measured A/B.
- Keep render-frame timings distinct from 60 Hz physics; normalize phase total time by display frames for ranking, and do not add nested CPU/GPU scopes. Preserve actual gameplay and visual quality. Common HUD retains information/skill draw commands between ~60 Hz updates on every map and simulation mode, with immediate semantic state/hover/viewport invalidation. Keep camera/cursor-dependent precision markers, threats, inspection tooltip, world/units/damage effects full-rate in separate layers. Do not use map-name exceptions for optimization; only the specific UI element may need a different cadence.
- Group remaining visual/audio/UI work and verify measurable regressions as features are restored. Do not restore retired content or remove rollback paths before validation. Use at most one rendered benchmark process per task when feasible; the hall harness alternates full-rate and retained HUD in one window.

## Combat HUD design and performance policy

- Use a dark violet / aged brass / pale text palette with true HP, blue mana and spell-specific accents. Never misrepresent actual HP. Keep normal, warning and critical states readable without color alone. Slow warning pulse only, no uncontrolled flash/shake; optional new effects must justify value and measured cost.
- Keep static backdrop, live resources and skill slots separately retained. Resource HP changes/active effects must not trigger whole-slot regeneration; common HUD remains ~60 Hz on all maps, retained skill bases redraw on dim/variant/size changes, FPS readout sampled at 4 Hz. Existing world, precision markers and projectile rendering stay full rate. Preserve current ability inputs, stats, cooldowns and active content; no retired items/relics/aura.
- Continue next with TAB status/upgrade layout, boss visual verification, actual attack/grave/rise feedback and audio; then full scenario stability and rendered stress. Record performance against same-session cached HUD control; active effect performance and small-resolution/manual play remain unverified.

## Common HUD and boss performance policy

- Preserve full-rate precision hit circles, camera/cursor overlays, boss pattern visuals and interpolation. Warning meshes fed by identical discrete combat tick data should not be re-uploaded every rendered frame; keep same authored timings and geometry. Never drop warnings for FPS.
- Common optimization applies to all current and future maps. Only element-level cadence differs. Use report/ENGINE6_COMMON_HUD_BOSS_PROFILE.md for the measured boss checkpoint and limits. Do not attribute varying attack workloads to identical-workload benchmarks. Further work prioritizes render-server/world/boss drawing, then measured specialist bridge costs, plus remaining active visual/audio/UI and stability. TAB uses responsive logical layout, no new progression or retired content.

## Native presentation and feedback policy

- Native snapshot owns live/fall/grave/rise visibility and interpolation. Preserve existing approved sprite cells and exact combat timers; no duplicate legacy grave or AI path while native owns the battle. Restore team rings with two retained batches, do not upload unchanged buffers. Preserve special boss/civilian presentation.
- Combat feedback uses actual resolved HP and guard events, visible/bounded pooled sparks and rate-limited sounds. Low HP warning once at <=20%, rearm above 25%; no loop, no fake HP. Keep empty damage-number canvas retained. No restoration of retired content or unapproved art replacements.
- Record visual/audio limitations and actual phase captures in report/ENGINE6_VISUAL_FEEDBACK_RESTORATION.md. Next prioritize real-play validation of remaining specialist art/animation and sound, repeated-map lifecycle/leak diagnosis, rendered active stress and measured rendering optimization; old engine cleanup last.

## Quiet execution policy

- On Windows use tools/run_quiet.py for builds, Godot tests, benchmarks and suitable console commands. Example: python tools/run_quiet.py --log performance_reports/quiet/build.log build. Test: python tools/run_quiet.py --log performance_reports/quiet/test.log godot -- --script res://tests/engine6_campaign_test.gd -- --engine5-playtest.
- Default Godot tests to headless; permit a GUI with --allow-gui only when rendered verification is needed, preferably at most once per task. Do not lower mandatory validation standards. Report any deferred rendering checks.
- Avoid stealing desktop focus. The runner suppresses child console windows via CREATE_NO_WINDOW and logs output and exit status. The MCP parent shell may still create a window; do not claim complete invisibility without verification. Do not terminate unrelated processes.
- When the user requests concurrent gameplay / DBD mode, use serial lightweight functional checks via `python tools/run_light_checks.py` or `run_quiet.py --low-priority`. No GUI, performance measurements or large stress suites. One build job at most, and no build for script-only changes. Below-normal priority is not a CPU cap.
- On Windows, run_quiet automatically redirects APPDATA to a unique ignored `performance_reports/test_user_data/` directory for project test scripts and low-priority Godot runs. The log records the resulting user:// path. Use this path for test screenshots and JSON instead of live AppData. Do not run direct persistent hotkey/profile fixtures against real user data. The light-check suite verifies distinct test directories, explicit completion markers, error-free exits and unchanged hashes/mtime of the three real config files. Keep production save paths unchanged. Use same-directory temporary replacement for persistent configs; never remove the previous save to recover a failed write.

## Git 버전 관리

- 사용자 요청에 따른 작업 단위가 완료되면 관련 테스트를 실행하고 통과한 변경 사항을 Git Commit으로 저장한다. 작업 중 작은 수정마다 커밋하지 않는다.
- 작업 시작 전에 git status --short로 기존 변경 및 스테이징 상태를 확인한다. 기존 사용자 작업과 무관한 변경 사항은 보존하며, 현재 작업의 파일 또는 변경 부분만 명시적으로 스테이징한다. git add .를 무조건 실행하지 않는다.
- 커밋 메시지는 변경 목적을 명확히 설명한다. 이번 변경으로 새로 발생하거나 악화된 실패가 있거나, 변경한 기능을 검증하지 못하면 커밋을 보류하고 사유를 보고한다.
- 수정 전 기준 커밋에서 같은 실패가 재현되고 변경 기능의 관련 테스트를 통과했다면 커밋할 수 있다. 이 경우 기준 커밋, 기존 실패, 통과한 테스트를 기록한다.
- 임시 파일, 캐시, 빌드 결과물, 중복 이미지 백업과 전송용 파일은 커밋하지 않는다. 실제 적용되는 게임 에셋과 필요한 Godot 메타데이터는 포함한다.
- 완료 보고에 커밋 ID, 변경 내용 및 테스트 결과를 포함한다.
- 사용자가 요청한 코드 수정 작업이 완료되면 변경 목적과 상세 작업 내용, 검증 결과를 기록한 Git Commit을 생성하고 원격 브랜치에 일반 Git Push까지 수행한다. 별도 Push 요청을 반복해서 받을 필요는 없다. 강제 Push나 파괴적 Git 명령은 별도 승인 없이 사용하지 않는다.
- WebGPT에서 사용자의 지시로 Godot 실행 검증을 제외한 경우, 가능한 정적 검사와 네이티브 빌드 검증을 수행하고 미실행 검증 및 알려진 문제를 커밋 본문에 기록한다. 사용자가 개발 체크포인트 저장을 요청한 경우에는 정적 검사를 통과한 변경을 저장할 수 있으나 검증된 릴리스로 보고하지 않는다.
- 커밋을 위해 이미 분석한 전체 코드를 불필요하게 다시 읽지 않는다. git status, git diff --stat 및 필요한 부분의 diff를 우선 활용한다.

## Engine 6 content scalability and performance gate (2026-12-11)

- New maps, units and objects are data-first. Register terrain, cover, depth/occlusion descriptors, roster roles, sprite/animation resources and projectile kinds with the existing common systems. Reuse Engine 6 native simulation, spatial index, retained presentation, shared HUD, player/shield packets and projectile buffers wherever the feature exists. Do not add a map-name FPS workaround or duplicate a common feature. A new map/role that cannot enter the native/common path must be explicitly documented and tested, not silently routed to legacy.
- Map creation: use the existing stage lifecycle, terrain index and ownership/transition pipeline; static props cache descriptors/geometry, dynamic transforms invalidate only affected descriptors. Preserve exact depth order, contact masks, fade and visibility. No per-frame texture/image reads, global scene-tree scans or per-object process callbacks for static scenery.
- Unit creation: reuse native roles and batched snapshots, atlas/pose presentation, broad-phase queries, pooled effects and shared AI scheduling. A genuinely new role must register its simulation, presentation, recruitment and fallback explicitly; no duplicate simulation or per-unit script tick for ordinary native combat. Preserve existing attack/AI rules and visual fidelity; do not revive retired features.
- Effect/projectile creation: use existing solver and interpolated buffers, capacity growth and active-count limits; retain immutable geometry and update changing data only. Use bounded pooling, spatial culling and ordered batches; do not cap gameplay projectiles or skip warnings for FPS. Shader invariant work belongs in vertex/uniform preparation if exact visual behavior is preserved.
- Performance acceptance: reference machine RTX 3060 Ti, GL Compatibility, 2560x1440, uncapped and VSync off; 800 FPS (1.25 ms average) is an engineering target for both boss phases and ordinary maps, not a guarantee independent of load/hardware. Never reduce faster maps to hide gaps. Measure current authored load and stress, active combat/input, worst tails, draw calls, CPU/GPU and 60 Hz physics separately. Record roster, peak bullets, renderer, cap, build, seed, warmup, duration and P99; use repeated matched A/B before asserting speedup. No sampled legacy AI ticks on native scenarios.
- Each new content change must add or extend a functional fixture and rendered performance fixture (all existing maps plus the new map, both boss phases where relevant). Compare against a matched baseline with tools/check_engine6_performance.py; a >5% mean frame-time or >10% P99 regression requires investigation, not a lower-quality workaround. Existing sub-800 maps are tracked debt, not grounds to conceal regressions; use --require-target only for an explicit final target gate. A missing/new scenario needs a baseline or documented review; never silently pass it. Keep evidence in report and use tools/run_quiet.py with isolated user data. Report skipped tests and limitations honestly.

- Run the integrated rendered gate with python tools/run_engine6_gate.py --baseline report/engine6_evidence/engine6_duel_buffer.json (or a newer approved matched baseline); --require-target enables the final 800 FPS gate. Every new DevelopmentMapMenu.Location campaign entry must be covered by the fixture; update explicit phase requirements for genuinely new bosses. Debug-only exclusions require documentation. A functional pass does not excuse a failed performance gate. Forest traveler-only native depth stream uses the shared retained PlayerPacket; ordinary troop depth ordering retains fallback until the generic depth owner is verified.

## Storage and asset lifecycle policy (2026-12-11)
- Keep output directories ignored by Godot and Git; preserve original art, exact masks, save data and Git history. Archive older generated runs with a reversible manifest outside the project, never silently delete unique evidence. Use tools/audit_project_storage.py (read-only default); prune only verified excluded regenerable import caches with Godot closed. Check every new external PCK using --check-pack; no report/test/design/source-art leakage. Keep one current verified release and documented rollback.
- Audit RAM/VRAM separately from source and export bytes; PNG to WebP is not an FPS guarantee. Lossless and exact pixel masks remain default; GPU compression, dimensions, mipmaps, audio codecs, lazy loading and release policies require matched visual/function/memory checks. No global quality reduction or blind unused-code deletion. Refactor runtime ownership incrementally after dependency and regression validation. See report/ENGINE6_STORAGE_OPTIMIZATION_PLAN.md for unified priorities.

- Stage-specific large textures must be owned by the stage instance, not inherited script constants. Load at stage setup (not draw/physics hot loops); keep collision geometry after exact mask conversion and release unused mask texture refs. Confirm repeated transitions with ResourceLoader.has_cached and rendering memory monitors, plus transition latency. Dynamic load paths must remain in release PCK; audit exact source paths/UIDs and test same-basename assets separately. See ENGINE6_RESOURCE_LIFECYCLE.md.

## Explicit concurrent gameplay session rule
- If the user activates gameplay development mode, keep it active across subsequent work requests until the user explicitly says gameplay ended or requests normal mode. Do not infer mode change from elapsed time. In this mode: code/read-only text analysis, serial short headless functional checks via --low-priority, no GUI/rendered screenshots, FPS/CPU/GPU/VRAM benchmarks, exports, cache bulk cleanup or large stress checks. Avoid native builds unless truly necessary and user permits; no build for script-only changes. Record deferred checks, never claim new performance numbers from concurrent runs. This policy does not authorize background work or auto-start jobs after the chat turn.

- Before changing export exclusions, run python tools/audit_resource_dependencies.py --check-export; inspect dynamic/authoring/native references and retain unresolved resources until verified. Runtime legacy diagnostic catalog now lives under battlefield/diagnostics; standalone tools/benchmarks are export-excluded but remain usable in the source project. Static closure is a conservative preflight, not a substitute for packaged smoke and rendered parity.

- Session checkpoint 2026-12-11 21:07 KST: user explicitly ended DBD gameplay; normal development mode is restored. Rendered validation, memory and export checks may run again, serially through quiet/isolated runners. Keep the concurrent gameplay rule for future explicit activations.


- Fixed workload diagnostic: python tools/run_engine6_fixed_trace.py --output performance_reports/quiet/<new-dir> --both-orders (normal mode only). Require complete per-tick trace matches, samples and telemetry before comparing visits. Do not substitute fixed render-cost FPS for active gate. Preserve authored gameplay RNG; seed independent boss streams only in fixtures. Resident render atlas is owned across adjacent civilian stages only; release on reset or noncivilian entry, rebuild only at stage setup. See ENGINE6_FIXED_TRACE_AND_ATLAS.md.


## Operation-first development policy (user-approved)
- Supersedes routine rendered FPS checks even in normal mode: default to fixed-input operation counts, exact output parity and short serial low-priority headless tests. Do not add game/process detection, CPU/GPU timing-based acceptance, background jobs or routine rendered tests. Actual resource competition cannot be eliminated; keep work bounded. Existing concurrent gameplay restrictions still apply when explicitly active.
- Run python tools/run_engine6_operations.py --output performance_reports/quiet/<new-dir> for covered changes; compare two runs and canonical baseline. Counters are opt-in fixture-owned, default null; do not equate counts to FPS or sum unlike work units. Acknowledge added costs/cache preparation and require explicit reviewed baseline changes. Headless command counts are not GPU draw calls. Preserve visual/gameplay parity and shared systems. New rendered candidates remain pending until consolidated user-approved rendered verification; 800 FPS remains final target. See report/ENGINE6_OPERATION_PROFILER.md.

- For covered shield rendering changes also run python tools/run_engine6_render_commands.py --output performance_reports/quiet/<new-dir>. Logical command/queue request counts and ordered argument parity are not actual renderer draws or pixel proof. Review baseline changes explicitly. Keep native and script reference formulas aligned; native command recording still pending.

- Whole authored-map operation regression: python tools/run_engine6_map_operations.py --output performance_reports/quiet/<new-dir>. Use independent forward/reverse fixed 240-tick traces; compare each map to its reviewed baseline, never unlike maps as timing-equivalent. Civilian budget flags only enabled in fixtures. Sampled reference command counts and boss bullet buffers are not GPU draws or exhaustive state proof. See ENGINE6_MAP_OPERATION_BASELINE.md.

- For native shield or scripted projectile changes run python tools/run_engine6_native_operations.py --output performance_reports/quiet/<new-dir>. Native trace sink shares the production emitter; collision counters default off and count only advance. Native and script command parity does not certify pixels. Preserve original contact order and stable wall indices. See report/ENGINE6_NATIVE_OPERATION_PROFILER.md.

- BulletSimulation wall eligibility uses ordered per-tick lazy category lists by default; retain original wall indices/team policy/HP contact resolution. Preserve old native baseline and compare new filter costs separately. Current native operation gate baseline is engine6_native_wall_filter_baseline.json. See report/ENGINE6_WALL_FILTER_OPTIMIZATION.md.

- BulletSimulation grid defaults to touched-cell clearing; preserve ordered body insertion and query traversal. Keep previous occupancy until next rebuild even after clear/direct ticks; explicit diagnostic mode switch resets grid. Current native gate baseline engine6_native_touched_grid_baseline.json; preserve older baselines and review new bookkeeping counts. See report/ENGINE6_TOUCHED_GRID_OPTIMIZATION.md.

- BulletSimulation sparse traversal defaults on; 64-bit team/row masks rebuilt with grid, inclusive ascending column enumeration, original body order. Current native gate baseline engine6_native_sparse_grid_baseline.json; preserve previous baselines. See report/ENGINE6_SPARSE_GRID_OPTIMIZATION.md.

- For route/footprint changes run python tools/run_engine6_route_details.py --output performance_reports/quiet/<new-dir>. Keep separate exact detail baseline and previous native baseline. Extended grid threshold is workload heuristic; preserve order, live wall endpoints and cache invalidation. See report/ENGINE6_ROUTE_DETAIL_OPTIMIZATION.md.

- FormationCover defaults to prepared native footprint edges. Register immutable closed footprints only via add_footprint so lengths/axes remain aligned. Current route-detail gate baseline engine6_prepared_edges_baseline.json; exact repetition counters are diagnostic, not a result cache. See report/ENGINE6_PREPARED_EDGES_OPTIMIZATION.md.

- Deterministic escape/movement budgets and fair movement FIFO remain diagnostic candidates (default false). Keep 512-slot fixture setting; fair admission did not improve native last completion and increased waits/checks. Read movement allowance on route-clock change, not post-native clock equality. See report/ENGINE6_ROUTE_FAIRNESS_CALIBRATION.md.

- 2026-12-12 KST: user explicitly ended gameplay and authorized FPS verification; normal development mode. Use operation counts as diagnostic evidence, not sufficient acceptance for runtime optimization. When permitted, require repeated matched elapsed-time and appropriate rendered parity before activation. Extended sweep grid and prepared footprint edges now default OFF (measured slower); preserve wall scope reuse and native wall/touched/sparse optimizations. Corrected route-clock movement accounting; current common map/native/detail baseline engine6_post_operation_baseline.json, prior baselines retained. See report/ENGINE6_POST_OPERATION_REVIEW.md.

- Shield impact shared fill/AA rim mesh path enabled for validated Godot ed1daf0bf GL Compatibility only; fallback native polygon otherwise. Preserve ordered blending and revalidate after engine update. Reference operation trace stays polygon semantics; engine6_shield_mesh_commands.gd measures mesh submission. See report/ENGINE6_SHIELD_MESH_OPTIMIZATION.md.

- Village depth layout reuse, native static occlusion resolve and compact pose key are diagnostic candidates, default OFF after rendered A/B. Candidate metadata lazy, clear on stage changes. Preserve current ordering, four-sample alpha and dynamic fallback. See report/ENGINE6_VILLAGE_PREPARE_REVIEW.md. Avoid repeating rejected micro-optimizations without new evidence.

- VillageActorPacket enabled: stage-owned native Node2D preparation, snapshot once per physics epoch with live render-time hit flash, original callbacks/order. Invalidate before physics and explicit out-of-tick mirror mutations; release packet before stage nodes. Fixed authored roster; recreate owner on future spawn/reorder. Legacy actor layout/compact diagnostic paths remain off. See report/ENGINE6_VILLAGE_ACTOR_PACKET.md.

- Static settled-prop skip, empty village background retention and ordered atlas run meshes remain diagnostic defaults OFF. Matched FPS not consistently improved; mesh pixel mismatch max1 and unchanged draw calls. Preserve existing atlas/static runs and native actor packet. See report/ENGINE6_STATIC_PROP_REVIEW.md.

- Historical session: user explicitly reactivated DBD/concurrent gameplay mode on 2026-12-12 KST. Explicitly released on 2026-12-12 11:55 KST; normal development mode restored, native build and rendered verification authorized. The following restrictions apply only during a future active session. No live FPS, GPU/CPU/VRAM polling, game/process detection, GUI, native build, stress, export or bulk cleanup during this session. Prefer offline existing evidence and small serial operation/functional checks only when relevant. Do not infer release from elapsed time. No background work.
- Single current roadmap: report/ENGINE6_ACTIVE_ROADMAP.md supersedes repeated pending lists in historical reports. Completed RAM/VRAM ownership, storage/dependency cleanup, transition isolation and partial modularization are not standalone repeated tasks; revisit only a concrete problem. P0 variance isolation then common evidenced renderer/presentation bottlenecks, scaling, all-map target, release, new content. Offline audit tool groups actual saved trace arrays, not just hashes; workload mismatch remains gate failure, not a measured regression. No runtime claim from offline evidence.

- Shared deployment: preserve authored portals, safe landing search and timing. Actual selected source/landing now drive short local exit FX across native import; verify visual quality after DBD release. Preparation/deployment/pre-import/native/post-clear performance must be measured separately; active retained owners currently require native host. Do not enable old rejected peaceful cache or weaken collision. See report/ENGINE6_PORTAL_ENTRY_PHASE.md and active roadmap. DBD mode remains active.

- User rejected linked exit fissures; removed them globally. Hall Engine6 uses stage-local physical portal march (shared planner, far-to-near lane reservations, stable class order, pending includes marchers). Only enable for other maps after terrain/capacity/ownership checks. No legacy/boss concurrent march. Unsupported layout uses original safe landing; blocked final mouth may wait. Hall initial native state deliberately changed; preserve historical baselines pending scoped migration. Inline forest reuses accepted stable buckets. See report/ENGINE6_PORTAL_MARCH.md. DBD mode remains active.

- User now rejects precombat muster/parking. Native per-wave release candidate in source: explicit pending state, stable IDs, near-mouth proposals, accepted-prefix acknowledgement, existing class AI same tick. Old DLL unchanged; Hall opt-in with capability checks only, default still verified march. Before activation prove no permanent mouth stall/early-victory deadlock, rebuild and test after explicit DBD release. Do not revive linked fissures or legacy parallel AI. See report/ENGINE6_LIVE_PORTAL_RELEASE.md.

- Immediate portal congestion checkpoint: bounded .08s blocked retries, .45s stalled near-mouth local idle ally yield, 3s post-clear blocked reserve carry (never while enemies alive). Preserve hidden living reserves through existing transfer, exclude from victory gather only in explicit reserve exception. No distant spawn, forced formation, or attack cancellation. New source uncompiled, default old march unchanged. Required new native and opt-in real Hall route gates after explicit DBD release. See report/ENGINE6_PORTAL_CONGESTION.md.

- User re-tested and rejected still-active Hall muster. Normal Hall now uses temporary stage-long shared campaign role script compatibility path, no forced march or duplicate army engine. Enemy moves on actual boundary tick; default route103/103 and dev Hall56/56. Other ordinary maps retain previous native ownership. Current native DLL unchanged (DBD mode), FPS/parity not verified. Replace this temporary owner with validated immediate-release native default after explicit release, then extend boundary rule to other maps. Historical muster flag only for old evidence. See report/ENGINE6_HALL_IMMEDIATE_DEFAULT.md.

- Hall immediate-combat performance regression: script compatibility bypasses native AI/unit/world packets, common HUD remains retained. Exact mouth broadphase and empty-scenery occlusion omission applied; work80/80, Hall56/56, route103/103. No FPS claim. Highest priority after explicit DBD release is verified native immediate-release activation, not repeated script microvariants or restoring muster. See report/ENGINE6_HALL_COMPATIBILITY_PERFORMANCE.md.

- 2026-12-12: explicit DBD release, normal development mode restored. Hall uses native immediate release by default; earlier temporary compatibility/muster default and DBD restriction checkpoints above are historical. See report/ENGINE6_HALL_NATIVE_RESTORATION.md for current evidence. Reuse the common native portal API for future maps only after authored geometry/ownership/terminal-state validation; do not automatically enable it in boss deployment.

- 2026-12-12 common immediate entry: native shared per-wave release now default for all six ordinary campaign maps; boss specialist unchanged. Post-clear reserve carry uses 3s continuous blockage or 8s absolute deadline; never while enemies remain. Strict default129/129, F10 active218/218, full rendered1385/1385; performance comparison gate still fails (seven workload mismatches and forest P99 +10.2%), so no release acceptance. Normal play FPS cap remains user-selectable; never force a cap for uncapped benchmarks. See report/ENGINE6_COMMON_IMMEDIATE_ENTRY_AND_NOISE.md.

- 2026-12-12 unit FX parity: native common presentation must retain authored human cleric gold beam/3s overhead ring and undead jade priest cast/6s ring, actual sockets, mage charge, heal completion, iron status, stun/slow marks. Native setup requires campaign_support_visual ABI; integrated gate runs real rendered unit FX fixture and refuses headless-only/failed/missing results. No removed ward/volley/aura restoration. Full visual parity remains open; do not trade visual effects for FPS. See report/ENGINE6_NATIVE_UNIT_FX_RESTORATION.md.

- 2026-12-12 explicit user retirement overrides all older Iron Will restore instructions: knight passive Iron Will deleted in native/script/UI/audio. NEVER revive it. Whirl/thrust/pursuit dash remain. Native presentation revision2 required; event slot20 unused, duel reserved slot must be zero. Restored giant walk/sweep, dash ghosts, fall/rise, HP bars and mage decorative art. FX rendered80/80, strict owners7/7, campaign662/662. Underlay retention candidate OFF pending cross-map tail validation. No release while performance comparison fails. See report/ENGINE6_TROOP_PARITY_AND_KNIGHT_RETIREMENT.md.

- Current 2026-12-12: actual shield protected marks and HP loss danger outline restored in C++, presentation ABI3 mandatory. FX rendered246/246, native owner7/7, campaign662/662. Arc cache, boss tick plan, forced/adaptive prepared poses remain diagnostic OFF (scope improvement not enough; pixel/tail issues). No Iron Will, no removed support aura/ward restoration, no baseline rewrite. See report/ENGINE6_VISUAL_PARITY_AND_RENDER_EXPERIMENTS.md.

- 2026-12-12 user-directed measurement-first policy: use independent fixed-work gate (headless low priority), explicit report/engine6_evidence/engine6_work_cost_reference_v1.json. See report/ENGINE6_DETERMINISTIC_WORK_COST.md. Exact 8-map traces/counters under bounded contention and repeat. Production route defaults unchanged. Use operation deltas, cycles and long CPU time windows; never certify FPS from counts or convert cycles to ms. Preserve strict owner, rendered FX257+ and FPS release gates; --work-reference optional integrated preflight. No historical rebaseline.

- 2026-12-12 fixed-work optimization: compact BulletField capacity and stage-local SceneryCandidateIndex defaults ON after exact fixed-work/visual and targeted matched rendering. Rect triangle batches and lazy ring writes OFF (measured CPU/tail tradeoffs). Work reference v1 unchanged; preflight passes. Rendered FX314+, compact437+ required in integrated gate, strict owners7/7. Full FPS gate fails19, no release/rebaseline. See report/ENGINE6_FIXED_WORK_RENDER_OPTIMIZATION.md.

- Current accepted work ceiling additionally: report/engine6_evidence/engine6_work_cost_accepted_wall_rows_v1.json; old v1/row-span files retained. Wall row masks and sprite lookup reuse ON after exact state tests; separate aux work ceiling guards sprite lookup and wall candidates+index construction/read proxy. Local gate includes WALL_ROW_TEST167+ and auxiliary comparison. E resurrection/auto-victory changes are proposal only; do not apply without user instruction. See report/ENGINE6_WALL_ROWS_AND_SPRITE_LOOKUP.md and ENGINE6_RESURRECTION_DESIGN_REVIEW.md.

- 2026-12-12 approved implementation supersedes prior resurrection proposal-only note: E radius360, cast-origin fixed, full HP/unlimited in radius/30s, short 1.1s jade range indicator, zero-target no cooldown. Forest/entrance/village automatic victory recruitment through common settle after native handoff. Native ABI4 required. Keep priests and boss terminal behavior unchanged. Shield quadratic term reuse default ON; exact fixed work/aux reference unchanged. New local gate includes range23+, recruitment84+, shield81+ and shield reuse verification. No GPU/FPS certification. See report/ENGINE6_LOCAL_RAISE_AND_AUTO_VICTORY.md.

- 2026-12-12 approved probabilistic victory recruitment supersedes prior all-defeated-enemy recruitment rule: forest first5 guaranteed, per-role bounded stochastic quotas (skeleton40/ranged35/shield35/mage25/cleric20/knight15/giant15), first unowned role min1, one opportunity per eligible defeated corpse, session/stage seed, no cap, shared history. Victory-only; keep existing ally restoration/E and native ownership. F10 full historical dev workload retained; F5 real growth reduced. Local gate includes quota test36152+ and route/village90 checks. See report/ENGINE6_PROBABILISTIC_RECRUITMENT.md.

- 2026-12-12 user-approved independent recruitment supersedes bounded quota rounding: per eligible corpse independent role-rate roll; forest5 and first previously unowned role min1 remain explicit exceptions. Consume successes/failures once. Run-local absolute rate override hook (-1 base; 100 all eligible) only, no items/artifacts implemented. Victory HUD actual gained/eligible and rate; Army tab effective probabilities. Local gate probability42417+, actual HUD96+, 100% override100+; fixed-work references unchanged. See report/ENGINE6_INDEPENDENT_RECRUITMENT.md.

- 2026-12-12 latest approved recruitment policy supersedes all class-specific rate lists: one common RECRUIT_CHANCE=40 for all eligible current/future roles, independent rolls, existing forest5 and first unowned role guarantees, one common override and Army tab probability. Do not introduce class-specific probabilities; elite rarity via authored enemy frequency. Eligibility remains separate. Local gate42547+ probability,99+ normal route,100+ override, fixed work unchanged. See report/ENGINE6_COMMON_RECRUITMENT.md.

- 2026-12-12 latest user-approved prototype: new run-local item growth replaces live TAB upgrade tree. New player/run_items.gd and ui/upgrades/run_exchange.gd; no old artifact/synergy revival, no AI imagery until user approves functional prototype. Normal F5 reward at entrance/gate/hall/boss, shop after village A/hall, same current map overlay for now, 3 choices/4 stock, next rank only, one-shot grants, shared SoulEconomy. Keep common40% recruitment and crown100% effect. Read-only status, old profile/upgrade code diagnostic only. F10 unchanged fixed-work route. Full local gate includes progression295+, ownership137+, recruitment101/102+. See report/ENGINE6_ITEM_PROGRESSION_PROTOTYPE.md.

- 2026-12-12 UI polish approved: temporary hand-authored SVG item icons, no AI generation. Combat diagnosis only: Village A actual 12s targetless skeleton at isolated96px director cell; nearby hostile ExternalHit control confirms no response with real terrain despite clear body-to-body path. Do NOT patch combat until user approves plan. Next: common bounded local target fallback, safe graph anchors/subcell portals, timed no-progress recovery; preserve C++ ownership and terrain, no all-pairs scans. See report/ENGINE6_CIVILIAN_IDLE_AND_ITEM_UI_REVIEW.md.

- 2026-12-12 approved common C++ director recovery now live: 96px orphan-cell safe anchors and actual-radius local attachment; independent local target search only for missing/stalled orders, valid recent hostile priority, bounded no-progress replans. Keep terrain and role actions, never GDScript fallback. 45/45 focused plus 22/22 natural Village A, 512-body mixed and dense repeated tests. Full local gate19 groups passes, historical fixture --historical-director-fixture compares original unchanged accepted references; normal default new behavior repeated separately (310x2), no rebaseline. See report/ENGINE6_DIRECTOR_RECOVERY.md.

- 2026-12-12 latest user-approved shop policy supersedes Village A/periodic shops: ONLY after clearing immediate predecessor of a boss. Current Hall only, common _next_village_is_boss predicate. Optional violet G portal, direct boss exit never forces shop. Reusable peaceful spatial Control room pauses source; merchant always + 1-2 fixed random guests (librarian one next-tier purchase, gambler30 one-shot confirmation). No combat owner or art changes. Full local gate19 groups passes, owner153+, progression410, old/new work unchanged. See report/ENGINE6_PREBOSS_DIMENSIONAL_EXCHANGE.md.

- 2026-12-12 user requested VSync default ON, applied to new/missing/reset settings; explicit saved OFF remains honored, default cap120 unchanged. Exit visuals and VSync-off noise reduction are planning only. No GPU stress or FPS benchmarking in routine work. See report/ENGINE6_EXIT_VISUAL_AND_FRAME_PACING_PLAN.md.

- 2026-12-12 latest user-approved exit policy: normal forward rectangle and preboss exchange circle share 0.25s automatic dwell, G not required for portal entry; keep pending reward first, no shop before Hall. Gold forward/crown boss, violet rune portal, bounded geometry cache. VSync default ON only, existing FPS cap120 and explicit settings retained; auto/state caps deferred. Full local gate20 groups passes, progression418+, stage exit108+, old/new work unchanged. No GPU/FPS test. See report/ENGINE6_AUTO_PORTAL_VISUAL.md.

- 2026-12-12 approved AI floor artwork for soul exchange portal only: imported transparent soul_exchange_floor.webp, one textured underlay draw, gentle opacity pulse and exact dwell arc. Keep radius72, automatic .25s, preboss-only and normal/boss exit behavior. Full headless gate20 groups passed (stage_exit120+), work unchanged; GPU appearance unverified. See report/ENGINE6_SOUL_EXCHANGE_ART.md.

- 2026-12-12 latest user directive: interactive Practice must expose actual campaign gameplay features, including reward/item progression and preboss-only exchange portal. Do not exclude Practice just because it is a development map. Explicit fixed_work_fixture=true is reserved for measurement fixtures; map_operation_profile uses it and ordinary menu does not. Practice27/27, local gate21 groups passed, fixed work unchanged. See report/ENGINE6_PRACTICE_EXCHANGE.md.

- Latest user-approved portal art: compact independent gold forward rift and violet quarter-view exchange sprite, no background repaint or new collision structures. Hall centers (1380,480)/(1380,720), actual elliptical footprints, .25s dwell, preboss-only and Practice parity retained. Remove old tall debug exit. Full local gate22 groups passed (owner171, zone185, progression423, walk13), old/current work unchanged. See report/ENGINE6_DUAL_RIFT_PORTALS.md.

- Latest approved portal lifecycle: same compact authored position visible in preparation/combat as dim closed ground marker; clear -> 0.8s opening -> open -> 0.25s dwell. Gate readiness, reward-first, boss-predecessor-only shop, Practice parity retained. Ground/energy layer animation, bounded analytic wisps, no collision objects. Full local gate23 groups passes (portal animation73, owner171), native fixed-work unchanged; no GPU visual/performance claim. See report/ENGINE6_RIFT_ANIMATION.md.

- Latest portal idle v2: closed/opening text never drawn; open/entry near labels only. 48-frame/16fps baked loop per existing portal, fixed ground, animated source flow, projected rune tracks, ribbons/12 motes/wave; no shared canvas shader or new geometry/collisions. Keep existing .8s open/.25s dwell, positions and Practice parity. Full local gate23 groups passed (portal animation389), native work unchanged; GPU visual/cost not verified. See report/ENGINE6_PORTAL_IDLE_V2.md.

- Latest approved exit design: normal forward is bounded natural passage (up to110x100), Hall right carpet edge (1490,430,110,100); no gold portal, no debug outline. Shop only immediate preboss: generated compact upright dimensional door + closed floor seal, fixed (1380,720), radius56/vertical24.64, 120-frame60fps interior-only vortex. No background/collision changes; .8s activation/.25s dwell, closed/opening no labels, Practice parity. Local gate23 passes, old/current work unchanged; GPU visuals unverified. See report/ENGINE6_DIMENSIONAL_DOOR_AND_PASSAGES.md.

- Latest user-approved sizing: common forward max110x260 with smaller authored terrain bounds preserved; Hall right-edge Rect2(1490,350,110,260), three chevron rows, no debug border. Dimensional door 1.2x at same anchor, radius67.2, exact matching scaled seal/vortex. Same unlock/dwell and Practice rules. Full local gate23 passed (zone245, progression432, walk25, owner171), native work unchanged. See report/ENGINE6_TALL_PASSAGE_AND_LARGER_DOOR.md.

- User-approved F10 interactive Practice numeric 4 grants actual beam/circles/speed I-IV and tracking, selects weapon2. Shell family replaced, unrelated items and wallet preserved, no RNG reroll; blocked in normal campaign (including retry flag), menus and measurement fixtures. New Practice resets normally; normal transitions carry. Gate24 groups passed, shortcut86/86, native work unchanged. See report/ENGINE6_PRACTICE_MAX_WEAPON.md.

- Latest user-approved deployment: default .12s first/.10s wave/.05s blocked retry/.15s native idle yield; native-compatible mouth radius and rejected-proposal clearance; no muster or new collision loopholes. Native enemy-zero reserve wait capped at .5s subject to existing raise safety; retain every reserve and single handoff. Old timing explicitly frozen only for reference comparison/diagnostics. Fast339, portal safety309, full local gate26 passed. Actual Hall62 releases55 at5s, probes35->73; real max-beam enemy-zero to clear30 ticks. See report/ENGINE6_FAST_DEPLOYMENT_AND_VICTORY.md.

- Latest user-approved exit readability: selective ac3a36a visual restoration, gold .20 fill, strong dark-backed corner/right boundary and repeating solid chevrons, outlined near-only text, open heraldic crossed swords/crown/elite/chest from real destination. Common cap130x500; Hall(1490,290,110,500), door unchanged and separate. Closed/opening no text. Full local gate26 passes (owner177, zone313, lifecycle576, progression432, walk25), fixed work unchanged; actual GPU visual/cost unverified. See report/ENGINE6_CLEAR_EXIT_EMBLEMS.md.

- Latest user directive overrides prior exit heraldry: no destination emblems or additional room designs. Normal forward mint #79e5b5, boss red #ff6666; same tint across region, border, arrows, text; existing purple dimensional exchange unchanged. Elite combat and treasure rooms are retired, including legacy branch/chest/reward runtime code; never restore or plan them without explicit user request. Keep normal rewards/shop. Full local gate26 passes (zone322, progression445, owner177, lifecycle576, walk25); fixed work unchanged, GPU visual unverified. See report/ENGINE6_COLOR_EXITS_AND_RETIRED_ROOMS.md.

- Latest user-approved TAB status: single read-only dashboard, no tabs/scroll/click actions, three columns + seven-role army row, highest-grade book per family, separate items/relics, actual vitals/weapon and native HP + reserve counts, cached icon/style and snapshot only. Active renderer status_dashboard.gd, legacy inactive tree not restored. Full local gate27 passes (dashboard536, icon255), extra HUD82/status60, fixed work unchanged. Actual GPU readability unverified. See report/ENGINE6_STATUS_DASHBOARD.md.

- User directive 2026-12-13: Space Collapse (ninth boss pattern) is retired, not a diagnostic option. Keep exactly the original eight spells in both phases and all Practice/retry routes. Never restore the ninth spell, its CLI activation, dash-immunity bypass, or its dedicated assets unless explicitly requested. Shared projectile-track diagnostics remain independent. See report/ENGINE6_SPACE_COLLAPSE_RETIRED.md.
