import ComposableArchitecture
import Foundation
import LegacyMigration
import PersistencesService
import SwiftData

/// One cohort per store installation and environment. Empty IDs denote completion.
private struct LaunchMigrationCheckpoint: Codable {
    var ids: Set<UUID>
    var accountID: String?

    func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

@DependencyClient
struct LegacyMigrationClient {
    var prepare: @MainActor @Sendable () async throws -> Int
    var run:
        @MainActor @Sendable (@escaping @Sendable (MigrationProgress) async -> Void) async throws -> MigrationProgress
}

extension LegacyMigrationClient: DependencyKey {
    static let liveValue = LegacyMigrationClient()
    static let testValue = LegacyMigrationClient()
    static let previewValue = LegacyMigrationClient(
        prepare: { 3 },
        run: { _ in MigrationProgress(completed: 3, total: 3) }
    )

    @MainActor
    static func live(modelContext: ModelContext, tokenClient: TokenClient) -> Self {
        let session = LegacyMigrationSession(modelContext: modelContext, tokenClient: tokenClient)
        return Self(prepare: { try await session.prepare() }, run: { try await session.run(progress: $0) })
    }
}

extension DependencyValues {
    var legacyMigrationClient: LegacyMigrationClient {
        get { self[LegacyMigrationClient.self] }
        set { self[LegacyMigrationClient.self] = newValue }
    }
}

@MainActor
final class LegacyMigrationSession {
    let modelContext: ModelContext
    let tokenClient: TokenClient
    var prepared: (snapshots: [LegacyRecordSnapshot], account: MigrationAccount, token: String, checkpointURL: URL)?
    var engine: MigrationEngine?
    private let checkpointDirectory: URL?
    private let remoteOverride: MigrationRemote?

    init(
        modelContext: ModelContext, tokenClient: TokenClient,
        checkpointDirectory: URL? = nil, remote: MigrationRemote? = nil
    ) {
        self.modelContext = modelContext
        self.tokenClient = tokenClient
        self.checkpointDirectory = checkpointDirectory
        self.remoteOverride = remote
    }

    func prepare() async throws -> Int {
        prepared = nil
        guard let url = URL(string: AppConfig.baseURL),
            url.scheme == "https", url.host != nil,
            url.query == nil, url.fragment == nil,
            url.path.isEmpty || url.path == "/"
        else { throw MigrationError.invalidURL }
        let directory = try checkpointDirectory ?? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ).appendingPathComponent("LegacyMigration", isDirectory: true)
        let checkpointURL = directory.appendingPathComponent("launch-" + ImportReceipt.hash(url.absoluteString) + ".json")
        var checkpoint: LaunchMigrationCheckpoint
        var records: [RunningRecordPersistenceModel]
        if FileManager.default.fileExists(atPath: checkpointURL.path) {
            checkpoint = try JSONDecoder().decode(LaunchMigrationCheckpoint.self, from: Data(contentsOf: checkpointURL))
            guard !checkpoint.ids.isEmpty else { return 0 }
            records = try modelContext.fetch(FetchDescriptor<RunningRecordPersistenceModel>()).filter {
                checkpoint.ids.contains($0.id)
            }
            guard records.count == checkpoint.ids.count else { throw MigrationError.verificationFailed }
        } else {
            records = try modelContext.fetch(FetchDescriptor<RunningRecordPersistenceModel>())
            checkpoint = LaunchMigrationCheckpoint(ids: Set(records.map(\.id)))
        }
        if checkpoint.accountID == nil {
            let history = try MigrationEngine.manualTransferHistory(
                for: checkpoint.ids, directory: directory, environment: url.absoluteString
            )
            checkpoint.accountID = history.owner
            checkpoint.ids.subtract(history.verified)
            try checkpoint.save(to: checkpointURL)
            records.removeAll { history.verified.contains($0.id) }
            guard !records.isEmpty else { return 0 }
        }
        guard let token = tokenClient.accessToken(), !token.isEmpty else { throw MigrationError.signedOut }
        let remote = remoteOverride ?? MigrationRemote.live(baseURL: url)
        let account = try await remote.account(token)
        try Task.checkCancellation()
        guard tokenClient.accessToken() == token else { throw MigrationError.sessionChanged }
        // Another preparation may have bound the cohort while the account lookup was suspended.
        checkpoint = try JSONDecoder().decode(LaunchMigrationCheckpoint.self, from: Data(contentsOf: checkpointURL))
        guard !checkpoint.ids.isEmpty else { return 0 }
        if let owner = checkpoint.accountID, owner != account.id { throw MigrationError.sessionChanged }
        checkpoint.accountID = account.id
        try checkpoint.save(to: checkpointURL)
        let snapshots = records.map(Self.snapshot)
        if engine == nil {
            engine = MigrationEngine(directory: directory, environment: url.absoluteString, remote: remote)
        }
        prepared = (snapshots, account, token, checkpointURL)
        return snapshots.count
    }

    /// 마지막으로 준비한 스냅샷을 전송한다. 준비가 없거나 인증 세션이 달라지면 실패한다.
    /// 엔진이 정상 반환하면 준비 상태를 비우고, 중단된 전송은 체크포인트로 재시도할 수 있다.
    func run(progress: @escaping @Sendable (MigrationProgress) async -> Void) async throws -> MigrationProgress {
        guard let prepared, let engine else { throw MigrationError.sessionChanged }
        let result = try await engine.run(
            snapshots: prepared.snapshots, expectedAccountID: prepared.account.id,
            token: prepared.token, currentToken: tokenClient.accessToken, progress: progress
        )
        guard tokenClient.accessToken() == prepared.token else { throw MigrationError.sessionChanged }
        if result.failures == 0, result.completed == prepared.snapshots.count {
            try LaunchMigrationCheckpoint(ids: [], accountID: prepared.account.id).save(to: prepared.checkpointURL)
        }
        self.prepared = nil
        return result
    }

    /// 영속 필드 30개를 직접 복사한다. UUID·enum raw 값·경로 Data를 재생성하거나 정규화하지 않는다.
    static func snapshot(_ model: RunningRecordPersistenceModel) -> LegacyRecordSnapshot {
        LegacyRecordSnapshot(
            id: model.id,
            date: model.date.timeIntervalSince1970,
            distance: model.distance,
            duration: model.duration,
            averagePace: model.averagePace,
            averageHeartRate: model.averageHeartRate,
            averageCadence: model.averageCadence,
            painAreasRawData: model.painAreasRawData,
            runningStyleRaw: model.runningStyleRaw,
            memo: model.memo,
            shoes: model.shoes,
            temperature: model.temperature,
            humidity: model.humidity,
            windSpeed: model.windSpeed,
            skyConditionRaw: model.skyConditionRaw,
            windLevelRaw: model.windLevelRaw,
            feelsLikeRaw: model.feelsLikeRaw,
            humidityLevelRaw: model.humidityLevelRaw,
            difficultyLevelRaw: model.difficultyLevelRaw,
            routeData: model.routeData,
            activeEnergyBurned: model.activeEnergyBurned,
            runningVerticalOscillation: model.runningVerticalOscillation,
            runningGroundContactTime: model.runningGroundContactTime,
            walkingStepLength: model.walkingStepLength,
            restingHeartRate: model.restingHeartRate,
            runningPower: model.runningPower,
            runningStrideLength: model.runningStrideLength,
            heartRateRecoveryOneMinute: model.heartRateRecoveryOneMinute,
            startTime: model.startTime.timeIntervalSince1970,
            endTime: model.endTime.timeIntervalSince1970
        )
    }
}
