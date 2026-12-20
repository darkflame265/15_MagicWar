# MagicWar 작업 인수인계

같은 작업을 이어갈 때 해당 절만 읽는다. 배포 기준은 원격 main이다. 현재 위치는 `git status -sb`와 `git log -1 --oneline`으로 확인한다. 아래 미결 항목은 자동 착수 지시가 아니다.

## 전투 연출
- c20d961 피격, c5395c6 사망 및 일반 적 영혼 흡수까지 적용. 자이언트와 보스는 제외했다. 대규모 처치 시 영혼 궤적과 공격의 구분, 보상 상한 전후 밝기 및 실제 FPS는 플레이 검수 대기 중이다.
- 변경 지점은 ui/combat/combat_effects.gd, native/campaign_body_pose.hpp, native/campaign_unit_fx.hpp, native/engine7_air_resident.hpp. 관련 검사만 골라 `python tools/run_light_checks.py contact raise`로 확인한다.

## 엔진과 QA
- Performance contract — PERFORMANCE_CONTRACT.md와 tools/engine6_content_contract.json을 따른다. 기존 성능 기준을 보존한다. 실행 제한은 과거 기록 대신 `python tools/ai_workbench.py play-mode status`로 확인한다.
- 로컬 엔진·무기·지형·스테이지 수명 변경은 배포 보류 상태다. report/STABILITY_CHECK_20261217.md의 고정 비교 15건 불일치 원인과 동일 조건 여부를 먼저 확인한다. 장시간 안정성과 실제 성능 검수도 남아 있다.
- c5395c6 이전부터 캠페인·연습 모드 동등성 검사에 추가 맵 관련 실패 26건이 있었다. tests/engine6_campaign_practice_parity_test.gd의 대상과 battlefield/campaign_route.gd의 실제 등록을 대조한다. 7맵 소유권 검사와 별개다.

## 원화와 환경
- 사슬 사냥꾼·연금폭탄사·금익 전쟁악사: `art/units/troops/source/` 정면·앞대각·후면·대표 동작 설계 PNG 12장(런타임 아님). `.design/ai_art/trio_directions.png`·`trio_actions.png` 비교판. 정측면은 시점 저하 또는 앞대각 고착(참조 순서 변경도 실패). 다음은 정측면·뒤대각 실루엣/관절 배치 가이드로 자세부터 고정하고 장비·의상 통일 후 양발 보행·공격 시트 검수. 기존 병종 유지. 사슬 견인·기름 점화·적중 박자 지원, 편입·부활 및 네이티브 검증 미착수.
- 플레이어 이동은 archmage_sail 계열을 사용한다. 이전 glide 원화는 참고용이다. 실기 동작, 사신계 복도와 강림의 시청각 검수가 남았다.
- 제국로 원화는 임시 적용 상태다. art/environment/imperial_road/ART_STATUS.md와 report/IMPERIAL_ROAD_PERFORMANCE_TRIAGE_20261218.md를 필요할 때만 확인한다.

## 새 대화로 넘길 때
전투 연출, 맵 환경, 원화, 엔진 문제처럼 독립된 목표는 대화를 분리한다. 새 대화는 MagicWar 프로젝트에서 시작하고 아래 한 줄의 대괄호만 채운다. 완료된 항목은 지우고 기록을 누적하지 않는다.

> MagicWar에서 [목표]를 이어가자. WORK_STATE.md의 [절]과 [관련 파일]을 확인해. [마지막 검증 또는 차단 사유]를 고려해 [다음 행동]부터 진행해줘.

이전 기록은 [2026-12-18 보관본](report/WORK_STATE_ARCHIVE_20261218.md)에서 검색한다.
