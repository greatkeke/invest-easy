import Foundation
import Observation

public enum TradeSide: String, CaseIterable, Sendable, Identifiable {
    case buy
    case sell

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .buy: return "买入"
        case .sell: return "卖出"
        }
    }
}

@MainActor
@Observable
public final class TradeViewModel {
    public var side: TradeSide = .buy
    public var code: String = ""
    public var priceText: String = ""
    public var quantityText: String = ""
    public var selectedAccountId: String?

    public private(set) var accounts: [AccountBalance] = []
    public private(set) var snapshot: MarketSnapshot?
    public private(set) var instrument: InstrumentInfo?
    public private(set) var isSubmitting = false
    public private(set) var isLoading = false
    public var errorMessage: String?
    public var successMessage: String?
    public private(set) var requiresLogin = false
    public private(set) var lastResponse: TradeResponse?

    public init() {}

    public var selectedAccount: AccountBalance? {
        accounts.first { $0.id == selectedAccountId }
    }

    public var price: Double? {
        Double(priceText.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    public var quantity: Double? {
        Double(quantityText.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    public var estimatedTotal: Double {
        (price ?? 0) * (quantity ?? 0)
    }

    public var validationError: String? {
        if selectedAccountId == nil { return "请选择交易账户" }
        if code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "请输入标的代码" }
        guard let price, price > 0 else { return "请输入有效的价格" }
        guard let quantity, quantity > 0 else { return "请输入有效的数量" }
        return nil
    }

    public func loadAccounts(api: APIClient) async {
        isLoading = true
        errorMessage = nil
        requiresLogin = false
        defer { isLoading = false }
        do {
            accounts = try await api.accountBalances(isOverview: false)
            if selectedAccountId == nil || !accounts.contains(where: { $0.id == selectedAccountId }) {
                selectedAccountId = accounts.first?.id
            }
            applyPreferredAccount()
        } catch {
            handle(error)
        }
    }

    public func loadQuote(code: String, api: APIClient) async {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        self.code = trimmed
        errorMessage = nil
        requiresLogin = false
        do {
            let snapshots = try await api.marketSnapshot(codes: [trimmed])
            snapshot = snapshots.first
            if let snapshot, priceText.isEmpty || price == 0 {
                priceText = Self.formatNumber(snapshot.lastPrice)
            }
            instrument = try? await api.instrument(code: trimmed)
            applyPreferredAccount()
        } catch {
            handle(error)
        }
    }

    public func submit(api: APIClient) async -> Bool {
        if let validationError {
            errorMessage = validationError
            return false
        }
        guard let selectedAccountId, let price, let quantity else {
            errorMessage = "交易参数不完整"
            return false
        }
        let trimmedCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        isSubmitting = true
        errorMessage = nil
        successMessage = nil
        requiresLogin = false
        defer { isSubmitting = false }
        do {
            let request = TradeRequest(accountId: selectedAccountId, code: trimmedCode, price: price, quantity: quantity)
            let response: TradeResponse
            switch side {
            case .buy:
                response = try await api.tradeIn(request: request)
            case .sell:
                response = try await api.tradeOut(request: request)
            }
            lastResponse = response
            if response.success {
                successMessage = side == .buy ? "买入委托已提交" : "卖出委托已提交"
                return true
            } else {
                errorMessage = "交易失败"
                return false
            }
        } catch {
            handle(error)
            return false
        }
    }

    private func applyPreferredAccount() {
        if let ccy = instrument?.ccy,
           let match = accounts.first(where: { $0.ccy == ccy }) {
            selectedAccountId = match.id
        } else if selectedAccountId == nil {
            selectedAccountId = accounts.first?.id
        }
    }

    private static func formatNumber(_ value: Double) -> String {
        if value.rounded() == value {
            return String(format: "%.0f", value)
        }
        return String(format: "%.2f", value)
    }

    private func handle(_ error: Error) {
        if let apiError = error as? APIError, apiError.isUnauthorized {
            requiresLogin = true
        }
        errorMessage = error.localizedDescription
    }
}
