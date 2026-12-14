# 앱 진입 필수 마이그레이션

[진입 이관 명세](../product/flows/legacy-transfer/tech-spec.md)의 MIG-01~03을 구현한다. 인증 후 로컬 대상 확인, 기존 PUT·GET 엔진 연결, 전용 화면과 재시도, 설정의 선택 전송 제거가 범위다. 서버 API와 SwiftData 스키마는 유지한다.

MIG-T01~05를 Reducer·파일 상태·UI 테스트로 대조한다. UI 비교 기준은 c6885a6의 설정 수동 전송과 변경 후 자동 전송이며, 양쪽 모두 테스트 fixture를 사용한다.

## 검증 결과

앱·단위 테스트·XCUITest 타깃의 Simulator 대상 build-for-testing이 성공했다. 기존 LegacyMigration 패키지 테스트 9개가 통과했다. 앱 진입·부분 실패·계정 변경·빈 대상 재실행과 UI 자동 진입·재시도 사례를 테스트에 정의했다. 요청한 검증 범위에 따라 시뮬레이터 실행과 Red/Green 녹화는 생략했다. 운영 서버 전송은 검증하지 않았다.
