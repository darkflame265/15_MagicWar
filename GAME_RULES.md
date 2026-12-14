# MagicWar 현재 게임 설계 제약

현재 사용자 승인 사항을 우선한다. 이 문서는 설계 변경이나 관련 기능 작업 때만 읽는다. 과거 원문은 report/AGENTS_ARCHIVE_20261213.md에 보존한다.

- C++ Engine 6.0, F5/F10 단일 시나리오. 정상 7개 맵. 보스와 민간인의 기존 전문 경로 유지.
- 마법병·궁수는 독립 이동 사격. 폐기: 강제 일제사격, 병력 보호 마법 방벽, 인위적 공격 대상 분배, 고정 경비조, 기사 투사체 회피, 별도 방패병 우회, 플레이어 주변 상시 방어/회복/공격 오라, 기사 Iron Will, 후방 경비병(병과 ID5 예약). 기존 플레이어 RMB 방벽·방패병 방향 방어·사제 회복·E 부활·기사 회전 베기/찌르기/돌진 유지.
- 고정 추격조·현지 대응조 인원 제한·3단계 위협 분류·추격조 표식 폐기. 적군은 개별 거리·시야·현재 교전·직접 피격으로 플레이어 위협을 판단한다. 인지 500px, 근접 우선 250px, 짧은 대상 유지 및 공격 준비 보호. 이탈 시 기존 교전 복귀. 기존 병과 능력치 유지, 궁수/마법병 이동 사격과 조준선 유지. 사제 회복 우선, 즉각 위험 시 회피.
- 기사는 개별 플레이어 위협 대상 전환 제외. 활성 아군이 있으면 아군만 직접 공격하고, 활성 아군이 없고 플레이어가 살아 있으면 직접 추격·공격한다. 아군 부활 시 아군 우선으로 복귀. 기존 공격 패턴과 범위 피해 유지.
- 민간인 기본 HP/공격력 1/1. 비전투 역할은 공격하지 않는다. 마을 A는 미인지 주민에게 경보 전파, 대상이 없으면 위협 회피. 마을 입구는 기존 행동 유지. 부활 후 병과 능력치 사용.
- 영주 보스는 두 페이즈 모두 기존 8패턴. Astral Trinity replaces Crimson sanctuary (ID 4); WALLS remains. Space Collapse(9번째)는 폐기, 복원 금지.
- 마법병 원형 마력탄/최대3기 관통/조준 탄막 5발×3회, .2초, 40도, 10초 쿨타임을 기본 활성화한다. 폐기한 보호 방벽은 복원하지 않는다.
- 승리 편입: 공통 독립 40% 확률, 숲길 첫5 보장 및 처음 보유하는 병과 최소1 예외. 성공/실패 기회 한 번만 소비, 병과별 확률 금지. 실제 적 사망 편입만; 민간인은 약골 스켈레톤, 보스 별도. E 부활: 반경360, 고정 시전 중심, HP 전부, 수 제한 없음, 30초, 대상0이면 쿨타임 없음.
- 기존 아이템18/유물3/세트효과/희귀 병사 보상/구형 TAB 강화 트리는 폐기. 새로운 run-local 아이템 설계 추가 작업은 사용자 지시에 따라 보류. 이미 적용된 기능을 무단 삭제/복원하지 않는다. 상점은 보스 직전 클리어(현재 알현실)만, 선택 진입. 엘리트/보물방 폐기.
- 포탈 아군 즉시 개별 진입·전투, 진형 대기 금지. .12/.10/.05/.15초 공통 release 설정은 현재 코드 확인. 전투 중 병력 소실 금지, 보스 별도 기존 경로. 출구는 민트 일반/빨강 보스, 보스 전 상점 보라. 상징 엠블럼 없음, 자동 .25초 머무름. F10은 동일 보상/상점, 명시적 숫자4 테스트 강화만.
- TAB 단일 읽기 전용 상태창, 탭/스크롤/추가 조작 없음. 실제 HP·병력·최고 등급 마법책. HUD 공통 ~60Hz 유지; 정밀 월드 표시·보스 경고·투사체 보간은 풀레이트. 거짓 HP, 과한 점멸 금지.
- 기본 VSync ON, 저장된 사용자 설정 존중, 기존 FPS cap120. 800FPS 목표는 명시적 성능 검사 기준이지 무조건 보장 아님.
- 아트: art/units/{player,troops,civilians}, 환경 art/environment. 신규 맵 공통 가림 40% 불투명/접근40px/전환.1초/복귀.2초, 실제 충돌 외곽선 및 원래 접지 유지. 관련 가이드 확인.
- 상세 현재 설정은 실제 활성 코드와 관련 report를 확인한다. 과거 수치·진단 설정·폐기 기능을 최신 규칙으로 오인하지 않는다.
- 왕국 병사와 편입된 언데드의 기본 HP·공격력은 병과별로 독립 관리한다. 일괄 50% 환산 금지. 기존 등급별 증가 시점과 전투 중 강화 효과는 유지한다.
- Campaign gate/courtyard/hall: replace ordinary shield infantry with human sword infantry (role 10, undead=false; 8/3/4), HP 12, power 3, speed 180, attack interval 1s, windup .30s. Recruited form is distinct skeleton warrior (role 10, undead=true), HP 6, power 2, same movement/attack timing. Civilians remain weak skeletons (role 6). Keep shield role/assets for historical fixtures, not normal map deployment.
- Mage barrage and priest heal/raise windups show cast sigils only while actual native cast is pending; target marker for priest; keep existing timing, cooldowns and projectiles. Mage barrage locks aim and muzzle 0.25s before first wave, stands still and fires all three waves along the locked rays; normal attacks still track.

- Campaign death: freeze the current battlefield and show the existing HUD defeat notice with [R] restart; no separate defeat screen or progress display. R retries the same stage in its entry preparation zone, including Lord duel. Restore the entry roster and enemy encounter, full player HP/mana and ready cooldowns; retain previously earned loadout and run progression, roll back failed-attempt soul gains and claim slots, and preserve the stage recruitment seed. No extra recruitment or repeat reward farming. F5/F10 share this rule. Explicit diagnostic profiles retain their terminal behavior.

- Archer arrows: attack acquisition range and firing cadence unchanged; launched arrows have no distance/time cap, end on hit, obstacle or battlefield exit. Straight flight; shared wood/steel arrow visual and muted faction feather/trail, small contact feedback. Mage and player projectile rules unchanged.

- Sword infantry (enemy human Warrior and allied undead Warrior): retain normal melee, add separate multi-target charging slash at 90?140px, 0.30s tracking aim advancing at normal speed followed by 0.20s stationary direction-locked warning (0.50s total preparation), locked straight dash at 1000px/s up to 280px, existing sword damage, 0.40s recovery and 4s cooldown from windup start. Stun cancels; terrain/field stops movement; enemy contact does not. Each opposing unit can be struck only once per charge; only enemy warriors may hit the player. No invulnerability; Knight unchanged. Allied warrior uses its existing atlas rows 3/4/5 for windup/charge/recovery, a subtle jade warning and slash, and a jade cooldown ring. BossProxy uses the existing duel hit event. Native phase drives warning and slash visuals.

- Player dash forgiveness: retain 0.18s travel at 1000px/s and 0.50s cooldown from start. Natural completion adds 0.08s damage protection without additional dash movement; hard terrain/field contact interrupts without end grace. A fresh Shift press within 0.10s of cooldown expiry queues its resolved direction once, cleared on focus loss, pause, death, blink or stage/reset. Grazing terrain corners may consume up to 8px lateral correction per dash within the original travel budget and existing collision clearance. F5/F10 and boss projectile protection share the same per-tick protected prefix.

- Unified player projectile hit radius: all seven campaign stages use 3px for hostile projectiles. The native non-projectile radius remains 14px in standard stages and retains the previous 3px policy in the Lord duel; movement/terrain clearance, shield radius, unit radii and boss hazards are unchanged. The existing red/white player hit marker is visible in all campaign stages, using the same interpolated screen transform and retained geometry; Ctrl precision movement remains duel-only.

- 공통 전투 스테이지 진입: 모든 기존 및 신규 전투 맵(F5/F10, 일반/보스, 차원 교환소 경유 포함)은 공통 _activate_area()의 기본 플레이어 전투 상태 초기화를 사용한다. HP/MP 최대치, 모든 플레이어 쿨타임 및 일시적 무적·보호·피격·예약 공격·보조 효과·HUD 상태를 초기화한다. 최대 HP, 편입 병력, 무기·강화·해금·아이템, 소울·보상·진행도는 유지한다. 같은 맵의 일시정지·상태창·교환소 입장·클리어만으로는 회복하지 않는다. 재도전도 같은 초기화 함수를 사용하되 기존 재도전 소울 롤백 규칙은 유지한다. 명시적 과거 진단 프로파일만 상태 계승 예외를 허용한다.

- Priest (Engine 6.0): human healing is a basic action (0.6s windup, 3.6 HP/s, 405px, no post-treatment cooldown); undead grave resurrection has a 1s cooldown after successful revival (0.6s windup unchanged). Both use Emergency Escape on actual damaging contact when ready: 10s cooldown, 180-360px teleport, 0.35s recovery, no post-escape invulnerability. Prefer safe wounded ally rear, then living ally rear, then safe local ground; no escape while stunned, alone, fully shielded, or no valid landing. Reject terrain/footprint/body overlap and immediate enemy proximity; boss adapter also rejects warned/fired hazards. Ordinary native and authored duel damage owners share these rules; do not add per-map overrides. Golden overhead ring denotes escape cooldown, jade denotes undead resurrection when no escape timer is active. Historical diagnostic script solvers remain unchanged.

- 군단 도감: TAB 상태창은 읽기 전용이며 병과별 보유량은 전장 생존 + 예비 병력(전사 제외)이다. 편입 확률은 공통 상단에 한 번 표시하고 병과 카드 클릭 시 아군과 생전 병과의 능력치·스킬·기존 스프라이트를 비교한다. 편입 기록 또는 현재 로스터/적군에서 확인된 병과만 공개하며, 미발견 병과는 잠금 표시한다. 전사·예비 기록은 삭제하지 않는다. 신규 병과는 unit_codex.gd에 등록하고 동일 도감의 8개 단위 페이지를 사용한다. 현재 런 기록만 사용하며 영구 저장이나 전투 변경은 하지 않는다.

- Preparation inspection: all campaign stages including the lord duel (F5/F10 and R retry) begin in the common 250 x 300 entry safe zone. Boss AI and deployment wait until attack or boundary exit; the existing boss opening timers start at combat entry. Automatically show living unit/boss tooltip and ranges immediately on hover only during preparation; clear immediately on target exit, focus loss, menus or combat start. No Alt toggle/hold or saved inspection preference; retain OS Alt+Tab and independent opt-in navigation debug. TAB army codex remains available. New maps use the same entry state, not separate timers.

- Preparation tooltip and army codex share categorized action data in unit_inspection_data.gd: basic attacks/actions, special skills, passive abilities and boss patterns. No HP bar or mixed damage range in these views; show actual action damage, relevant timing and concise effects, with current HP only when wounded. Add new classes to the same shared presentation model and verify against Engine 6.0 combat values. No gameplay tuning changes.
