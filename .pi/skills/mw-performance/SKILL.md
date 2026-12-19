---
name: mw-performance
description: AI 성능 디버깅·오류 로그 및 검사 후보 탐색용.
---

저장소 루트 기준. `python -B tools/mw.py check <관련 파일들>`은 AI Workbench plan의 후보만 보여준다. 실제 성능 검사는 AGENTS.md와 AI Workbench의 실행 모드·허가·증거 재사용 규칙을 따른다. 실험 전에 history에서 기존 결과를 확인한다.

`python -B tools/mw.py log <로그>`는 처음 5개 진단 후보와 마지막 2행의 위치를 표시한다. 종료 코드와 필수 성공 표식은 별도로 확인한다. 오류는 원본의 해당 줄 근처를 읽는다. 후보 0건, 정적 캐시, 고정 작업량은 각각 성공, 실제 로드, FPS를 증명하지 않는다.
