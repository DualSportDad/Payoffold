import SwiftUI

struct InventoryView: View {
    @EnvironmentObject var store: POSStore
    @State private var showingAddSheet = false
    @State private var showingRestockScanner = false
    @State private var showingBuySuggestionsSheet = false
    @State private var editingProduct: Product? = nil
    @State private var lowStockOnly = false
    @State private var suggestedBuyOnly = false
    @State private var searchText = ""
    
    private var visibleProducts: [(index: Int, product: Product)] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.products.enumerated().compactMap { idx, p in
            if lowStockOnly && p.stock > store.settings.lowStock { return nil }
            if suggestedBuyOnly && store.buySuggestion(for: p) == nil { return nil }
            if !q.isEmpty {
                let matches = p.name.lowercased().contains(q)
                    || p.sku.lowercased().contains(q)
                    || p.barcode.lowercased().contains(q)
                if !matches { return nil }
            }
            return (idx, p)
        }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Stock: \(store.totalStockUnits) units (\(store.formatMoney(store.totalInventoryRetailValueCents)) retail)")
                                .font(.caption.bold())
                            if store.totalSuggestedBuyUnits > 0 {
                                Text("Buy Suggestions: \(store.totalSuggestedBuyUnits) units • Est. Cost \(store.formatMoney(store.totalSuggestedBuyCostCents))")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.green)
                            } else {
                                Text("Buy Suggestions: All items stocked above target")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button {
                            showingBuySuggestionsSheet = true
                        } label: {
                            Label("Buy List (\(store.buySuggestions.count))", systemImage: "bag.badge.plus")
                                .font(.caption.bold())
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                    }
                    
                    HStack(spacing: 8) {
                        Toggle(isOn: $suggestedBuyOnly) {
                            Label("Needs Restock (\(store.buySuggestions.count))", systemImage: "arrow.up.bin.fill")
                                .font(.caption.weight(.semibold))
                        }
                        .toggleStyle(.button)
                        .buttonStyle(.bordered)
                        .tint(.green)
                        
                        Toggle(isOn: $lowStockOnly) {
                            Label("Low Stock", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption.weight(.semibold))
                        }
                        .toggleStyle(.button)
                        .buttonStyle(.bordered)
                        .tint(.orange)
                        
                        Spacer()
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color(.secondarySystemBackground))
                
                List {
                    ForEach(visibleProducts, id: \.product.sku) { item in
                        let product = item.product
                        let suggestion = store.buySuggestion(for: product)
                        HStack {
                            Button {
                                editingProduct = product
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(product.name).font(.headline).foregroundStyle(.primary)
                                    HStack(spacing: 6) {
                                        Text("SKU \(product.sku) • Stock: \(product.stock) • Target: \(product.targetStock)")
                                        if let s = suggestion {
                                            Text("• Buy +\(s.buyQty)")
                                                .foregroundStyle(.green)
                                                .fontWeight(.semibold)
                                        }
                                    }
                                    .font(.caption)
                                    .foregroundStyle(product.stock <= store.settings.lowStock ? .orange : .secondary)
                                    
                                    HStack(spacing: 6) {
                                        Text("Target")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        Button {
                                            var updated = product
                                            updated.targetStock = max(0, product.targetStock - 1)
                                            _ = store.updateProduct(updated)
                                        } label: {
                                            Image(systemName: "minus.circle")
                                                .font(.caption)
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(product.targetStock <= 0)
                                        
                                        Text("\(product.targetStock)")
                                            .font(.caption2.bold())
                                        
                                        Button {
                                            var updated = product
                                            updated.targetStock = product.targetStock + 1
                                            _ = store.updateProduct(updated)
                                        } label: {
                                            Image(systemName: "plus.circle")
                                                .font(.caption)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.top, 2)
                                }
                            }
                            .buttonStyle(.plain)
                            Spacer()
                            Text(store.formatMoney(product.price)).bold()
                            Button("-") { store.adjustStock(sku: product.sku, delta: -1) }
                                .buttonStyle(.bordered)
                                .disabled(product.stock <= 0)
                            Button("+") { store.adjustStock(sku: product.sku, delta: 1) }
                                .buttonStyle(.bordered)
                        }
                    }
                    .onMove(perform: store.moveProducts)
                    .onDelete(perform: store.deleteProducts)
                }
                .searchable(text: $searchText, prompt: "Search name, SKU, or barcode")
            }
            .navigationTitle("Inventory")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showingRestockScanner = true } label: { Image(systemName: "barcode.viewfinder") }
                    Button { showingAddSheet = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showingRestockScanner) { RestockScannerSheet() }
            .sheet(isPresented: $showingAddSheet) { ProductEditorSheet(existingProduct: nil) }
            .sheet(item: $editingProduct) { product in ProductEditorSheet(existingProduct: product) }
            .sheet(isPresented: $showingBuySuggestionsSheet) { BuySuggestionsSheet() }
        }
    }
}

struct BuySuggestionsSheet: View {
    @EnvironmentObject var store: POSStore
    @Environment(\.dismiss) private var dismiss
    @State private var shareItems: [Any]? = nil
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Total Units Needed")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("\(store.totalSuggestedBuyUnits) units")
                                .font(.title3.bold())
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("Est. Wholesale Cost")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(store.formatMoney(store.totalSuggestedBuyCostCents))
                                .font(.title3.bold())
                                .foregroundStyle(.green)
                        }
                    }
                    .padding(.vertical, 4)
                    
                    HStack {
                        Text("Est. Retail Value After Restock")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(store.formatMoney(store.totalSuggestedBuyRetailCents))
                            .font(.caption.bold())
                    }
                    
                    Text("Calculated from \(store.settings.buyDemandWindowDays)-day sales velocity + \(store.settings.buyBufferPercent)% safety buffer vs. item target stock.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Order Summary")
                }
                
                if store.buySuggestions.isEmpty {
                    Section {
                        VStack(spacing: 8) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.largeTitle)
                                .foregroundStyle(.green)
                            Text("Nothing to buy right now")
                                .font(.headline)
                            Text("All items are currently at or above their recommended stock levels.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                    }
                } else {
                    Section("Recommended Items to Buy (\(store.buySuggestions.count))") {
                        ForEach(store.buySuggestions) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(item.product.name)
                                        .font(.headline)
                                    Text(item.priorityLabel)
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(item.product.stock == 0 ? Color.red.opacity(0.15) : Color.orange.opacity(0.15))
                                        .foregroundStyle(item.product.stock == 0 ? .red : .orange)
                                        .clipShape(Capsule())
                                    Spacer()
                                    Button("Add +\(item.buyQty)") {
                                        store.applySuggestedBuy(for: item.product.sku)
                                    }
                                    .font(.caption.bold())
                                    .buttonStyle(.borderedProminent)
                                    .tint(.green)
                                }
                                
                                HStack {
                                    Text("In Stock: \(item.product.stock) • Sold (\(store.settings.buyDemandWindowDays)d): \(item.recentSoldQty) • Target: \(item.recommendedTarget)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text("Est. \(store.formatMoney(item.estCostCents))")
                                        .font(.caption.bold())
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    
                    Section {
                        Button {
                            store.applySuggestedBuyAll()
                        } label: {
                            HStack {
                                Spacer()
                                Label("Mark All Bought & Add to Stock (+\(store.totalSuggestedBuyUnits))", systemImage: "checkmark.circle.fill")
                                    .fontWeight(.semibold)
                                Spacer()
                            }
                        }
                        .tint(.green)
                        
                        Button {
                            shareItems = [store.buyListShareText()]
                        } label: {
                            HStack {
                                Spacer()
                                Label("Share / Copy Shopping List", systemImage: "square.and.arrow.up")
                                Spacer()
                            }
                        }
                    }
                }
            }
            .navigationTitle("Buy Suggestions")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
                if let items = shareItems { ShareSheet(items: items) }
            }
        }
    }
}

struct ProductEditorSheet: View {
    @EnvironmentObject var store: POSStore
    @Environment(\.dismiss) private var dismiss
    let existingProduct: Product?
    
    @State private var name: String = ""
    @State private var priceText: String = ""
    @State private var costText: String = ""
    @State private var stockText: String = "0"
    @State private var targetStockText: String = "15"
    @State private var barcode: String = ""
    @State private var showingBarcodeScanner = false
    @State private var errorMessage: String? = nil
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Product Details") {
                    TextField("Name", text: $name)
                    TextField("Sell Price (\(store.settings.currencySymbol))", text: $priceText).keyboardType(.decimalPad)
                    TextField("Unit Wholesale Cost (\(store.settings.currencySymbol))", text: $costText).keyboardType(.decimalPad)
                    HStack {
                        TextField("Barcode (Optional)", text: $barcode)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Button {
                            showingBarcodeScanner = true
                        } label: {
                            Image(systemName: "barcode.viewfinder")
                                .font(.title3)
                        }
                        .buttonStyle(.borderless)
                    }
                    if !barcode.isEmpty {
                        Button("Clear Barcode", role: .destructive) {
                            barcode = ""
                        }
                    }
                }
                Section("Inventory & Buy Target") {
                    TextField("Current Stock", text: $stockText).keyboardType(.numberPad)
                    TextField("Target Stock (Buy Suggestions)", text: $targetStockText).keyboardType(.numberPad)
                }
                if let err = errorMessage {
                    Text(err).foregroundStyle(.red)
                }
            }
            .navigationTitle(existingProduct == nil ? "New Product" : "Edit Product")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let priceCents = MoneyHelper.parseCents(priceText) else {
                            errorMessage = "Enter a valid sell price."
                            return
                        }
                        let costCents = MoneyHelper.parseCents(costText) ?? 0
                        let stockVal = max(0, Int(stockText) ?? 0)
                        let targetVal = max(0, Int(targetStockText) ?? store.settings.defaultTargetStock)
                        if var existing = existingProduct {
                            existing.name = name
                            existing.price = priceCents
                            existing.costCents = costCents
                            existing.stock = stockVal
                            existing.targetStock = targetVal
                            existing.barcode = barcode
                            if let err = store.updateProduct(existing) { errorMessage = err; return }
                        } else {
                            if let err = store.addProduct(name: name, priceCents: priceCents, costCents: costCents, stock: stockVal, barcode: barcode, targetStock: targetVal) { errorMessage = err; return }
                        }
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let p = existingProduct {
                    name = p.name
                    priceText = MoneyHelper.dollarsString(p.price)
                    costText = p.costCents > 0 ? MoneyHelper.dollarsString(p.costCents) : ""
                    stockText = String(p.stock)
                    targetStockText = String(max(0, p.targetStock))
                    barcode = p.barcode
                } else {
                    targetStockText = String(store.settings.defaultTargetStock)
                }
            }
            .sheet(isPresented: $showingBarcodeScanner) {
                BarcodeScannerSheet(title: "Scan Product Barcode", continuous: false) { scannedCode in
                    barcode = scannedCode
                }
            }
        }
    }
}
