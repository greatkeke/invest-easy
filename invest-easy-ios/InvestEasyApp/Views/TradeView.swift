import SwiftUI
import InvestEasyCore

struct TradeView: View {
    let prefillCode: String?
    let initialSide: TradeSide

    @Environment(AppSession.self) private var session
    @State private var model = TradeViewModel()
    @State private var didApplyPrefill = false

    init(prefillCode: String? = nil, initialSide: TradeSide = .buy) {
        self.prefillCode = prefillCode
        self.initialSide = initialSide
    }

    var body: some View {
        @Bindable var model = model
        Form {
            Section("方向") {
                Picker("方向", selection: $model.side) {
                    ForEach(TradeSide.allCases) { side in
                        Text(side.title).tag(side)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("账户") {
                if model.accounts.isEmpty {
                    Text("暂无可用账户")
                        .foregroundStyle(.secondary)
                } else {
                    Picker("交易账户", selection: $model.selectedAccountId) {
                        ForEach(model.accounts) { account in
                            Text("\(account.name) (\(account.ccy ?? "")) - \(Fmt.number(account.balance))")
                                .tag(Optional(account.id))
                        }
                    }
                }
            }

            Section("标的") {
                TextField("代码，例如 HK.00700", text: $model.code)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit {
                        Task { await loadQuote() }
                    }
                Button("查询行情") {
                    Task { await loadQuote() }
                }
                if let snapshot = model.snapshot {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(snapshot.name.isEmpty ? model.code : snapshot.name)
                            Text(snapshot.code)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing) {
                            Text(Fmt.number(snapshot.lastPrice))
                                .monospacedDigit()
                            Text(Fmt.percent(snapshot.priceChangePercent))
                                .font(.caption)
                                .foregroundStyle(Fmt.color(for: snapshot.priceChange))
                        }
                    }
                }
                if let instrument = model.instrument {
                    HStack {
                        Text("币种")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(instrument.ccy ?? "--")
                        if let lotSize = instrument.lotSize {
                            Text("· 每手 \(Fmt.number(lotSize))")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.footnote)
                }
            }

            Section("委托") {
                HStack {
                    Text("价格")
                    TextField("0.00", text: $model.priceText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                }
                HStack {
                    Text("数量")
                    TextField("0", text: $model.quantityText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                }
                HStack {
                    Text("预估金额")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(Fmt.number(model.estimatedTotal))
                        .monospacedDigit()
                }
            }

            if let errorMessage = model.errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }

            if let successMessage = model.successMessage {
                Section {
                    Text(successMessage)
                        .foregroundStyle(.green)
                }
            }

            Section {
                Button {
                    Task { await submit() }
                } label: {
                    HStack {
                        Spacer()
                        if model.isSubmitting {
                            ProgressView()
                        } else {
                            Text(model.side == .buy ? "提交买入" : "提交卖出")
                                .bold()
                        }
                        Spacer()
                    }
                }
                .disabled(model.isSubmitting || model.validationError != nil)
            }
        }
        .navigationTitle(initialSide == .buy ? "买入" : "卖出")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await loadInitial()
        }
        .task {
            await loadInitial()
        }
    }

    private func loadInitial() async {
        if !didApplyPrefill {
            didApplyPrefill = true
            model.side = initialSide
            if let prefillCode, !prefillCode.isEmpty {
                model.code = prefillCode
            }
        }
        await model.loadAccounts(api: session.api)
        if model.requiresLogin {
            session.handleUnauthorized()
            return
        }
        if let code = prefillCode, !code.isEmpty {
            await model.loadQuote(code: code, api: session.api)
            if model.requiresLogin {
                session.handleUnauthorized()
            }
        }
    }

    private func loadQuote() async {
        await model.loadQuote(code: model.code, api: session.api)
        if model.requiresLogin {
            session.handleUnauthorized()
        }
    }

    private func submit() async {
        let ok = await model.submit(api: session.api)
        if model.requiresLogin {
            session.handleUnauthorized()
            return
        }
        if ok {
            await model.loadAccounts(api: session.api)
        }
    }
}
