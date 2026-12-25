import SwiftUI
import InvestEasyCore

struct SettingsView: View {
    @Environment(AppSession.self) private var session
    @State private var showServerEditor = false

    var body: some View {
        List {
            Section("服务器") {
                HStack {
                    Text("API Base URL")
                    Spacer()
                    Text(session.baseURLString)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Button("修改 API 地址") {
                    showServerEditor = true
                }
                Text("应用会自动在地址后拼接 /api 路径。修改服务器会清除当前登录状态。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("账号") {
                if case .authenticated(let user) = session.state {
                    if let user {
                        HStack {
                            Text("邮箱")
                            Spacer()
                            Text(user.email)
                                .foregroundStyle(.secondary)
                        }
                        if let username = user.username, !username.isEmpty {
                            HStack {
                                Text("用户名")
                                Spacer()
                                Text(username)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Button("退出登录", role: .destructive) {
                    session.logout()
                }
            }

            Section("关于") {
                HStack {
                    Text("版本")
                    Spacer()
                    Text("1.0.0 (MVP)")
                        .foregroundStyle(.secondary)
                }
                Text("Invest Easy 原生 iOS 客户端，基于 SwiftUI 与本地 InvestEasyCore 包。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("设置")
        .sheet(isPresented: $showServerEditor) {
            NavigationStack {
                BaseURLEditorView()
            }
        }
    }
}
