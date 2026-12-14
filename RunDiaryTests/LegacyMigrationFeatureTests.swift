import ComposableArchitecture
import Foundation
import LegacyMigration
import PersistencesService
import SwiftData
import Testing

@testable import RunDiary

@MainActor
@Suite("기존 기록 전송 화면")
struct LegacyMigrationFeatureTests {
    @Test("전송 중에는 메인에 진입하지 않고 부분 실패는 재시도로 남긴다")
    func partial_failure_keeps_gate() async {
        let expected = MigrationProgress(total: 2)
        let store = makeTestStore()
        await store.send(.onAppear) { $0.route = .migrating }
        await store.receive(\.progressChanged) { $0.progress = expected }
        await store.receive(\.migrationFailed) { $0.migrationError = "확인 실패" }
        await store.send(.onAppear)
        await store.send(.retryMigration) {
            $0.progress = MigrationProgress()
            $0.migrationError = nil
        }
        await store.receive(\.progressChanged) { $0.progress = expected }
        await store.receive(\.migrationFailed) { $0.migrationError = "확인 실패" }
    }

    @Test("서버 인증이 만료되면 메인 대신 로그인으로 돌아간다")
    func expired_session_requests_login() async {
        let store = makeTestStore()
        store.dependencies.legacyMigrationClient.prepare = { throw MigrationError.signedOut }
        await store.send(.onAppear) { $0.route = .migrating }
        await store.receive(\.loginRequired) {
            $0.login.errorMessage = "기존 기록을 전송할 계정으로 다시 로그인해 주세요."
            $0.route = .login
        }
    }

    @Test("기존 기록이 없는 설치는 이후 로컬 기록이 생겨도 이관을 다시 시작하지 않는다")
    func completed_empty_cohort_survives_relaunch() async throws {
        let container = try ModelContainer(
            for: RunningRecordPersistenceModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        func makeSession() -> LegacyMigrationSession {
            LegacyMigrationSession(modelContext: container.mainContext, tokenClient: .testValue, checkpointDirectory: directory)
        }
        let expectedCount = 0
        #expect(try await makeSession().prepare() == expectedCount)
        container.mainContext.insert(makeModel())
        try container.mainContext.save()
        #expect(try await makeSession().prepare() == expectedCount)
    }

    @Test("실패한 전송은 원래 계정으로만 재개하고 검증을 마치면 다음 실행에서 건너뛴다")
    func retry_uses_bound_account_and_finishes_once() async throws {
        let container = try ModelContainer(
            for: RunningRecordPersistenceModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let record = makeModel()
        container.mainContext.insert(record)
        try container.mainContext.save()
        let snapshot = LegacyMigrationSession.snapshot(record)
        let receipt = try ImportReceipt(id: "server-id", recordId: snapshot.id, snapshotJSON: snapshot.json())
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        func makeSession(account: String, failRead: Bool = false) -> LegacyMigrationSession {
            let remote = MigrationRemote(
                account: { _ in MigrationAccount(id: account) },
                put: { _, _, _ in receipt },
                get: { _, _ in
                    if failRead { throw URLError(.networkConnectionLost) }
                    return receipt
                }
            )
            var tokenClient = TokenClient.testValue
            tokenClient.accessToken = { "fixture" }
            return LegacyMigrationSession(
                modelContext: container.mainContext, tokenClient: tokenClient,
                checkpointDirectory: directory, remote: remote
            )
        }
        let expectedCount = 1
        let first = makeSession(account: "a", failRead: true)
        #expect(try await first.prepare() == expectedCount)
        await #expect(throws: URLError.self) { try await first.run { _ in } }
        await #expect(throws: MigrationError.self) { try await makeSession(account: "b").prepare() }
        let resumed = makeSession(account: "a")
        #expect(try await resumed.prepare() == expectedCount)
        #expect(try await resumed.run { _ in }.completed == expectedCount)
        #expect(try await makeSession(account: "a").prepare() == 0)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<RunningRecordPersistenceModel>()) == expectedCount)
    }

    @Test("수동 전송 후 계정을 바꾸면 B로 전송하지 않고 미완료 기록만 A에서 재개한다", arguments: [false, true])
    func manual_transfer_upgrade_preserves_owner(verified: Bool) async throws {
        // Given: 구버전 엔진으로 A의 계정별 장부만 만든다
        let container = try ModelContainer(for: RunningRecordPersistenceModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let record = makeModel()
        let context = container.mainContext
        context.insert(record)
        try context.save()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let snapshot = LegacyMigrationSession.snapshot(record)
        let receipt = try ImportReceipt(id: "fixture", recordId: snapshot.id, snapshotJSON: snapshot.json())
        let uploads = LockIsolated<[String]>([])
        func makeRemote(failRead: Bool = false) -> MigrationRemote {
            MigrationRemote(account: { MigrationAccount(id: $0) }, put: { _, _, token in
                uploads.withValue { $0.append(token) }
                return receipt
            }, get: { _, _ in
                if failRead { throw URLError(.networkConnectionLost) }
                return receipt
            })
        }
        let old = MigrationEngine(directory: directory, environment: AppConfig.baseURL, remote: makeRemote(failRead: !verified))
        func manualTransfer() async throws {
            _ = try await old.run(snapshots: [snapshot], expectedAccountID: "A", token: "A", currentToken: { "A" }) { _ in }
        }
        if verified {
            try await manualTransfer()
            record.memo = "전송 후 로컬 편집"
            try context.save()
        } else {
            await #expect(throws: URLError.self) { try await manualTransfer() }
        }
        uploads.withValue { $0.removeAll() }
        func launch(_ account: String) async throws {
            var token = TokenClient.testValue
            token.accessToken = { account }
            let session = LegacyMigrationSession(modelContext: context, tokenClient: token,
                checkpointDirectory: directory, remote: makeRemote())
            if try await session.prepare() > 0 {
                let result = try await session.run { _ in }
                #expect(result.failures == 0)
            }
        }

        // When: 업데이트 후 B 세션으로 자동 전송 경로를 실행한다
        if verified {
            try await launch("B")
        } else {
            do {
                try await launch("B")
                Issue.record("B 계정의 전송 준비가 차단되어야 함")
            } catch MigrationError.sessionChanged {}
        }
        // Then: B는 쓰지 않고, A도 검증을 끝낸 기록은 다시 쓰지 않는다
        #expect(uploads.value.isEmpty)
        try await launch("A")
        try await launch("B")
        let expectedUploads = verified ? [] : ["A"]
        #expect(uploads.value == expectedUploads)
        if verified { #expect(record.memo == "전송 후 로컬 편집") }
    }

    @Test("SwiftData 원본의 알 수 없는 값과 부분 날씨를 가공 없이 내보낸다")
    func persisted_raw_fields_are_preserved() throws {
        let model = makeModel()
        let container = try ModelContainer(
            for: RunningRecordPersistenceModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        container.mainContext.insert(model)
        try container.mainContext.save()
        let fetched = try #require(
            ModelContext(container).fetch(FetchDescriptor<RunningRecordPersistenceModel>()).first)
        let snapshot = LegacyMigrationSession.snapshot(fetched)
        #expect(snapshot.id == model.id)
        #expect(snapshot.painAreasRawData == model.painAreasRawData)
        #expect(snapshot.memo == model.memo)
        #expect(snapshot.shoes == model.shoes)
        #expect(snapshot.humidity == nil)
        #expect(snapshot.temperature == model.temperature)
        #expect(snapshot.skyConditionRaw == model.skyConditionRaw)
        #expect(snapshot.runningStyleRaw == model.runningStyleRaw)
        #expect(snapshot.difficultyLevelRaw == 99)
        #expect(snapshot.routeData == Data([0, 1, 255]))
        #expect(snapshot.startTime == model.startTime.timeIntervalSince1970)
        #expect(snapshot.endTime == model.endTime.timeIntervalSince1970)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<RunningRecordPersistenceModel>()) == 1)
    }

    private func makeTestStore() -> TestStore<AppFeature.State, AppFeature.Action> {
        TestStore(initialState: AppFeature.State()) {
            AppFeature()
        } withDependencies: {
            $0.tokenClient.hasValidSession = { true }
            $0.legacyMigrationClient.prepare = { 2 }
            $0.legacyMigrationClient.run = { _ in
                MigrationProgress(completed: 1, total: 2, failures: 1, message: "확인 실패")
            }
        }
    }

    private func makeModel() -> RunningRecordPersistenceModel {
        let date = Date(timeIntervalSince1970: 1_700_000_000.123456)
        let model = RunningRecordPersistenceModel(
            distance: 5.32, duration: 1800.5, averagePace: "5′38″",
            averageHeartRate: 145, averageCadence: 170, runningStyleRaw: "unknown",
            memo: String(repeating: "원본 ", count: 1000), shoes: "단종 신발",
            temperature: 18, humidity: nil, windSpeed: 2,
            skyConditionRaw: "legacy", difficultyLevelRaw: 99, routeData: Data([0, 1, 255]),
            startTime: date, endTime: date.addingTimeInterval(1801)
        )
        model.painAreasRawData = "[\"알 수 없는 통증\"]"
        return model
    }
}
