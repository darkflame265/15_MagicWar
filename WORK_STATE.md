# 현재 작업 상태 (2026-12-13)
최신 미완료 항목만 갱신한다. 과거 기록은 추가하지 않는다.

- 기사/마법병: 통합 DLL b8b41ea3a3cd2182 실제 배포·새 프로세스 로드 확인, 기사 단독 플레이어 추격/피해 probe 통과, 마법병 기본 활성화, F5 177/177·F10 추격40/40. 실제 플레이·탄막 렌더 체감은 사용자 확인 대기.
- 배포 편의: tools/deploy_native.py 구현·실제 교체/로드 성공. F10 빌드 ID 표시 연결. 기존 열린 에디터의 Hot Reload 여부 및 잠금 실패 경로 실기 검증 미완료; 에디터 강제 종료 금지.
- 검증 부채: 과거 Hall/boss1/boss2 고정 작업량 기준 차이, 구형 village_entrance 테스트 오류. 새 실패와 구분, 기준 무단 수정 금지.
- 공유 작업: 다른 미커밋/스테이징 파일 보존. 안전하게 분리 불가능한 커밋/Push는 보류.
- 성문 입구: 8방패/3궁수 적용, F5 177/177·F10 추격40/40·모드 일치93/93·피드백124/124·전용56/56·편입103/103·성장445/445. 자동 정면10.6초/HP5, 후방12.4초/HP3, 측면15초에 적1 생존. 실제 사용자 학습·렌더/사운드 확인 미완료; 기존 변경과 섞인 테스트/문서 때문에 커밋·Push 보류.

- Performance contract (2026-12-15): build b0381468fbfb0f10 deployed; packed specialist mirror and fused duel squad scan. Mirror A/B exact, v5 fixed gate 0 issues. Attack packet/axis candidates rejected, no new gate/hall render improvement. Live 30s 500 FPS 8/8, 650 FPS 6/8 (gate 633.7, hall 636.6); dense1000 83.0 FPS/P99 17.771ms. Lifecycle 46/46. Integrated gate stopped at obsolete gate formation assertions after 5 passed fixtures; no roster or historical baseline change. Next align independently verified current formation fixture, finish integration, stable A/A and residual unit/overlay/RS bottlenecks. See report/ENGINE6_SPECIALIST_MIRROR_AND_GATE_AUDIT_20261215.md.
