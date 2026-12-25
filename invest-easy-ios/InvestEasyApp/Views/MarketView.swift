import SwiftUI
import InvestEasyCore

struct MarketView: View {
    @Environment(AppSession.self) private var session
    @State private var model = MarketViewModel()

    var body: some View {
        List {
            if let errorMessage = model.errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }

            if !model.indices.isEmpty {
                Section("指数") {
                    ForEach(model.indices) { index in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(index.name)
                                Text(index.code)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text(Fmt.number(index.price))
                                    .monospacedDigit()
                                Text("\(Fmt.signed(index.change)) (\(index.percent)%)")
                                    .font(.caption)
                                    .foregroundStyle(Fmt.color(for: index.change))
                            }
                        }
                    }
                }
            }

            Section("自选") {
                if model.watchlist.isEmpty {
                    Text("暂无自选，点击右上角搜索添加")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.watchlist) { item in
                        NavigationLink {
                            InstrumentDetailView(code: item.code)
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(item.name)
                                    Text(item.code)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing) {
                                    Text(Fmt.number(item.price))
                                        .monospacedDigit()
                                    if let percent = item.percent {
                                        Text(Fmt.percent(percent))
                                            .font(.caption)
                                            .foregroundStyle(Fmt.color(for: item.change))
                                    }
                                }
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                Task { await remove(code: item.code) }
                            } label: {
                                Label("移除", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("行情")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink {
                    SearchView()
                } label: {
                    Image(systemName: "magnifyingglass")
                }
            }
        }
        .overlay {
            if model.isLoading && model.indices.isEmpty && model.watchlist.isEmpty {
                ProgressView()
            }
        }
        .refreshable {
            await load()
        }
        .task {
            await load()
        }
    }

    private func load() async {
        await model.load(api: session.api)
        if model.requiresLogin {
            session.handleUnauthorized()
        }
    }

    private func remove(code: String) async {
        _ = await model.removeFromWatchlist(code: code, api: session.api)
        if model.requiresLogin {
            session.handleUnauthorized()
        }
    }
}
