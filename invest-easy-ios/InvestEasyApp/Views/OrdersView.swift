import SwiftUI
import InvestEasyCore

struct OrdersView: View {
    @Environment(AppSession.self) private var session
    @State private var model = OrdersViewModel()

    var body: some View {
        List {
            if let errorMessage = model.errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }

            if model.orders.isEmpty && !model.isLoading {
                Text("暂无订单")
                    .foregroundStyle(.secondary)
            }

            ForEach(Array(model.orders.enumerated()), id: \.offset) { index, item in
                orderRow(item)
                    .onAppear {
                        if index == model.orders.count - 1 {
                            Task { await loadNextPage() }
                        }
                    }
            }

            if model.isLoading {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
            }
        }
        .navigationTitle("订单记录")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await model.refresh(api: session.api)
            if model.requiresLogin {
                session.handleUnauthorized()
            }
        }
        .task {
            await loadNextPage()
        }
    }

    private func orderRow(_ item: OrderListItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(item.instrument?.name ?? item.order.instrumentId ?? "--")
                    .font(.headline)
                Spacer()
                Text(item.order.tradeIn == true ? "买入" : "卖出")
                    .font(.caption)
                    .foregroundStyle(item.order.tradeIn == true ? Color.red : Color.green)
            }
            HStack {
                Text(item.instrument?.code ?? "--")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Fmt.number(item.order.price)) × \(Fmt.number(item.order.quantity))")
                    .font(.caption)
                    .monospacedDigit()
            }
            HStack {
                Text(item.order.status ?? "--")
                    .font(.caption)
                Spacer()
                if let createdAt = item.order.createdAt {
                    Text(String(createdAt.prefix(19)).replacingOccurrences(of: "T", with: " "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func loadNextPage() async {
        await model.loadNextPage(api: session.api)
        if model.requiresLogin {
            session.handleUnauthorized()
        }
    }
}
