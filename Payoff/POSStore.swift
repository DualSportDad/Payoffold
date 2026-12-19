import Foundation
import SwiftUI
import UIKit

struct BuySuggestionItem: Identifiable {
    var id: String { product.sku }
    let product: Product
    let recentSoldQty: Int
    let recommendedTarget: Int
    let buyQty: Int
    let estCostCents: Int
    let estRetailCents: Int
    let priorityLabel: String
}

@MainActor
final class POSStore: ObservableObject {
    @Published var stores: [StoreProfile] = []
    @Published var activeStoreID: String = "default"
    
    @Published var products: [Product] = []
    @Published var sales: [Sale] = []
    @Published var settings: POSSettings = POSSettings()
    @Published var lastCloseoutDate: Date? = nil
    @Published var closeouts: [DailyCloseout] = []
    @Published var scheduleEntries: [ScheduleEntry] = []
    @Published var expenseTaxItems: [ExpenseTaxItem] = DefaultExpenseCatalog.makeDefaultItems()
    @Published var showExpenseTaxCalculator: Bool = false
    @Published var cart: [String: Int] = [:]
    @Published var bannerMessage: String? = nil
    @Published var bannerIsError: Bool = false
    
    // Multi-device cloud sync state
    @Published var isSyncing: Bool = false
    @Published var lastSyncDate: Date? = nil
    @Published var syncStatusText: String = "Local only"
    @Published var syncErrorText: String? = nil
    
    private let docsDir: URL
    private let storesRegistryURL: URL
    private let syncService = CloudSyncService()
    private var syncTimer: Timer? = nil
    private var bannerDismissTask: Task<Void, Never>? = nil
    let deviceID: String
    
    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.docsDir = docs
        self.storesRegistryURL = docs.appendingPathComponent("den-pos-stores-registry.json")
        if let savedID = UserDefaults.standard.string(forKey: "den_pos_device_id") {
            self.deviceID = savedID
        } else {
            let newID = String(UUID().uuidString.prefix(8))
            UserDefaults.standard.set(newID, forKey: "den_pos_device_id")
            self.deviceID = newID
        }
        loadRegistry()
        load()
        restartSyncTimer()
        if settings.cloudSync.isEnabled {
            Task { await syncNow(pushFirst: false) }
        }
    }
    
    private var activeFileURL: URL {
        if activeStoreID == "default" {
            return docsDir.appendingPathComponent("den-pos-data.json")
        }
        return docsDir.appendingPathComponent("den-pos-store-\(activeStoreID).json")
    }
    
    private func loadRegistry() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: storesRegistryURL),
           let decoded = try? decoder.decode([StoreProfile].self, from: data),
           !decoded.isEmpty {
            self.stores = decoded
        } else {
            self.stores = [
                StoreProfile(id: "default", name: "Payoff", roomCode: "payoff-main")
            ]
            saveRegistry()
        }
        if let savedActive = UserDefaults.standard.string(forKey: "den_pos_active_store_id"),
           stores.contains(where: { $0.id == savedActive }) {
            self.activeStoreID = savedActive
        } else {
            self.activeStoreID = stores.first?.id ?? "default"
        }
    }
    
    private func saveRegistry() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(stores) {
            try? data.write(to: storesRegistryURL, options: [.atomic])
        }
        UserDefaults.standard.set(activeStoreID, forKey: "den_pos_active_store_id")
    }
    
    func syncActiveStoreMetadata() {
        if let idx = stores.firstIndex(where: { $0.id == activeStoreID }) {
            stores[idx].name = settings.storeName
            stores[idx].roomCode = settings.cloudSync.storeCode
            saveRegistry()
        }
    }
    
    func switchStore(to storeID: String) {
        guard storeID != activeStoreID, stores.contains(where: { $0.id == storeID }) else { return }
        save(triggerCloudPush: false)
        cart = [:]
        dismissBanner()
        activeStoreID = storeID
        saveRegistry()
        load()
        restartSyncTimer()
        if settings.cloudSync.isEnabled {
            Task { await syncNow(pushFirst: false) }
        }
        notify("Switched to \(settings.storeName)")
    }
    
    func createNewStore(
        name: String,
        subtitle: String,
        receiptFooter: String,
        currencySymbol: String,
        taxModeIsPercent: Bool,
        flatTaxCents: Int,
        taxPercent: Double,
        lowStock: Int,
        defaultTargetStock: Int,
        roomCode: String,
        copyCloudCredentials: Bool,
        initialProducts: [Product]
    ) {
        save(triggerCloudPush: false)
        let newID = String(UUID().uuidString.prefix(8)).lowercased()
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = cleanName.isEmpty ? "New Store" : cleanName
        let cleanRoom = roomCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalRoom = cleanRoom.isEmpty ? finalName.lowercased().replacingOccurrences(of: " ", with: "-") : cleanRoom
        
        let previousCloud = settings.cloudSync
        let previousAppearance = settings.appearanceMode
        
        var newSettings = POSSettings()
        newSettings.storeName = finalName
        newSettings.storeSubtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanFooter = receiptFooter.trimmingCharacters(in: .whitespacesAndNewlines)
        newSettings.receiptFooter = cleanFooter.isEmpty ? "Thanks for visiting \(finalName)!" : cleanFooter
        let sym = currencySymbol.trimmingCharacters(in: .whitespacesAndNewlines)
        newSettings.currencySymbol = sym.isEmpty ? "$" : String(sym.prefix(3))
        newSettings.taxModeIsPercent = taxModeIsPercent
        newSettings.flatTax = max(0, flatTaxCents)
        newSettings.taxPercent = max(0, taxPercent)
        newSettings.lowStock = max(0, lowStock)
        newSettings.defaultTargetStock = max(1, defaultTargetStock)
        newSettings.appearanceMode = previousAppearance
        newSettings.cloudSync.storeCode = finalRoom
        if copyCloudCredentials {
            newSettings.cloudSync.isEnabled = previousCloud.isEnabled
            newSettings.cloudSync.endpointURL = previousCloud.endpointURL
            newSettings.cloudSync.apiKey = previousCloud.apiKey
            newSettings.cloudSync.autoSyncIntervalSeconds = previousCloud.autoSyncIntervalSeconds
        }
        
        let profile = StoreProfile(id: newID, name: finalName, roomCode: finalRoom)
        stores.append(profile)
        activeStoreID = newID
        saveRegistry()
        
        self.products = initialProducts
        self.sales = []
        self.settings = newSettings
        self.lastCloseoutDate = nil
        self.closeouts = []
        self.scheduleEntries = []
        self.cart = [:]
        
        save(triggerCloudPush: true)
        restartSyncTimer()
        notify("Created and switched to \(finalName).")
    }
    
    func deleteStore(id: String) {
        guard stores.count > 1, let idx = stores.firstIndex(where: { $0.id == id }) else { return }
        let fileToRemove = id == "default"
            ? docsDir.appendingPathComponent("den-pos-data.json")
            : docsDir.appendingPathComponent("den-pos-store-\(id).json")
        try? FileManager.default.removeItem(at: fileToRemove)
        stores.remove(at: idx)
        if activeStoreID == id {
            activeStoreID = stores.first?.id ?? "default"
            saveRegistry()
            load()
            restartSyncTimer()
        } else {
            saveRegistry()
        }
        notify("Removed store.")
    }
    
    func formatMoney(_ cents: Int) -> String {
        MoneyHelper.format(cents, symbol: settings.currencySymbol)
    }
    
    func formatCompactMoney(_ cents: Int) -> String {
        MoneyHelper.compactDollars(cents, symbol: settings.currencySymbol)
    }
    
    private func triggerHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        guard settings.enableHaptics else { return }
        let gen = UIImpactFeedbackGenerator(style: style)
        gen.impactOccurred()
    }
    
    func restartSyncTimer() {
        syncTimer?.invalidate()
        syncTimer = nil
        guard settings.cloudSync.isEnabled,
              !settings.cloudSync.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            syncStatusText = "Local only"
            return
        }
        let interval = TimeInterval(max(5, settings.cloudSync.autoSyncIntervalSeconds))
        syncTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.syncNow(pushFirst: false)
            }
        }
    }
    
    func load() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: activeFileURL),
           let decoded = try? decoder.decode(DataFile.self, from: data) {
            self.products = decoded.products
            self.sales = decoded.sales
            self.settings = decoded.settings ?? POSSettings()
            self.lastCloseoutDate = decoded.lastCloseoutDate
            self.closeouts = decoded.closeouts ?? []
            self.scheduleEntries = decoded.scheduleEntries ?? []
            if let savedExpenses = decoded.expenseTaxItems, !savedExpenses.isEmpty {
                self.expenseTaxItems = savedExpenses
            } else {
                self.expenseTaxItems = DefaultExpenseCatalog.makeDefaultItems()
            }
            self.showExpenseTaxCalculator = decoded.showExpenseTaxCalculator ?? false
            syncActiveStoreMetadata()
        } else {
            self.products = StarterCatalog.products
            self.sales = []
            var defaultSettings = POSSettings()
            if let profile = stores.first(where: { $0.id == activeStoreID }) {
                defaultSettings.storeName = profile.name
                defaultSettings.cloudSync.storeCode = profile.roomCode
            }
            self.settings = defaultSettings
            self.lastCloseoutDate = nil
            self.closeouts = []
            self.scheduleEntries = []
            self.expenseTaxItems = DefaultExpenseCatalog.makeDefaultItems()
            self.showExpenseTaxCalculator = false
            save(triggerCloudPush: false)
        }
    }
    
    private func makeDataFile() -> DataFile {
        DataFile(
            products: products,
            sales: sales,
            settings: settings,
            lastCloseoutDate: lastCloseoutDate,
            closeouts: closeouts,
            scheduleEntries: scheduleEntries,
            expenseTaxItems: expenseTaxItems,
            showExpenseTaxCalculator: showExpenseTaxCalculator,
            lastUpdated: Date()
        )
    }
    
    func save(triggerCloudPush: Bool = true) {
        syncActiveStoreMetadata()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        let file = makeDataFile()
        do {
            let data = try encoder.encode(file)
            try data.write(to: activeFileURL, options: [.atomic])
        } catch {
            notify("Save failed: \(error.localizedDescription)", isError: true)
        }
        if triggerCloudPush && settings.cloudSync.isEnabled {
            Task { await syncNow(pushFirst: true) }
        }
    }
    
    func syncNow(pushFirst: Bool = false) async {
        let config = settings.cloudSync
        guard config.isEnabled,
              !config.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            syncStatusText = "Local only"
            return
        }
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        
        do {
            if let remote = try await syncService.pull(config: config) {
                mergeWithRemote(remote)
            }
            try await syncService.push(payload: makeDataFile(), config: config)
            saveLocalOnly()
            lastSyncDate = Date()
            syncErrorText = nil
            let tf = DateFormatter()
            tf.timeStyle = .short
            syncStatusText = "Synced at \(tf.string(from: Date()))"
        } catch {
            syncErrorText = error.localizedDescription
            syncStatusText = "Sync error"
        }
    }
    
    private func saveLocalOnly() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(makeDataFile()) {
            try? data.write(to: activeFileURL, options: [.atomic])
        }
    }
    
    private func mergeWithRemote(_ remote: DataFile) {
        var productMap: [String: Product] = Dictionary(uniqueKeysWithValues: products.map { ($0.sku, $0) })
        for rp in remote.products {
            if let localP = productMap[rp.sku] {
                if rp.updatedAt > localP.updatedAt {
                    productMap[rp.sku] = rp
                }
            } else {
                productMap[rp.sku] = rp
            }
        }
        let existingOrder = products.map { $0.sku }
        let newRemoteSKUs = remote.products.map { $0.sku }.filter { !existingOrder.contains($0) }
        products = (existingOrder + newRemoteSKUs).compactMap { productMap[$0] }
        
        func saleFingerprint(_ s: Sale) -> String {
            let ts = Int(s.date.timeIntervalSince1970)
            return "\(s.deviceID)-\(s.id)-\(ts)-\(s.total)"
        }
        var seenSales = Set(sales.map(saleFingerprint))
        var mergedSales = sales
        for rs in remote.sales {
            let fp = saleFingerprint(rs)
            if !seenSales.contains(fp) {
                seenSales.insert(fp)
                mergedSales.append(rs)
            }
        }
        mergedSales.sort { $0.date < $1.date }
        for i in mergedSales.indices {
            mergedSales[i].id = i + 1
        }
        sales = mergedSales
        
        var closeoutMap = Dictionary(uniqueKeysWithValues: closeouts.map { ($0.id, $0) })
        for rc in (remote.closeouts ?? []) {
            if closeoutMap[rc.id] == nil {
                closeoutMap[rc.id] = rc
            }
        }
        closeouts = closeoutMap.values.sorted { $0.closedAt > $1.closedAt }
        if let rClosed = remote.lastCloseoutDate {
            if let lClosed = lastCloseoutDate {
                lastCloseoutDate = max(lClosed, rClosed)
            } else {
                lastCloseoutDate = rClosed
            }
        }
        
        var schedMap = Dictionary(uniqueKeysWithValues: scheduleEntries.map { ($0.id, $0) })
        for re in (remote.scheduleEntries ?? []) {
            schedMap[re.id] = re
        }
        scheduleEntries = schedMap.values.sorted { $0.date < $1.date }
        
        if let rExp = remote.expenseTaxItems, !rExp.isEmpty {
            var expMap = Dictionary(uniqueKeysWithValues: expenseTaxItems.map { ($0.id, $0) })
            for item in rExp {
                expMap[item.id] = item
            }
            let existingIDs = expenseTaxItems.map { $0.id }
            let extraIDs = rExp.map { $0.id }.filter { !existingIDs.contains($0) }
            expenseTaxItems = (existingIDs + extraIDs).compactMap { expMap[$0] }
        }
        if let rShowCalc = remote.showExpenseTaxCalculator {
            showExpenseTaxCalculator = rShowCalc
        }
    }
    
    func notify(_ text: String, isError: Bool = false, autoDismissSeconds: Double = 4.0) {
        bannerDismissTask?.cancel()
        bannerMessage = text
        bannerIsError = isError
        guard autoDismissSeconds > 0 else { return }
        bannerDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(autoDismissSeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            bannerMessage = nil
            bannerIsError = false
        }
    }
    
    func dismissBanner() {
        bannerDismissTask?.cancel()
        bannerDismissTask = nil
        bannerMessage = nil
        bannerIsError = false
    }
    
    func product(matching token: String) -> Product? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let exact = products.first(where: { (!$0.barcode.isEmpty && $0.barcode == trimmed) || $0.sku == trimmed }) {
            return exact
        }
        if let idx = Int(trimmed), idx >= 1, idx <= products.count {
            return products[idx - 1]
        }
        return nil
    }
    
    var cartLines: [(product: Product, qty: Int)] {
        products.compactMap { p in
            guard let q = cart[p.sku], q > 0 else { return nil }
            return (p, q)
        }
    }
    
    var totalCartItems: Int {
        cart.values.reduce(0, +)
    }
    
    func totals() -> (sub: Int, tax: Int, total: Int) {
        let sub = cartLines.reduce(0) { $0 + $1.product.price * $1.qty }
        guard sub > 0 else { return (0, 0, 0) }
        let tax: Int
        if settings.taxModeIsPercent {
            tax = Int((Double(sub) * (settings.taxPercent / 100.0)).rounded())
        } else {
            tax = settings.flatTax
        }
        return (sub, tax, sub + tax)
    }
    
    @discardableResult
    func addToCart(sku: String, qty: Int = 1) -> Bool {
        guard let p = products.first(where: { $0.sku == sku }) else {
            notify("Product not found.", isError: true)
            return false
        }
        let nextQty = (cart[p.sku] ?? 0) + qty
        if nextQty <= 0 {
            cart[p.sku] = nil
            notify("Removed \(p.name) from cart.")
            triggerHaptic(.light)
            return true
        } else if nextQty > p.stock {
            notify("Only \(p.stock) \(p.name) in stock.", isError: true)
            return false
        } else {
            cart[p.sku] = nextQty
            notify("Added \(p.name) (\(nextQty) in cart)")
            triggerHaptic(.light)
            return true
        }
    }
    
    func removeFromCart(sku: String) {
        guard let p = products.first(where: { $0.sku == sku }) else { return }
        cart[sku] = nil
        notify("Removed \(p.name) from cart.")
        triggerHaptic(.light)
    }
    
    @discardableResult
    func handleScanOrToken(_ token: String) -> Bool {
        guard let p = product(matching: token) else {
            notify("No product matches \"\(token)\".", isError: true)
            return false
        }
        return addToCart(sku: p.sku, qty: 1)
    }
    
    func clearCart() { cart = [:] }
    
    func roundChange(_ cents: Int) -> Int {
        let step = max(1, settings.roundChangeTo)
        return (cents + step / 2) / step * step
    }
    
    @discardableResult
    func completeSale(isCard: Bool, cashPaidCents: Int? = nil) -> Sale? {
        let lines = cartLines
        guard !lines.isEmpty else { return nil }
        let t = totals()
        let paid = isCard ? t.total : (cashPaidCents ?? t.total)
        guard paid >= t.total else {
            notify("Amount paid is less than total.", isError: true)
            return nil
        }
        let exact = paid - t.total
        let nextID = (sales.map { $0.id }.max() ?? 0) + 1
        let now = Date()
        let sale = Sale(
            id: nextID,
            date: now,
            lines: lines.map { Line(name: $0.product.name, qty: $0.qty, price: $0.product.price) },
            subtotal: t.sub,
            tax: t.tax,
            total: t.total,
            card: isCard,
            paid: paid,
            change: isCard ? 0 : roundChange(exact),
            exactChange: exact,
            deviceID: deviceID
        )
        for (p, q) in lines {
            if let idx = products.firstIndex(where: { $0.sku == p.sku }) {
                products[idx].stock = max(0, products[idx].stock - q)
                products[idx].updatedAt = now
            }
        }
        sales.append(sale)
        cart = [:]
        save()
        triggerHaptic(.medium)
        notify(isCard ? "Card sale #\(sale.id) completed (\(formatMoney(sale.total)))." : "Cash sale #\(sale.id) completed • Change: \(formatMoney(sale.change))")
        return sale
    }
    
    @discardableResult
    func voidSale(id: Int) -> Bool {
        guard let idx = sales.firstIndex(where: { $0.id == id }) else { return false }
        let sale = sales[idx]
        let now = Date()
        for line in sale.lines {
            if let pIdx = products.firstIndex(where: { $0.name == line.name }) {
                products[pIdx].stock += line.qty
                products[pIdx].updatedAt = now
            }
        }
        sales.remove(at: idx)
        save()
        notify("Voided Order #\(sale.id) and restored stock.")
        return true
    }
    
    // MARK: - Smart Buy Suggestions
    
    var totalStockUnits: Int { products.reduce(0) { $0 + max(0, $1.stock) } }
    var totalInventoryRetailValueCents: Int { products.reduce(0) { $0 + max(0, $1.stock) * $1.price } }
    
    func recentUnitsSold(for product: Product) -> Int {
        let cutoff = Calendar.current.date(byAdding: .day, value: -max(1, settings.buyDemandWindowDays), to: Date()) ?? Date.distantPast
        return sales
            .filter { $0.date >= cutoff }
            .reduce(0) { acc, sale in
                acc + sale.lines.filter { $0.name == product.name }.reduce(0) { $0 + $1.qty }
            }
    }
    
    func buySuggestion(for product: Product) -> BuySuggestionItem? {
        let recentSold = recentUnitsSold(for: product)
        let bufferMultiplier = 1.0 + (Double(max(0, settings.buyBufferPercent)) / 100.0)
        let demandTarget = Int((Double(recentSold) * bufferMultiplier).rounded(.up))
        let baseTarget = max(1, product.targetStock)
        let recommendedTarget = max(baseTarget, demandTarget)
        
        guard product.stock <= settings.lowStock || product.stock < recommendedTarget else {
            return nil
        }
        let buyQty = max(0, recommendedTarget - product.stock)
        guard buyQty > 0 else { return nil }
        
        let unitCost = product.costCents > 0 ? product.costCents : Int((Double(product.price) * 0.45).rounded())
        let priority: String
        if product.stock == 0 {
            priority = "Out of Stock"
        } else if product.stock <= settings.lowStock {
            priority = "Low Stock"
        } else {
            priority = "Restock to Target"
        }
        return BuySuggestionItem(
            product: product,
            recentSoldQty: recentSold,
            recommendedTarget: recommendedTarget,
            buyQty: buyQty,
            estCostCents: buyQty * unitCost,
            estRetailCents: buyQty * product.price,
            priorityLabel: priority
        )
    }
    
    var buySuggestions: [BuySuggestionItem] {
        products.compactMap { buySuggestion(for: $0) }
            .sorted { lhs, rhs in
                if lhs.product.stock == 0 && rhs.product.stock != 0 { return true }
                if lhs.product.stock != 0 && rhs.product.stock == 0 { return false }
                return lhs.buyQty > rhs.buyQty
            }
    }
    
    var totalSuggestedBuyUnits: Int { buySuggestions.reduce(0) { $0 + $1.buyQty } }
    var totalSuggestedBuyCostCents: Int { buySuggestions.reduce(0) { $0 + $1.estCostCents } }
    var totalSuggestedBuyRetailCents: Int { buySuggestions.reduce(0) { $0 + $1.estRetailCents } }
    
    func applySuggestedBuy(for sku: String, customQty: Int? = nil) {
        guard let idx = products.firstIndex(where: { $0.sku == sku }) else { return }
        let qty = customQty ?? (buySuggestion(for: products[idx])?.buyQty ?? 0)
        guard qty > 0 else { return }
        products[idx].stock += qty
        products[idx].updatedAt = Date()
        save()
        notify("Restocked +\(qty) \(products[idx].name).")
        triggerHaptic(.medium)
    }
    
    func applySuggestedBuyAll() {
        let items = buySuggestions
        guard !items.isEmpty else { return }
        var totalAdded = 0
        let now = Date()
        for item in items {
            if let idx = products.firstIndex(where: { $0.sku == item.product.sku }) {
                products[idx].stock += item.buyQty
                products[idx].updatedAt = now
                totalAdded += item.buyQty
            }
        }
        save()
        notify("Applied Buy List: +\(totalAdded) units across \(items.count) items.")
        triggerHaptic(.heavy)
    }
    
    func buyListShareText() -> String {
        let items = buySuggestions
        guard !items.isEmpty else { return "\(settings.storeName) Buy List: All stock levels look good!" }
        var lines: [String] = ["\(settings.storeName) — Suggested Buy List", ""]
        for item in items {
            lines.append("• \(item.product.name) (SKU \(item.product.sku)): Buy +\(item.buyQty) [Have \(item.product.stock) -> Target \(item.recommendedTarget)] • Est. Cost \(formatMoney(item.estCostCents))")
        }
        lines.append("")
        lines.append("Total Units to Buy: \(totalSuggestedBuyUnits)")
        lines.append("Estimated Wholesale Cost: \(formatMoney(totalSuggestedBuyCostCents))")
        lines.append("Estimated Retail Value: \(formatMoney(totalSuggestedBuyRetailCents))")
        return lines.joined(separator: "\n")
    }
    
    // MARK: - Analytics & Closeout Archive
    
    var allSoldItemsRanked: [(name: String, qty: Int, revenueCents: Int)] {
        var qtyMap: [String: Int] = [:]
        var revMap: [String: Int] = [:]
        for sale in sales {
            for line in sale.lines {
                qtyMap[line.name, default: 0] += line.qty
                revMap[line.name, default: 0] += line.qty * line.price
            }
        }
        return qtyMap.keys
            .sorted { (qtyMap[$0] ?? 0) > (qtyMap[$1] ?? 0) }
            .map { ($0, qtyMap[$0] ?? 0, revMap[$0] ?? 0) }
    }
    
    func addStock(sku: String, amount: Int) {
        guard amount > 0, let idx = products.firstIndex(where: { $0.sku == sku }) else { return }
        products[idx].stock += amount
        products[idx].updatedAt = Date()
        save()
    }
    
    func adjustStock(sku: String, delta: Int) {
        guard let idx = products.firstIndex(where: { $0.sku == sku }) else { return }
        products[idx].stock = max(0, products[idx].stock + delta)
        products[idx].updatedAt = Date()
        save()
    }
    
    func addProduct(name: String, priceCents: Int, costCents: Int = 0, stock: Int, barcode: String, targetStock: Int? = nil) -> String? {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBarcode = barcode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return "Product name is required." }
        let nextSKU = String((products.compactMap { Int($0.sku) }.max() ?? 1000) + 1)
        products.append(Product(
            sku: nextSKU,
            name: cleanName,
            price: max(0, priceCents),
            costCents: max(0, costCents),
            stock: max(0, stock),
            barcode: cleanBarcode,
            targetStock: max(0, targetStock ?? settings.defaultTargetStock),
            updatedAt: Date()
        ))
        save()
        return nil
    }
    
    func updateProduct(_ updated: Product) -> String? {
        let cleanName = updated.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return "Product name is required." }
        guard let idx = products.firstIndex(where: { $0.sku == updated.sku }) else { return "Product not found." }
        var copy = updated
        copy.name = cleanName
        copy.barcode = updated.barcode.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.price = max(0, copy.price)
        copy.costCents = max(0, copy.costCents)
        copy.stock = max(0, copy.stock)
        copy.targetStock = max(0, copy.targetStock)
        copy.updatedAt = Date()
        products[idx] = copy
        save()
        return nil
    }
    
    func moveProducts(from source: IndexSet, to destination: Int) {
        products.move(fromOffsets: source, toOffset: destination)
        save()
    }
    
    func deleteProducts(at offsets: IndexSet) {
        for idx in offsets { cart[products[idx].sku] = nil }
        products.remove(atOffsets: offsets)
        save()
    }
    
    func resetToStarterProducts() {
        products = StarterCatalog.products
        cart = [:]
        save()
        notify("Restored 12 starter products.")
    }
    
    var openDaySales: [Sale] {
        sales.filter { sale in
            let isToday = Calendar.current.isDateInToday(sale.date)
            if let lastClosed = lastCloseoutDate { return isToday && sale.date > lastClosed }
            return isToday
        }
    }
    
    var todayOrderCount: Int { openDaySales.count }
    var todayItemsSold: Int { openDaySales.reduce(0) { $0 + $1.lines.reduce(0) { $0 + $1.qty } } }
    var todayPreTaxRevenue: Int { openDaySales.reduce(0) { $0 + $1.subtotal } }
    var todayTaxCollected: Int { openDaySales.reduce(0) { $0 + $1.tax } }
    var todayCashSales: Int { openDaySales.filter { !$0.card }.reduce(0) { $0 + $1.total } }
    var todayCardSales: Int { openDaySales.filter { $0.card }.reduce(0) { $0 + $1.total } }
    var todayTotalRevenue: Int { openDaySales.reduce(0) { $0 + $1.total } }
    
    @discardableResult
    func performEndOfDayCloseout(countedCashCents: Int?) -> DailyCloseout {
        let currentSales = openDaySales
        let expectedCash = todayCashSales
        let diff: Int? = countedCashCents.map { $0 - expectedCash }
        let nextID = (closeouts.map { $0.id }.max() ?? 0) + 1
        let now = Date()
        let snapshot = DailyCloseout(
            id: nextID,
            closedAt: now,
            orderCount: todayOrderCount,
            itemsSold: todayItemsSold,
            preTaxRevenue: todayPreTaxRevenue,
            taxCollected: todayTaxCollected,
            cashSales: expectedCash,
            cardSales: todayCardSales,
            totalRevenue: todayTotalRevenue,
            countedCash: countedCashCents,
            cashDifference: diff,
            sales: currentSales
        )
        closeouts.insert(snapshot, at: 0)
        lastCloseoutDate = now
        save()
        notify("Closed out shift #\(nextID) and archived report.")
        return snapshot
    }
    
    func clearCloseoutArchive() {
        closeouts.removeAll()
        save()
        notify("Cleared closeout archive.")
        triggerHaptic(.medium)
    }
    
    func deleteCloseout(at offsets: IndexSet) {
        closeouts.remove(atOffsets: offsets)
        save()
    }
    
    // MARK: - Calendar / Schedule / Daily Revenue
    
    func entries(on date: Date) -> [ScheduleEntry] {
        scheduleEntries
            .filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            .sorted { $0.date < $1.date }
    }
    
    func sales(on date: Date) -> [Sale] {
        sales
            .filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            .sorted { $0.date > $1.date }
    }
    
    func revenueCents(on date: Date) -> Int {
        sales.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            .reduce(0) { $0 + $1.total }
    }
    
    func addScheduleEntry(date: Date, title: String, kind: ScheduleKind = .shift, notes: String = "", reminderMinutesBefore: Int? = nil) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let entry = ScheduleEntry(
            date: date,
            title: trimmed,
            kind: kind,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            reminderMinutesBefore: reminderMinutesBefore
        )
        scheduleEntries.append(entry)
        if let mins = reminderMinutesBefore { NotificationHelper.scheduleReminder(for: entry, minutesBefore: mins) }
        save()
    }
    
    func removeScheduleEntry(id: UUID) {
        NotificationHelper.cancelReminder(for: id)
        scheduleEntries.removeAll { $0.id == id }
        save()
    }
    

    // MARK: - 7-Day Revenue & Expense/Tax Helpers
    
    func last7CalendarDaysRevenue(referenceDate: Date = Date()) -> [(dayStart: Date, label: String, revenueCents: Int)] {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: referenceDate)
        var totalsByDay: [Date: Int] = [:]
        for sale in sales {
            let d = cal.startOfDay(for: sale.date)
            totalsByDay[d, default: 0] += sale.total
        }
        
        let weekdayFmt = DateFormatter()
        weekdayFmt.dateFormat = "EEE"
        let monthDayFmt = DateFormatter()
        monthDayFmt.dateFormat = "MMM d"
        
        func ordinalSuffix(_ day: Int) -> String {
            let mod100 = day % 100
            if mod100 >= 11 && mod100 <= 13 { return "th" }
            switch day % 10 {
            case 1: return "st"
            case 2: return "nd"
            case 3: return "rd"
            default: return "th"
            }
        }
        
        var result: [(dayStart: Date, label: String, revenueCents: Int)] = []
        for offset in (-6)...0 {
            let dayDate = cal.date(byAdding: .day, value: offset, to: todayStart) ?? todayStart
            let dayNum = cal.component(.day, from: dayDate)
            let wk = weekdayFmt.string(from: dayDate).lowercased()
            let md = monthDayFmt.string(from: dayDate)
            let label = "\(wk), \(md)\(ordinalSuffix(dayNum))"
            result.append((dayStart: dayDate, label: label, revenueCents: totalsByDay[dayDate, default: 0]))
        }
        return result
    }
    
    var totalExpenseAndTaxCents: Int {
        expenseTaxItems.reduce(0) { $0 + $1.calculatedTotalCents }
    }
    
    func netRevenueAfterExpenses(grossRevenueCents: Int) -> Int {
        grossRevenueCents - totalExpenseAndTaxCents
    }
    
    func updateExpenseTaxItem(id: UUID, name: String, category: String, amountCents: Int, ratePercent: Double, isEnabled: Bool) {
        guard let idx = expenseTaxItems.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            expenseTaxItems[idx].name = trimmed
        }
        expenseTaxItems[idx].category = category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "General" : category.trimmingCharacters(in: .whitespacesAndNewlines)
        expenseTaxItems[idx].amountCents = max(0, amountCents)
        expenseTaxItems[idx].ratePercent = max(0.0, ratePercent)
        expenseTaxItems[idx].isEnabled = isEnabled
        save()
    }
    
    func addExpenseTaxItem(name: String, category: String, amountCents: Int, ratePercent: Double = 0.0) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let item = ExpenseTaxItem(
            name: trimmed,
            category: category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Other" : category.trimmingCharacters(in: .whitespacesAndNewlines),
            amountCents: max(0, amountCents),
            ratePercent: max(0.0, ratePercent),
            isEnabled: true
        )
        expenseTaxItems.append(item)
        save()
    }
    
    func removeExpenseTaxItems(at offsets: IndexSet) {
        expenseTaxItems.remove(atOffsets: offsets)
        save()
    }
    
    func resetExpenseTaxDefaults() {
        expenseTaxItems = DefaultExpenseCatalog.makeDefaultItems()
        save()
    }

    func exportJSONFileURL() -> URL? {
        save(triggerCloudPush: false)
        let safeName = settings.storeName.replacingOccurrences(of: " ", with: "-")
        let exportURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName)-Backup.json")
        try? FileManager.default.removeItem(at: exportURL)
        try? FileManager.default.copyItem(at: activeFileURL, to: exportURL)
        return FileManager.default.fileExists(atPath: exportURL.path) ? exportURL : nil
    }

    func exportSalesCSVFileURL() -> URL? {
        var combinedSales: [Sale] = []
        var seenIDs = Set<Int>()
        
        for closeout in closeouts {
            for sale in closeout.sales where !seenIDs.contains(sale.id) {
                seenIDs.insert(sale.id)
                combinedSales.append(sale)
            }
        }
        for sale in sales where !seenIDs.contains(sale.id) {
            seenIDs.insert(sale.id)
            combinedSales.append(sale)
        }
        combinedSales.sort { $0.date < $1.date }
        
        func csvEscape(_ value: String) -> String {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        
        let df = ISO8601DateFormatter()
        df.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime]
        
        var rows: [String] = [
            "Order ID,Date & Time,Payment Method,Items Sold,Subtotal,Tax,Total,Amount Paid,Change Given"
        ]
        
        for sale in combinedSales {
            let itemsSummary = sale.lines
                .map { "\($0.qty)x \($0.name)" }
                .joined(separator: "; ")
            let row = [
                "\(sale.id)",
                csvEscape(df.string(from: sale.date)),
                sale.card ? "Card" : "Cash",
                csvEscape(itemsSummary),
                MoneyHelper.dollarsString(sale.subtotal),
                MoneyHelper.dollarsString(sale.tax),
                MoneyHelper.dollarsString(sale.total),
                MoneyHelper.dollarsString(sale.paid),
                MoneyHelper.dollarsString(sale.change)
            ].joined(separator: ",")
            rows.append(row)
        }
        
        let csvString = rows.joined(separator: "\n")
        let safeName = settings.storeName.replacingOccurrences(of: " ", with: "-")
        let exportURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safeName)-All-Sales.csv")
        
        do {
            try? FileManager.default.removeItem(at: exportURL)
            try csvString.write(to: exportURL, atomically: true, encoding: .utf8)
            return exportURL
        } catch {
            notify("Failed to export sales CSV.", isError: true)
            return nil
        }
    }
}
