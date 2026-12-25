import SwiftUI
import InvestEasyCore

struct LoginView: View {
    @Environment(AppSession.self) private var session

    @State private var isSignUp = false
    @State private var email = ""
    @State private var username = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var infoMessage: String?
    @State private var showServerSettings = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("模式", selection: $isSignUp) {
                        Text("登录").tag(false)
                        Text("注册").tag(true)
                    }
                    .pickerStyle(.segmented)
                }

                Section("账号") {
                    TextField("邮箱", text: $email)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.emailAddress)
                    if isSignUp {
                        TextField("用户名", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    SecureField("密码", text: $password)
                    if isSignUp {
                        SecureField("确认密码", text: $confirmPassword)
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }

                if let infoMessage {
                    Section {
                        Text(infoMessage)
                            .foregroundStyle(.green)
                    }
                }

                Section {
                    Button {
                        Task { await submit() }
                    } label: {
                        HStack {
                            Spacer()
                            if isLoading {
                                ProgressView()
                            } else {
                                Text(isSignUp ? "注册" : "登录")
                            }
                            Spacer()
                        }
                    }
                    .disabled(isLoading || email.isEmpty || password.isEmpty)
                }

                Section {
                    Button("配置 API 地址") {
                        showServerSettings = true
                    }
                    Text("当前 API：\(session.baseURLString)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Invest Easy")
            .sheet(isPresented: $showServerSettings) {
                NavigationStack {
                    BaseURLEditorView()
                }
            }
        }
    }

    private func submit() async {
        errorMessage = nil
        infoMessage = nil
        isLoading = true
        defer { isLoading = false }
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if isSignUp {
                guard password == confirmPassword else {
                    errorMessage = "两次输入的密码不一致"
                    return
                }
                let trimmedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedUsername.isEmpty else {
                    errorMessage = "请输入用户名"
                    return
                }
                _ = try await session.register(email: trimmedEmail, username: trimmedUsername, password: password)
                isSignUp = false
                password = ""
                confirmPassword = ""
                infoMessage = "注册成功，请登录"
            } else {
                try await session.login(email: trimmedEmail, password: password)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
