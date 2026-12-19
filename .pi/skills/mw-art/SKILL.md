---
name: mw-art
description: 원정 맵 환경 배치·접지 시안 일괄 검토용.
---

저장소 루트에서 `python -B tools/mw.py art <맵키 또는 배치 JSON> --collision` 실행. `small.png`로 전체 배치와 분홍색 접지선을 확인하고 문제가 있는 곳은 같은 폴더의 `world.png`에서 원배율로 본다. 선 없는 비교는 `--collision`을 뺀다. 출력은 performance_reports/ai_dev/ 아래 새 폴더에만 남는다.

2600×1440 원정 JSON 정적 합성 전용. 길드의 동적 분리 등 로딩 후 구조와 다를 수 있다. AGENTS.md의 승인 원화 실제 전달·inspect 비교판 검수·approve·import_asset.py --review와 Godot 가림·깊이·실제 화면 검사를 대신하지 않는다. GUI 허가 및 제한을 준수한다.
