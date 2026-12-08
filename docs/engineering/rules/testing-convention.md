# Testing Convention

## Framework
Swift Testing (`@Test`, `#expect`) + TCA TestStore

## Strict Rules

1. **한국어 설명**: `@Test` 매크로에 반드시 한국어 설명을 작성한다. (e.g., `@Test("버튼 클릭 시 카운트 증가")`)
2. **`make*` 헬퍼**: `TestStore` 또는 SUT 생성은 반드시 `private` 헬퍼 함수로 캡슐화한다. (e.g., `makeTestStore`)
3. **기대값 상수**: 단언(assertion) 전에 기대값을 상수로 선언한다. (e.g., `let expectedCount = 3`)
4. **TCA 패턴**: Dependency mock은 `withDependencies`를 사용한다.
5. **네이밍**: 함수명은 `trigger_result` snake_case 패턴을 따른다.
6. **Given-When-Then**: 주석으로 구조를 명시한다.

## Template

```swift
@Test("테스트 시나리오 설명(한글)")
func trigger_result() async {
    // Given
    let expectedVal = ...
    let store = makeTestStore(initialState: ...)

    // When
    await store.send(.action) {
        // Then
        $0.property = expectedVal
    }
}

// Helper (private extension)
private extension {FeatureName}Tests {
    func makeTestStore(
        initialState: {FeatureName}.State = .init()
    ) -> TestStore<{FeatureName}.State, {FeatureName}.Action> {
        TestStore(initialState: initialState) {
            {FeatureName}()
        } withDependencies: {
            $0.{dependency} = .mock
        }
    }
}
```

## Dependency Mock 패턴

```swift
// Dependency mock은 withDependencies로 주입
TestStore(initialState: .init()) {
    MyFeature()
} withDependencies: {
    $0.myClient.fetch = { _ in .mock }
}
```

## 작업 흐름

일반 기능 개발은 요구 동작을 정리하고 변경에 맞는 테스트를 추가·수정한다. 기존 테스트를 전체 주석화하지 않는다. 명시적으로 기존 기능의 테스트 재명세를 요청한 경우에만 `feature-respec-tc`와 phases 문서를 적용한다. 작은 변경에 TC 문서나 스냅샷 전체 매트릭스를 강제하지 않는다.

## 스냅샷 테스트 (swift-snapshot-testing)

- UI 화면은 `pointfreeco/swift-snapshot-testing`으로 시각 회귀를 보호한다(`__Snapshots__/` git 추적).
- 케이스는 `docs/specs/issue-{이슈번호}/ui-test-cases.md`(9컬럼 매트릭스)와 1:1 대응.
- **record 1회성 운용**: 신규 케이스만 1회 record 후 즉시 OFF. 코드에 record 상태를 남긴 채 머지 금지(회귀 보호 무력화).
- 고정 파라미터(디바이스 iPhone 15 / ko_KR / DynamicType / 명·암 별도 케이스 / 시간·UUID mock).
