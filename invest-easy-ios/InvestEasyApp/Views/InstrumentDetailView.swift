import SwiftUI
import InvestEasyCore

struct InstrumentDetailView: View {
    let code: String

    @Environment(AppSession.self) private var session
    @State private var model = InstrumentDetailViewModel()

    var body: some View {
        List {
            if let errorMessage = model.errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }

            Section {
                if let snapshot = model.snapshot {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(snapshot.name.isEmpty ? code : snapshot.name)
                            .font(.headline)
                        Text(code)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(Fmt.number(snapshot.lastPrice))
                                .font(.largeTitle.bold())
                                .monospacedDigit()
                            Text("\(Fmt.signed(snapshot.priceChange)) (\(Fmt.percent(snapshot.priceChangePercent)))")
                                .foregroundStyle(Fmt.color(for: snapshot.priceChange))
                        }
                    }
                    .padding(.vertical, 4)
                } else if model.isLoading {
                    HStack {
                        ProgressView()
                        Text("加载中…")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("暂无行情数据")
                        .foregroundStyle(.secondary)
                }
            }

            if let snapshot = model.snapshot {
                Section("快照") {
                    statRow("今开", Fmt.number(snapshot.openPrice))
                    statRow("最高", Fmt.number(snapshot.highPrice))
                    statRow("最低", Fmt.number(snapshot.lowPrice))
                    statRow("昨收", Fmt.number(snapshot.prevClosePrice))
                    statRow("成交量", Fmt.number(snapshot.volume))
                    statRow("成交额", Fmt.number(snapshot.turnover))
                    statRow("市盈率", Fmt.number(snapshot.peRatio))
                    statRow("市净率", Fmt.number(snapshot.pbRatio))
                    if let lotSize = snapshot.lotSize {
                        statRow("每手", Fmt.number(lotSize))
                    }
                }
            }

            if let instrument = model.instrument {
                Section("标的资料") {
                    statRow("名称", instrument.name)
                    statRow("代码", instrument.code)
                    statRow("市场", instrument.market ?? "--")
                    statRow("币种", instrument.ccy ?? "--")
                    statRow("类型", instrument.stockType ?? "--")
                    statRow("交易所", instrument.exchangeType ?? "--")
                    if let listingDate = instrument.listingDate {
                        statRow("上市日期", String(listingDate.prefix(10)))
                    }
                }
            }

            Section("分时") {
                PriceLineChart(values: model.rtData.map(\.curPrice))
                if let last = model.rtData.last {
                    HStack {
                        Text("最新 \(Fmt.number(last.curPrice))")
                        Spacer()
                        Text("均价 \(Fmt.number(last.avgPrice))")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(last.timeLabel)
                            .foregroundStyle(.secondary)
                    }
                    .font(.caption)
                }
            }

            Section("操作") {
                Button {
                    Task { await toggleWatchlist() }
                } label: {
                    Label(model.isWatched ? "移出自选" : "加入自选", systemImage: model.isWatched ? "star.slash" : "star")
                }

                NavigationLink {
                    TradeView(prefillCode: code, initialSide: .buy)
                } label: {
                    Label("买入", systemImage: "arrow.up.right")
                }

                NavigationLink {
                    TradeView(prefillCode: code, initialSide: .sell)
                } label: {
                    Label("卖出", systemImage: "arrow.down.right")
                }

                NavigationLink {
                    ReportView(initialCode: code)
                } label: {
                    Label("生成分析报告", systemImage: "doc.text.magnifyingglass")
                }
            }
        }
        .navigationTitle(code)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await load()
        }
        .task {
            await load()
        }
    }

    private func statRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .monospacedDigit()
        }
    }

    private func load() async {
        await model.load(code: code, api: session.api)
        if model.requiresLogin {
            session.handleUnauthorized()
        }
    }

    private func toggleWatchlist() async {
        await model.toggleWatchlist(code: code, api: session.api)
        if model.requiresLogin {
            session.handleUnauthorized()
        }
    }
}
