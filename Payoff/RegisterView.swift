import SwiftUI

struct RegisterView: View {
    @EnvironmentObject var store: POSStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var tokenInput: String = ""
    @State private var showingCheckout = false
    @State private var showingScanner = false
    
    private var isSplitLayout: Bool {
        horizontalSizeClass == .regular
    }
    
    private let columns = [
        GridItem(.adaptive(minimum: 150, maximum: 215), spacing: 12)
    ]
    
    var body: some View {
        NavigationStack {
            Group {
                if isSplitLayout {
                    HStack(spacing: 0) {
                        productCatalogPane
                            .frame(maxWidth: .infinity)
                        Divider()
                        InlineCheckoutPane()
                            .frame(width: 390)
                            .background(Color(.systemGroupedBackground))
                    }
                } else {
                    VStack(spacing: 0) {
                        productCatalogPane
                        compactBottomBar
                    }
                }
            }
            .navigationTitle(store.settings.storeName)
            .toolbar {
                if store.settings.cloudSync.isEnabled {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            Task { await store.syncNow(pushFirst: false) }
                        } label: {
                            HStack(spacing: 4) {
                                if store.isSyncing {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Image(systemName: store.syncErrorText == nil ? "icloud.and.arrow.up.fill" : "exclamationmark.icloud.fill")
                                        .foregroundStyle(store.syncErrorText == nil ? .green : .orange)
                                }
                                Text(store.syncStatusText)
                                    .font(.caption2)
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $showingCheckout) { CartCheckoutSheet() }
            .sheet(isPresented: $showingScanner) {
                BarcodeScannerSheet(title: "Scan to Cart", continuous: true) { code in
                    _ = store.handleScanOrToken(code)
                }
            }
        }
    }
    
    private var productCatalogPane: some View {
        VStack(spacing: 8) {
            if let msg = store.bannerMessage {
                HStack(spacing: 8) {
                    Text(msg)
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        store.dismissBanner()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.body)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(store.bannerIsError ? Color.red.opacity(0.15) : Color.green.opacity(0.15))
                .foregroundStyle(store.bannerIsError ? .red : .green)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            
            HStack {
                TextField("SKU, # index, or barcode...", text: $tokenInput)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        if store.handleScanOrToken(tokenInput) { tokenInput = "" }
                    }
                Button("Add") {
                    if store.handleScanOrToken(tokenInput) { tokenInput = "" }
                }
                .buttonStyle(.borderedProminent)
                Button { showingScanner = true } label: {
                    Image(systemName: "barcode.viewfinder")
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal)
            
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(store.products) { product in
                        let inCartQty = store.cart[product.sku] ?? 0
                        let canAddMore = product.stock > 0 && inCartQty < product.stock
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top, spacing: 4) {
                                Text(product.name)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 4)
                                if inCartQty > 0 {
                                    Text("\(inCartQty)")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.accentColor)
                                        .foregroundStyle(.white)
                                        .clipShape(Capsule())
                                }
                            }
                            
                            Spacer(minLength: 0)
                            
                            HStack {
                                Text(store.formatMoney(product.price))
                                    .font(.title3.bold())
                                    .foregroundStyle(canAddMore || inCartQty > 0 ? .primary : .secondary)
                                Spacer()
                                Text("Stock: \(product.stock)")
                                    .font(.caption)
                                    .foregroundStyle(product.stock <= store.settings.lowStock ? .orange : .secondary)
                            }
                            
                            HStack {
                                Text("SKU \(product.sku)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if inCartQty > 0 {
                                    Button {
                                        _ = store.addToCart(sku: product.sku, qty: -1)
                                    } label: {
                                        Label("Remove 1", systemImage: "minus.circle.fill")
                                            .labelStyle(.iconOnly)
                                            .font(.title3)
                                            .foregroundStyle(.red)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(inCartQty > 0 ? Color.accentColor.opacity(0.10) : Color(.secondarySystemBackground))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(inCartQty > 0 ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: inCartQty > 0 ? 1.5 : 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 12))
                        .onTapGesture {
                            if canAddMore {
                                _ = store.addToCart(sku: product.sku, qty: 1)
                            }
                        }
                        .opacity(!canAddMore && inCartQty == 0 ? 0.50 : 1.0)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 12)
            }
        }
    }
    
    private var compactBottomBar: some View {
        HStack {
            if store.totalCartItems > 0 {
                Button("Clear", role: .destructive) {
                    store.clearCart()
                }
                .buttonStyle(.bordered)
            }
            Spacer()
            Button("Checkout (\(store.totalCartItems)) • \(store.formatMoney(store.totals().total))") {
                showingCheckout = true
            }
            .buttonStyle(.borderedProminent)
            .disabled(store.cartLines.isEmpty)
        }
        .padding()
        .background(Color(.systemBackground))
    }
}
