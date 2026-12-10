# 사용자 흐름별 명세

앱 진입 → 주간 기록 탐색 → 일기 작성·수정 또는 설정 → 기존 기록 전송으로 이어진다. 캘린더에서 날짜를 고르면 주간 기록으로 돌아온다.

| Flow | 진입 → 완료 | 기존 자료 |
|---|---|---|
| `session-entry` | 앱 시작 → 세션 판정 또는 로그인 → 주간 기록 | [로그인](../01-login.md) |
| `browse-records` | 주간 허브 → 주·날짜 탐색 또는 캘린더 선택 → 해당 날짜 기록 확인 | [주간 기록](../02-daily-detail.md), [캘린더](../03-calendar.md) |
| `write-diary` | 미작성 운동 또는 기존 일기 선택 → 작성·수정 → 저장 후 기록 확인 | [작성 화면](../04-create-diary.md) |
| `settings` | 주간 허브 → 설정 → 정책 열람 또는 하위 기능 진입 | [설정](../05-settings.md) |
| `legacy-transfer` | 설정의 기록 보내기 → 확인 → 진행·중단·재시도 → 결과 확인 | [전송 명세](../../specs/issue-28/legacy-record-transfer.md), [화면 사례](../../specs/issue-28/ui-screen-flow.md) |

다음 기능 작업부터 영향받는 flow 폴더에 [tech-spec.md](../../templates/tech-spec.md), [test-cases.md](../../templates/test-cases.md), [screens.md](../../templates/screens.md)를 작성한다. 기존 자료는 코드·테스트와 대조한다. 예를 들어 작성 화면의 기존 설명은 7단계이고 현재 구현은 6단계다. 이관한 규칙의 기존 위치에는 새 정본 링크를 남긴다. 전용 일기 상세와 같은 미래 설계는 구현 상태를 명시한다.

화면 간 전달값·복귀 결과는 해당 사용자 목표를 소유한 flow에 기록한다. 공유 데이터 계약은 [module 명세](../../modules/README.md), 이번 변경의 구현 범위는 [작업 plan](../../plans/README.md)에 둔다.
