# 공통 모듈 명세

| Module | 소유하는 계약 |
|---|---|
| `auth-session` | 세션 판정, 토큰 저장·조회, 인증 실패 |
| `workout-data` | 운동 식별, 요약·상세 데이터, 경로·시계열 누락 |
| `diary-storage` | 일기 식별과 읽기·쓰기, 기존 SwiftData 스토어 호환, [서버 요청 매핑](../api/create-diary-request.md) |
| `legacy-migration` | 계정별 체크포인트, 중단 후 재개, 중복 전송 방지와 완료 판정 |

공유 계약을 추가·변경할 때 해당 이름의 폴더에 [tech-spec.md](../templates/tech-spec.md)와 [test-cases.md](../templates/test-cases.md)를 둔다. 소비하는 [flow](../product/flows/README.md)는 규칙 ID와 문서를 참조한다. 사용자에게 보이는 화면과 동작은 그 flow의 screens.md에서 관리한다.
