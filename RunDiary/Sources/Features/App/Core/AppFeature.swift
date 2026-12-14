//
//  AppFeature.swift
//  RunDiary
//
//  Created by 김혜지 on 6/17/26.
//

import ComposableArchitecture
import Foundation
import LegacyMigration

/// 앱 진입점 라우팅을 담당하는 루트 리듀서.
@Reducer
struct AppFeature {
    // MARK: - State

    @ObservableState
    struct State: Equatable {
        enum Route: Equatable {
            case loading
            case login
            case migrating
            case main
        }

        var route: Route = .loading
        var progress = MigrationProgress()
        var migrationError: String?
        var login = LoginFeature.State()
        var daily = DailyDetailFeature.State()
    }

    // MARK: - Action

    enum Action {
        case onAppear
        case retryMigration
        case progressChanged(MigrationProgress)
        case migrationFinished
        case migrationFailed(String)
        case loginRequired
        case login(LoginFeature.Action)
        case daily(DailyDetailFeature.Action)
    }

    // MARK: - Dependency

    @Dependency(\.tokenClient) var tokenClient

    @Dependency(\.legacyMigrationClient) var migration

    // MARK: - Reducer

    var body: some Reducer<State, Action> {
        Scope(state: \.login, action: \.login) {
            LoginFeature()
        }

        Scope(state: \.daily, action: \.daily) {
            DailyDetailFeature()
        }

        Reduce { state, action in
            switch action {
            case .onAppear:
                guard state.route == .loading else { return .none }
                guard tokenClient.hasValidSession() else {
                    state.route = .login
                    return .none
                }
                return startMigration(&state)

            case .login(.delegate(.signedIn)):
                guard state.route == .login else { return .none }
                return startMigration(&state)

            case .retryMigration:
                guard state.route == .migrating, state.migrationError != nil else { return .none }
                return startMigration(&state)

            case .progressChanged(let progress):
                state.progress = progress
                return .none

            case .migrationFinished:
                state.route = .main
                return .none

            case .migrationFailed(let message):
                state.migrationError = message
                return .none

            case .loginRequired:
                state.login = LoginFeature.State(errorMessage: "기존 기록을 전송할 계정으로 다시 로그인해 주세요.")
                state.route = .login
                return .none

            case .login, .daily:
                return .none
            }
        }
    }

    private func startMigration(_ state: inout State) -> Effect<Action> {
        state.route = .migrating
        state.progress = MigrationProgress()
        state.migrationError = nil
        return .run { send in
            do {
                let count = try await migration.prepare()
                if count > 0 {
                    await send(.progressChanged(MigrationProgress(total: count)))
                    let result = try await migration.run { progress in
                        await send(.progressChanged(progress))
                    }
                    guard result.failures == 0, result.completed == count else {
                        await send(.migrationFailed(result.message ?? MigrationError.verificationFailed.localizedDescription))
                        return
                    }
                }
                await send(.migrationFinished)
            } catch MigrationError.signedOut {
                await send(.loginRequired)
            } catch MigrationError.sessionChanged {
                await send(.loginRequired)
            } catch {
                await send(.migrationFailed(error.localizedDescription))
            }
        }
    }
}
