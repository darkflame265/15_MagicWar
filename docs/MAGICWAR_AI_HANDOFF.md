# MagicWar 콘텐츠 작업 인수인계

Godot 4.7.2 프로젝트다. Windows에서 작업한다. 먼저 저장소의 AGENTS.md와 현재 요청을 확인하고 `git status --short`, 브랜치, 기준 커밋, `python tools/ai_workbench.py play-mode status`를 점검한다. 직접 사용 방법은 [제작실 매뉴얼](MAGICWAR_EDITOR.md)에 있다.

## 다음 메시지로 사용할 요청 예시

> Godot 4.7.2 MagicWar를 수정하고 있습니다. 첨부한 castle.json에서 warrior를 복제해 elite_guard를 만들고 체력 18로 설정해 주세요. 성문 앞 기존 첫 부대의 unit만 새 ID로 변경하고 위치와 수량은 유지하세요. 다른 구역의 공용 유닛, 네이티브 AI와 저장 형식은 유지하세요. 바뀌는 JSON 항목과 확인할 인원·체력을 알려 주세요. 파일이 부족하면 필요한 함수 이름을 먼저 요청하세요.

## 작업별 최소 자료

| 목적 | 함께 볼 경로 |
|---|---|
| 길드·가도 맵 | 해당 배치 JSON, `battlefield/content/layout.gd`, `battlefield/expedition_prototype.gd` |
| 유닛, 성 방어 병력 | `battlefield/content/castle.json`, `castle.gd`, `battlefield/lord_gate.gd`의 formation과 _spawn_defenders |
| 군단 증원 시간 | castle.json의 balance와 `battlefield/legion_deployment.gd` |
| 제작실 | `addons/magicwar/workbench.gd` UI, `board.gd` 좌표·드래그, `document.gd` 저장·백업, `plugin.gd` 상단 탭 |
| 진행·시작 병력 | `battlefield/campaign_route.gd`, `battlefield/diagnostics/practice_start.gd` |
| 아트 | `art/environment_style_guide.md`, `art/style_guide.md`, `tools/ai_art/README.md` |

## 데이터 계약

- 런타임에서 사용하는 JSON이 제작실의 원본이다. 외부 수정 전 제작실의 미저장 편집을 정리한다. 수정 후 다시 읽고 게임을 재시작한다. 제작실 코드는 Windows 패키지에서 제외한다.
- 크기는 layout.gd의 size_for로 조회한다. 원정은 2600×1440이다. layout.gd의 MAPS에서 매니페스트, 기본 바닥, 기본 아틀라스를 찾는다. floor와 개별 texture는 선택적 `res://art/` 경로다. parts의 순서와 0부터 시작하는 foundation_index를 일치시킨다. source는 텍스처 픽셀, world와 footprint는 월드 좌표 [x,y,w,h]다. 단순 이동은 world와 footprint의 x,y만 같은 양만큼 변경한다. shape는 footprint에 대한 0~1 좌표다. 길드 구형 4개 배치는 expand가 guild_split.json의 14개로 변환한다. originals.json은 기존 맵의 편집 초기값이다. anchor와 terrain은 전용 경로가 처리하며 중복 등록하지 않는다.
- 성의 지형은 castle.json의 layouts, 병력은 formations에 저장한다. 원정은 각 맵 JSON의 squads와 combat을 사용한다. 비어 있거나 비활성화되면 통과한다. 활성 병력은 STANDARD로 실행하고 유닛 HP는 castle.json의 units를 따른다. 성 배율은 적용하지 않는다.
- 배치 등록은 스테이지가 소유한다. FormationCover.add_footprint는 실제 충돌, background_obstacles.register_footprint는 디버그 형상, reveal.add_region은 기존 가림 경로다. 프레임마다 파일을 읽거나 별도 AI, 충돌, 렌더 루프를 만들지 않는다.
- castle.json에서 units는 영문 ID를 키로 삼는다. formations의 각 항목은 unit, x, y, count를 가진다. 새 변형은 기존 역할을 재사용한다. ID 변경 전 모든 참조를 확인한다. 배율은 적의 초기 HP에만 적용한다. 기존 역할별 일반 전투는 Engine 6 C++가 담당한다. 독립 역할, 네이티브 아틀라스, 공격·속도 변경은 일관성 검사와 필요시 DLL 검증이 필요하다.
- 게임 기본 편성은 성문 14명, 안뜰 12명, 알현실 15명이다. 사용자가 편성을 변경했다면 사용자 수치가 우선이다. 기존 회귀 검사 중 일부는 이 기본값을 기대한다. 실패를 숨기거나 기대값을 임의로 수정하지 않는다.
- 새 이미지는 .import 및 UID를 보존한다. 제작실의 .tres 등록은 승인 후 리소스 연결 단계다. 신규 AI 아트 검수나 네이티브 유닛 역할 등록을 대신하지 않는다.

## 검사 선택

데이터만 변경하면 제작실 저장 검사와 해당 맵 연습을 우선한다. 사용자 동시 플레이 여부와 실행 권한을 확인한다. 일반 모드에서 필요한 것만 실행한다.

```powershell
python tools/check_engine6_content_contract.py
python tools/run_quiet.py --low-priority --log performance_reports/expedition_check.log godot --script res://tests/expedition_prototype_test.gd -- --dev-maps
python tools/run_light_checks.py --list
python tools/run_light_checks.py owner
python tools/audit_resource_dependencies.py --check-export
```

공통 소유권 변경 시 owner를 사용한다. export 설정을 바꾸면 실제 패키지 안의 JSON과 리소스도 검사한다. GUI·성능 측정, 빌드 및 배포는 AGENTS.md의 실행 범위를 따른다. 작업 결과에는 소스 반영, 기술 검증, 사용자 플레이 확인, 커밋·푸시 상태를 구분한다.
