import SwiftUI
import InvestEasyCore

struct ReportView: View {
    @Environment(AppSession.self) private var session
    @State private var model = ReportViewModel()
    @State private var code = ""

    init(initialCode: String = "") {
        _code = State(initialValue: initialCode)
    }

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("股票代码，例如 HK.00700", text: $code)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit {
                            Task { await generate() }
                        }
                    Button("生成") {
                        Task { await generate() }
                    }
                    .disabled(model.isStreaming || code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if model.isStreaming {
                    HStack {
                        ProgressView()
                        Text("正在生成分析报告…")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let errorMessage = model.errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }

            if let summary = model.summary {
                Section("结构化结论") {
                    HStack {
                        Text("是否值得长期投资")
                        Spacer()
                        Text(summary.watch ? "值得关注" : "暂不建议")
                            .foregroundStyle(summary.watch ? Color.red : Color.green)
                            .bold()
                    }
                    infoRow("亮点", summary.advantage)
                    infoRow("风险", summary.risk)
                    infoRow("当前价格", summary.currentPrice.map { Fmt.number($0) } ?? "--")
                    infoRow("建议价格区间", summary.priceRange.isEmpty ? "--" : summary.priceRange.map { Fmt.number($0) }.joined(separator: " ~ "))
                    infoRow("支撑位/阻力位", summary.maxPrice.map { Fmt.number($0) } ?? "--")
                }
            }

            if !model.finalAnswer.isEmpty {
                Section("最终报告") {
                    Text(model.finalAnswer)
                        .textSelection(.enabled)
                }
            }

            if !model.verboseText.isEmpty {
                Section {
                    DisclosureGroup("分析过程与工具调用") {
                        Text(model.verboseText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .navigationTitle("股票报告")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && model.finalAnswer.isEmpty && !model.isStreaming {
                await generate()
            }
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value.isEmpty ? "--" : value)
        }
    }

    private func generate() async {
        await model.generate(code: code, streamer: session.api)
        if model.requiresLogin {
            session.handleUnauthorized()
        }
    }
}
