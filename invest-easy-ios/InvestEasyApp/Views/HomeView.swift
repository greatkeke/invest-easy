import SwiftUI
import InvestEasyCore

struct HomeView: View {
    @Environment(AppSession.self) private var session
    @State private var model = HomeViewModel()

    var body: some View {
        List {
            if let errorMessage = model.errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }

            if let overview = model.overviewBalance {
                Section("账户总览") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(overview.name)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(Fmt.money(overview.balance, ccy: overview.ccy))
                            .font(.largeTitle.bold())
                    }
                    .padding(.vertical, 4)
                }
            }

            if !model.accounts.isEmpty {
                Section("账户") {
                    ForEach(model.accounts) { account in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(account.name)
                                Text(account.displayCurrency)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(Fmt.money(account.balance, ccy: account.ccy))
                                .monospacedDigit()
                        }
                    }
                }
            }

            Section {
                if model.positions.isEmpty {
                    Text("暂无持仓")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.positions) { position in
                        NavigationLink {
                            InstrumentDetailView(code: position.instrumentCode)
                        } label: {
                            positionRow(position)
                        }
                    }
                }
            } header: {
                Text("持仓")
            } footer: {
                if !model.positions.isEmpty {
                    Text("市值 \(Fmt.money(model.totalMarketValue)) · 盈亏 \(Fmt.signed(model.totalProfitLoss)) · 今日 \(Fmt.signed(model.totalTodayProfitLoss))")
                }
            }

            Section("更多") {
                NavigationLink {
                    OrdersView()
                } label: {
                    Label("订单记录", systemImage: "list.bullet.rectangle")
                }
            }
        }
        .navigationTitle("首页")
        .overlay {
            if model.isLoading && model.accounts.isEmpty && model.positions.isEmpty {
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

    private func positionRow(_ position: Position) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(position.instrumentName)
                    .font(.headline)
                Spacer()
                Text(Fmt.money(position.marketValue, ccy: position.ccy))
                    .monospacedDigit()
            }
            HStack {
                Text("\(position.instrumentCode) · \(Fmt.number(position.quantity)) 股")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("现价 \(Fmt.number(position.price)) / 成本 \(Fmt.number(position.avgPrice))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Text("盈亏 \(Fmt.signed(position.pl)) (\(Fmt.percent(position.plPercent * 100)))")
                    .font(.caption)
                    .foregroundStyle(Fmt.color(for: position.pl))
                Spacer()
                Text("今日 \(Fmt.signed(position.todayPl))")
                    .font(.caption)
                    .foregroundStyle(Fmt.color(for: position.todayPl))
            }
        }
        .padding(.vertical, 2)
    }

    private func load() async {
        await model.load(api: session.api)
        if model.requiresLogin {
            session.handleUnauthorized()
        }
    }
}
