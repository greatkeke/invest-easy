import SwiftUI
import InvestEasyCore

struct BaseURLEditorView: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                TextField("http://192.168.1.10:8000", text: $text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            } header: {
                Text("API Base URL")
            } footer: {
                Text("填写服务器地址（例如 http://192.168.1.10:8000），应用会自动拼接 /api 路径。修改服务器后需要重新登录。")
            }

            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button("保存") {
                    if session.updateBaseURL(text) {
                        dismiss()
                    } else {
                        errorMessage = session.lastError ?? "地址无效"
                    }
                }
            }

            Section {
                Text("当前：\(session.baseURLString)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("服务器设置")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") {
                    dismiss()
                }
            }
        }
        .onAppear {
            text = session.baseURLString
        }
    }
}
