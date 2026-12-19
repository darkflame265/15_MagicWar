# MagicWar 개발 지침

이 파일은 항상 적용되는 규칙만 담는다. 최신 사용자 지시가 우선한다.
- 답변과 작업 결과는 한국어로 간결하게 작성한다. 긴 작업 요약·도구 원문을 채팅에 출력하지 않는다.
- 시작 시 git status --short로 필요한 범위만 확인하고, 현재 작업 관련 코드만 읽는다. 진행 중인 Codex/사용자 변경과 스테이징을 보호한다.
- GAME_RULES.md는 게임 설계·폐기 기능 변경 때만, WORK_STATE.md는 미완료 작업을 이어갈 때만 확인한다. report/는 필요한 주제만 검색한다. 과거 지침 원본은 report/AGENTS_ARCHIVE_20261213.md에 보존되지만 현재 지시가 아니다. 전체 기록을 매번 읽거나 다시 요약하지 않는다.

## 1. 작업 완결성
- 계획 요청은 조사·계획까지만, 적용 요청은 실제 파일 수정과 필요한 검사·배포까지 수행한다. 이미 승인된 계획은 반복 승인받지 않는다.
- 사용자 요청의 신속한 적용을 우선한다. 관련 코드만 수정하고 작업 규모에 맞는 최소 기술 검증을 수행한다. 같은 분석·빌드·검사를 불필요하게 반복하지 않는다.
- 코드 적용, 기술 검증, 실제 플레이 검수 상태를 구분해 보고한다. 단순 수정은 파일 반영과 문법·참조 확인으로 적용 완료를 보고할 수 있다. C++는 소스 수정, DLL 빌드, 검증, 실제 배포, 로드 확인을 구분한다. 미완료/실패는 명시한다.
- WORK_STATE.md는 이어서 처리해야 할 실질적인 미완료 작업이나 중요한 차단 요인이 있을 때만 해당 항목을 짧게 갱신한다. GAME_RULES.md는 장기 유지할 중요한 설계 결정만 기록한다. report/는 중요한 기술 분석·성능 분석 또는 사용자 요청 시에만 작성한다. 단순 변경마다 문서·신규 테스트·장문 보고서를 만들지 않는다. 결과는 변경 사항, 적용 여부, 남은 검증/주의 사항 중심으로 간결하게 보고한다. 백그라운드 진행을 약속하지 않는다.

### 사용량과 인수인계
- 관련 심볼·호출부를 먼저 검색해 필요한 구간만 읽는다. 대형 파일, 전체 diff·로그, 과거 대화·보고서는 필요한 이유가 있을 때만 확장한다. 승인된 계획을 다시 설명하지 않는다. 서브 에이전트는 사용자가 요청한 경우만 사용한다.
- 같은 목표는 현재 대화에서 이어간다. 독립된 목표로 넘어갈 때는 작업 단위로 새 대화를 권장한다. 이전 대화 전체를 복사하지 않는다. 실제로 넘길 미완료 항목은 WORK_STATE.md에 목표, 다음 행동, 관련 경로, 검증·차단 사항만 교체한다.
- 현재 브랜치와 기준 커밋을 확인한다. 보호용 로컬 체크포인트가 포함된 브랜치는 통째로 배포하지 않는다. 공유 변경과 무관한 작업은 검증된 main 기준으로 분리해 푸시한다.

## 2. 엔진과 공통 시스템
- Godot 4.7.2 Engine 6.0 C++가 일반 캠페인의 AI·전투·충돌·투사체·네이티브 유닛 표현을 소유한다. 보스는 기존 보스 대응 C++ 투사체 경로, 민간인은 기존 제한된 전문 행동 어댑터 유지. 임의 GDScript/구형 엔진 대체, 중복 AI/시뮬레이션 금지. 네이티브 초기화 실패를 숨기지 않는다.
- F5와 5 Practice는 동일 정식 시나리오다. 시작 데이터/저장 격리/명시적 테스트 단축키만 다르다. battlefield/campaign_route.gd와 battlefield/diagnostics/practice_start.gd의 공통 경로를 사용한다. 맵별 기능·최적화 분기 금지. 신규 공통 기능은 실제 양쪽 경로를 확인한다.
- 승인된 현재 기능·밸런스·시각 품질을 보존한다. 폐기 기능, 거부된 최적화, 진단 전용 기능을 임의 복원하지 않는다. 게임 설계 변경은 사용자 승인 범위만.
- 신규 콘텐츠는 기존 공간 격자·충돌·버퍼·보간·렌더 배치·HUD·스테이지 생명주기를 재사용한다. 별도 프레임별 전수 탐색/노드 생성/텍스처 읽기 금지. 기존 게임 품질을 낮추거나 발사체를 누락해 FPS를 올리지 않는다.

## 2-1. Performance and scalability contract
- For AI performance/debug work, prefer `python tools/ai_workbench.py status/plan/history/simulate/verify` as documented in ai_workspace/README.md and RULES.md. Use measured tool metrics and curated evidence before repeating experiments. Headless fixed ticks are not FPS; GUI requires existing explicit permission. Quick selection never replaces required full validation. Keep all pinned references and user work intact.
- Follow PERFORMANCE_CONTRACT.md and tools/engine6_content_contract.json. Run python tools/check_engine6_content_contract.py when adding stages/roles or changing common engine/render paths. Missing registrations or fixtures block completion.
- Reuse verified shared spatial grids, rendering, state caches, buffers and AA batching. Batch only after checking order, blend, pixels and actual CPU/GPU costs. Select by capabilities and workload, never map names. Distinguish fixed work, real rendering and memory tests.
- The 083d0de 30-second checkpoint is descriptive, not a matched trace. Keep it immutable; current-map mean FPS floor 500, next target 650. Fail comparable mean frame-time regressions >5% or P99 >10%. Require affected performance checks within the execution permissions above; do not infer causality from unmatched live FPS.

## 3. 실행·검증 범위
- Check the machine-local execution mode with `python tools/ai_workbench.py play-mode status`.  기본: tools/run_quiet.py --low-priority, 순차 headless, 격리된 테스트 저장 경로, 빌드 1 job. 실제 사용자 저장·다른 앱·에디터를 조작/종료하지 않는다. 무창 실행, 자동 GUI/무제한 FPS/스트레스 금지.
- When the user indicates DBD/concurrent play, activate AI Workbench play-mode on; only deactivate on explicit user notice. Permit short low-priority headless checks only. No GUI, benchmarks, builds, heavy stress, exports or cache cleanup. Never bypass the quiet runner's Dummy audio or concurrent guard. Concurrent timing is not acceptance evidence.
- 선택 QA는 `python tools/run_light_checks.py --list`로 이름 확인 후 필요한 것만 지정한다. 예시 `python tools/run_light_checks.py contact raise`. 무인자 전체 실행 금지. `--all`은 기존 경량 11종에 한정한다. 전체 게이트와 구분한다.
- 같은 소스·빌드·옵션에서 통과한 결과는 재사용하고, 관련 C++ 변경은 가능한 한 한 번에 배포한다. 성공 시 요약만 읽고 실패 시 해당 로그의 첫 오류와 관련 구간만 확인한다. 기존 실패와 같다는 근거가 있으면 차단 범위를 기록하고 무관한 수정을 피한다.
- LEVEL 1 (기본: 수치·병력·배치·UI 위치/색상 등 단순 수정): 관련 코드 수정, 변경된 문법·참조·명백한 영향 범위 확인만 수행한다. 자동 전투, 전체 맵 회귀, 신규 테스트 작성, 별도 문서 작성, 반복 실행은 기본 생략한다. 실제 플레이 테스트는 사용자가 담당한다.
- LEVEL 2 (스킬·공격 패턴·유닛 AI·아이템 등 기능 변경): 관련 코드 수정과 직접 영향 범위의 짧은 기술 검사만 수행한다. 보통 연출 1~2종, 스킬·아이템 1~3종, 개별 AI 2~4종을 기준으로 영향 범위에 맞춰 가감한다. 내부 단언 개수로 자르지 않는다. 기존 테스트를 우선 재사용한다. 전체 맵 검사나 신규 테스트는 구체적인 필요성이 있을 때만 수행한다.
- LEVEL 3 (C++·공통 엔진·충돌·공통 AI·성능/렌더 기반 구조 변경): 필요한 빌드·DLL 배포·로드 확인과 영향 범위에 맞는 기술 검증을 수행한다. 공통 기능 변경은 F5/5 경로를 확인하고, 엔진 소유권에 영향이 있으면 엄격 소유권 검사를 수행한다. 전체 게이트는 핵심 기반 변경, 실제 회귀 위험, 출시 또는 사용자 요청 시에만 수행한다.
- 실제 플레이, 재미, 밸런스, 타격감, 그래픽·연출 체감은 사용자가 검수한다. 요청 없는 자동 전투·성능 측정·광범위한 회귀·중복 검사는 하지 않는다. 다만 명백한 실행 오류나 데이터 손상 위험, 필요한 네이티브 배포 검증을 생략하지 않는다. 사용자 요청 시 검증 범위를 확대한다.
- 엄격 소유권 검사: `python tools/run_light_checks.py owner` (7맵, 오류/실패 0). 연습 맵 선택은 `development_map_menu`. 명시적 진단 우회 금지.
- 핵심 기반 변경으로 광범위한 회귀 위험이 있는 경우에만 tools/run_engine6_local_gate.py를 새 출력 폴더로 실행한다. 실패를 숨기거나 검사를 약화/재기준화하지 않는다. 기존 실패와 신규 실패를 구분한다.
- 성능 변경은 비교가 필요한 경우 동일 입력·맵·병력·렌더 설정에서 고정 작업량/출력을 비교한다. 작업량은 FPS가 아니다. 실제 시각·FPS 검수는 사용자 요청/허용 시 격리된 제한 실행으로 수행하거나 사용자가 직접 확인한다. 시각 변경은 코드 적용 후 사용자 검수 대기 상태를 명시한다. 정식 출시에는 통합 게이트와 렌더/FPS 검증이 필요하다.
- 실행 불가 시 이유와 실제로 확인한 범위를 보고하고 안정된 기존 실행을 보존한다.

## 4. 네이티브 배포
- C++ 수정 후 python tools/deploy_native.py를 사용한다. 소스 해시 확인, 캐시 후보 빌드, 관련 로드 검사, 백업, DLL 교체, 배포본 로드 확인을 통합한다. 도구의 검증/잠금/원본 변경 검사 우회 금지. 5번 맵 선택창에서 실제 로드 빌드 ID를 확인하고 불일치 시 사용자가 재시작한다.
- 배포 실패/파일 잠금 시 기존 DLL 유지. 사용자 에디터를 자동 종료하지 않는다. Hot Reload 지원 여부는 실제 검증 전 단정하지 않는다. 소스와 로드된 DLL 불일치 및 진단용 플래그만 활성화된 상태를 완료로 보고하지 않는다.
- 필요한 기술 검사가 실패한 기능은 안전한 기본 활성화를 보류한다. 시각 효과의 체감 검수는 사용자에게 맡기되, 렌더 오류가 확인되거나 기술적으로 안전하지 않으면 기본 활성화를 보류한다. 역사적 진단·롤백은 명시적 옵션으로만 유지한다.

## 5. 아트·저장·Git
- 신규 맵 제작·기존 맵 배치 수정 전 `art/map_layout_guide.md`를 읽는다. 신규는 전체, 기존은 변경 영역과 영향 동선·사선·가림만 검토한다. 원정 배치 변경은 실행 허용 범위에서 `python -B tools/map_audit.py <맵키>`로 확인한다. 의도된 예외는 이유와 대체 경로를 기록하고 승인된 다른 맵은 일괄 수정하지 않는다.
- 모든 AI 아트 작업은 채팅 기억이 아니라 저장소의 승인 원화와 가이드를 기준으로 한다. 생성 전 tools/ai_art/art_job.py prepare로 실제 참조 PNG·해시·작업 지시를 준비하고 생성기의 실제 참조 첨부 수락을 확인한다. 경로/텍스트/열람만으로 첨부 완료를 간주하지 않는다. 플레이어의 기존 외형 변경은 별도 승인 없이는 금지하며 art/units/player/animation_guide.md의 독립 프레임 규격을 따른다. inspect 비교판을 실제로 열어 외형·붓질·명암·시점·스케일·투명도·피벗을 검수하고, 참조 전달과 시각 검수의 실제 근거를 기록한 approve 결과로만 import_asset.py --review를 사용한다. 기술 검사는 스타일 승인과 별개다. 참조 전달 불가/품질 미달/원본 미수신이면 기존 에셋 유지 및 차단 보고. 단순 워프/복제는 신규 원화가 아니다.
- 유닛/환경 아트 작업 시에만 art/style_guide.md, art/unit_proportion_guide.md, art/environment_style_guide.md 중 관련 문서를 읽는다. 기존 승인 이미지 참조, 공통 리소스 경로, 무손실 WebP, 실제 접지·충돌·가림·UID/임포트 보존. 도구와 권한은 실제 확인하고 무단 유료 API 사용 금지. tools/ai_art/README.md 활용.
- 맵은 공통 BattleStage.background_obstacles와 FormationCover, 스테이지 소유 리소스, 기존 가림/깊이 경로 사용. 저장/원본/고유 증거 삭제 금지. export 변경은 의존성 검사와 패키지 검증.
- 작업 규모에 맞는 필수 기술 확인을 마친 변경만 관련 부분을 명시적으로 커밋하고 정상 Push한다. 사용자 플레이 검수 대기는 기술 실패로 간주하지 않되 출시 검증과 구분한다. 공유 변경이 섞였거나 필수 검사가 실패/누락된 경우 보류 이유를 보고한다. git add . / 강제 Push / 파괴적 명령 금지. 임시 파일·캐시·테스트 출력 제외. 현재 프로젝트가 추적하는 배포 DLL은 안전하게 검증된 경우에만 별도 반영한다.
- After each applied and technically verified task, make a scoped commit and normal push before reporting completion. For accumulated shared changes explicitly authorized for cleanup, preserve a verified checkpoint first; never reset, discard, or force-push. Report commit hash, push result, and remaining dirty files.
