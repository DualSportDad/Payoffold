import SwiftUI

struct CheckoutFormContent: View {
    @EnvironmentObject var store: POSStore
    let onSaleCompleted: (() -> Void)?
    
    @State private var cashText: String = ""
    @State private var quickCashCents: Int = 0
    @State private var quickTapHistory: [Int] = []
    @State private var showQuickConfirmAlert: Bool = false
    
    private let quickBillDollars: [Int] = [1, 2, 5, 10, 20]
    private let quickCoinCents: [Int] = [25, 10, 5]
    
    var body: some View {
        List {
            Section {
                if store.cartLines.isEmpty {
                    Text("Cart is empty. Tap items on the left to start an order.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                } else {
                    ForEach(store.cartLines, id: \.product.sku) { line in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(line.product.name)
                                    .font(.subheadline.weight(.medium))
                                Text("\(store.formatMoney(line.product.price)) each")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            HStack(spacing: 6) {
                                Button {
                                    _ = store.addToCart(sku: line.product.sku, qty: -1)
                                } label: {
                                    Image(systemName: "minus.circle")
                                        .font(.body)
                                }
                                .buttonStyle(.plain)
                                
                                Text("\(line.qty)")
                                    .font(.subheadline.bold())
                                    .frame(minWidth: 20)
                                
                                Button {
                                    _ = store.addToCart(sku: line.product.sku, qty: 1)
                                } label: {
                                    Image(systemName: "plus.circle")
                                        .font(.body)
                                }
                                .buttonStyle(.plain)
                                .disabled(line.qty >= line.product.stock)
                            }
                            
                            Text(store.formatMoney(line.product.price * line.qty))
                                .font(.subheadline.bold())
                                .frame(minWidth: 56, alignment: .trailing)
                            
                            Button(role: .destructive) {
                                store.removeFromCart(sku: line.product.sku)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Cart Items (\(store.totalCartItems))")
                    Spacer()
                    if !store.cartLines.isEmpty {
                        Button("Clear Cart", role: .destructive) {
                            store.clearCart()
                            quickCashCents = 0
                            quickTapHistory.removeAll()
                        }
                        .font(.caption.bold())
                    }
                }
            }
            
            Section("Totals") {
                let t = store.totals()
                HStack { Text("Subtotal"); Spacer(); Text(store.formatMoney(t.sub)) }
                HStack { Text("Tax"); Spacer(); Text(store.formatMoney(t.tax)) }
                HStack { Text("Total").bold(); Spacer(); Text(store.formatMoney(t.total)).bold() }
            }
            
            Section("Quick Cash Tap (Add Bills)") {
                let totalCents = store.totals().total
                let rawChange = max(0, quickCashCents - totalCents)
                let roundedChange = store.roundChange(rawChange)
                let enoughCash = !store.cartLines.isEmpty && quickCashCents >= totalCents && quickCashCents > 0
                
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 60), spacing: 8)], spacing: 8) {
                    ForEach(quickBillDollars, id: \.self) { dollars in
                        let billCents = dollars * 100
                        Button {
                            quickCashCents += billCents
                            quickTapHistory.append(dollars)
                        } label: {
                            Text("+\(store.settings.currencySymbol)\(dollars)")
                                .font(.headline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                        .disabled(store.cartLines.isEmpty)
                    }
                }
                .padding(.vertical, 4)
                
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 8)], spacing: 8) {
                    ForEach(quickCoinCents, id: \.self) { cents in
                        Button {
                            quickCashCents += cents
                            quickTapHistory.append(cents)
                        } label: {
                            Text("+\(cents)¢")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.teal)
                        .disabled(store.cartLines.isEmpty)
                    }
                }
                .padding(.bottom, 4)
                
                HStack {
                    Text("Cash Added")
                    Spacer()
                    Text(store.formatMoney(quickCashCents))
                        .font(.headline.bold())
                        .foregroundStyle(enoughCash ? .green : .primary)
                }
                
                HStack {
                    Text("Change Due")
                    Spacer()
                    Text(store.formatMoney(roundedChange))
                        .font(.subheadline.bold())
                        .foregroundStyle(enoughCash ? .blue : .secondary)
                }
                
                if !quickTapHistory.isEmpty {
                    Text("Taps: " + quickTapHistory.map { $0 < 100 ? "\($0)¢" : "\(store.settings.currencySymbol)\($0)" }.joined(separator: " + "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                HStack(spacing: 12) {
                    Button("Clear", role: .destructive) {
                        quickCashCents = 0
                        quickTapHistory.removeAll()
                    }
                    .buttonStyle(.bordered)
                    .disabled(quickCashCents == 0)
                    
                    Spacer()
                    
                    Button("Confirm Cash Sale") {
                        showQuickConfirmAlert = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .disabled(!enoughCash)
                }
            }
            
            Section("Custom Cash or Card") {
                TextField("Cash Paid (\(store.settings.currencySymbol))", text: $cashText)
                    .keyboardType(.decimalPad)
                Button("Complete Cash Sale") {
                    let paid = MoneyHelper.parseCents(cashText) ?? store.totals().total
                    if store.completeSale(isCard: false, cashPaidCents: paid) != nil {
                        cashText = ""
                        quickCashCents = 0
                        quickTapHistory.removeAll()
                        onSaleCompleted?()
                    }
                }
                .disabled(store.cartLines.isEmpty)
                
                Button("Complete Card Sale") {
                    if store.completeSale(isCard: true) != nil {
                        cashText = ""
                        quickCashCents = 0
                        quickTapHistory.removeAll()
                        onSaleCompleted?()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.cartLines.isEmpty)
            }
        }
        .alert("Confirm Quick Cash Sale?", isPresented: $showQuickConfirmAlert) {
            let totalCents = store.totals().total
            let rawChange = max(0, quickCashCents - totalCents)
            let roundedChange = store.roundChange(rawChange)
            Button("Cancel", role: .cancel) {}
            Button("Complete Sale (Change: \(store.formatMoney(roundedChange)))") {
                if store.completeSale(isCard: false, cashPaidCents: quickCashCents) != nil {
                    cashText = ""
                    quickCashCents = 0
                    quickTapHistory.removeAll()
                    onSaleCompleted?()
                }
            }
        } message: {
            let totalCents = store.totals().total
            let rawChange = max(0, quickCashCents - totalCents)
            let roundedChange = store.roundChange(rawChange)
            Text("Order Total: \(store.formatMoney(totalCents))\nCash Added: \(store.formatMoney(quickCashCents))\nChange Due: \(store.formatMoney(roundedChange))")
        }
    }
}

struct InlineCheckoutPane: View {
    @EnvironmentObject var store: POSStore
    
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Current Order", systemImage: "bag.fill")
                    .font(.headline)
                Spacer()
                Text(store.formatMoney(store.totals().total))
                    .font(.title3.bold())
                    .foregroundStyle(Color.accentColor)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
            .background(Color(.secondarySystemGroupedBackground))
            
            Divider()
            
            CheckoutFormContent(onSaleCompleted: nil)
        }
    }
}

struct CartCheckoutSheet: View {
    @EnvironmentObject var store: POSStore
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            CheckoutFormContent(onSaleCompleted: {
                dismiss()
            })
            .navigationTitle("Checkout")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
