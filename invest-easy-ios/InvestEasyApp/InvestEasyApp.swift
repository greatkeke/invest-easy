import SwiftUI
import InvestEasyCore

@main
@MainActor
struct InvestEasyApp: App {
    @State private var session: AppSession

    init() {
        _session = State(
            initialValue: AppSession(
                tokenStore: KeychainTokenStore(),
                preferences: UserDefaultsKeyValueStore()
            )
        )
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .task {
                    await session.restoreSession()
                }
        }
    }
}
