import SwiftUI
import InvestEasyCore

struct RootView: View {
    @Environment(AppSession.self) private var session

    var body: some View {
        Group {
            switch session.state {
            case .loading:
                VStack(spacing: 12) {
                    ProgressView()
                    Text("正在恢复会话…")
                        .foregroundStyle(.secondary)
                }
            case .unauthenticated:
                LoginView()
            case .authenticated:
                MainTabView()
            }
        }
        .animation(.default, value: session.state)
    }
}

struct MainTabView: View {
    var body: some View {
        TabView {
            NavigationStack {
                HomeView()
            }
            .tabItem {
                Label("首页", systemImage: "house")
            }

            NavigationStack {
                MarketView()
            }
            .tabItem {
                Label("行情", systemImage: "chart.line.uptrend.xyaxis")
            }

            NavigationStack {
                TradeView()
            }
            .tabItem {
                Label("交易", systemImage: "arrow.left.arrow.right")
            }

            NavigationStack {
                NewsView()
            }
            .tabItem {
                Label("新闻", systemImage: "newspaper")
            }

            NavigationStack {
                ReportView()
            }
            .tabItem {
                Label("报告", systemImage: "doc.text.magnifyingglass")
            }

            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label("设置", systemImage: "gearshape")
            }
        }
    }
}
