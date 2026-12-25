import SwiftUI
import InvestEasyCore

struct SearchView: View {
    @Environment(AppSession.self) private var session
    @State private var model = SearchViewModel()

    var body: some View {
        @Bindable var model = model
        List {
            if let errorMessage = model.errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }

            Section {
                HStack {
                    TextField("输入代码或名称，例如 HK.00700 / Tencent", text: $model.query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit {
                            Task { await search() }
                        }
                    Button {
                        Task { await search() }
                    } label: {
                        if model.isLoading {
                            ProgressView()
                        } else {
                            Image(systemName: "magnifyingglass")
                        }
                    }
                    .buttonStyle(.borderless)
                }
            }

            if model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section("最近标的") {
                    if model.recentInstruments.isEmpty {
                        Text("暂无最近标的")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(model.recentInstruments) { instrument in
                            NavigationLink {
                                InstrumentDetailView(code: instrument.code)
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(instrument.name)
                                    Text(instrument.code)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            } else {
                Section("搜索结果") {
                    if model.results.isEmpty && !model.isLoading {
                        Text("没有匹配结果")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(model.results) { result in
                            HStack {
                                NavigationLink {
                                    InstrumentDetailView(code: result.code)
                                } label: {
                                    VStack(alignment: .leading) {
                                        Text(result.name)
                                        Text(result.code)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Button {
                                    Task { await toggle(result.code) }
                                } label: {
                                    Image(systemName: model.watchedCodes.contains(result.code) ? "star.fill" : "star")
                                        .foregroundStyle(.yellow)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("搜索")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.loadRecent(api: session.api)
            if model.requiresLogin {
                session.handleUnauthorized()
            }
        }
    }

    private func search() async {
        await model.search(api: session.api)
        if model.requiresLogin {
            session.handleUnauthorized()
        }
    }

    private func toggle(_ code: String) async {
        _ = await model.toggleWatchlist(code: code, api: session.api)
        if model.requiresLogin {
            session.handleUnauthorized()
        }
    }
}
