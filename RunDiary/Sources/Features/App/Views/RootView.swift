//
//  RootView.swift
//  RunDiary
//
//  Created by 김혜지 on 6/17/26.
//

import ComposableArchitecture
import LegacyMigration
import SwiftUI

/// 앱의 최상위 뷰. `AppFeature.State.Route`에 따라 화면을 분기한다.
struct RootView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var store: StoreOf<AppFeature>

    var body: some View {
        Group {
            switch store.route {
            case .loading:
                ProgressView()

            case .login:
                LoginView(store: store.scope(state: \.login, action: \.login))

            case .migrating:
                migrationView

            case .main:
                DailyDetailView(store: store.scope(state: \.daily, action: \.daily))
            }
        }
        .onAppear { store.send(.onAppear) }
    }

    private var migrationTitle: LocalizedStringKey {
        if store.migrationError != nil { return "전송이 멈췄어요" }
        return store.progress.total > 0 ? "기록을 옮기고 있어요" : "기록을 확인하고 있어요"
    }

    private var migrationView: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(migrationTitle)
                            .font(.largeTitle.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text(store.migrationError ?? "이 기기의 러닝 기록을 내 계정에 저장해요.")
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 0)
                    track
                    Spacer(minLength: 0)

                    Divider()
                    if store.migrationError != nil {
                        Text("기기의 원본 기록은 그대로 보관돼요.")
                            .foregroundStyle(.secondary)
                        Button {
                            store.send(.retryMigration)
                        } label: {
                            Text("다시 시도")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("migration.retry")
                    } else if store.progress.total > 0 {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(store.progress.completed) / \(store.progress.total)개 확인 완료")
                                .font(.title2.weight(.semibold).monospacedDigit())
                            Text("원본은 기기에 남고, 전송이 끝나면 일기가 열려요.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        ProgressView("기존 기록 확인 중")
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 32)
                .padding(.bottom, 26)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .leading)
            }
        }
        .foregroundStyle(Color("blue_700"))
        .tint(Color("blue_700"))
        .background(Color("gray_50").ignoresSafeArea())
    }

    private var track: some View {
        Group {
            if store.migrationError != nil {
                Image("migration-paused").resizable()
            } else if reduceMotion || store.progress.total == 0 {
                Image("migration-still").resizable()
            } else {
                MigrationRunnerView()
            }
        }
        .aspectRatio(522.0 / 360, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

// MARK: - Preview

#Preview {
    RootView(store: Store(initialState: AppFeature.State(route: .migrating)) { AppFeature() })
}
