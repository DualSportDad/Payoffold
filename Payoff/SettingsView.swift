import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: POSStore
    
    // Store & Receipt
    @State private var storeName: String = ""
    @State private var storeSubtitle: String = ""
    @State private var receiptFooter: String = ""
    @State private var currencySymbol: String = "$"
    @State private var appearanceMode: AppearanceMode = .system
    
    // Tax & Cash
    @State private var taxModeIsPercent: Bool = false
    @State private var flatTaxText: String = ""
    @State private var taxPercentText: String = "5.0"
    @State private var roundChangeText: String = ""
    
    // Inventory & Buy Suggestions
    @State private var lowStockText: String = ""
    @State private var defaultTargetText: String = ""
    @State private var buyDemandWindowText: String = "14"
    @State private var buyBufferPercentText: String = "20"
    
    // Register & Security
    @State private var enableHaptics: Bool = true
    @State private var autoPrintOrShareReceipt: Bool = false
    @State private var managerPIN: String = ""
    
    // Cloud Sync
    @State private var syncEnabled: Bool = false
    @State private var syncEndpoint: String = ""
    @State private var syncApiKey: String = ""
    @State private var syncStoreCode: String = "payoff-main"
    @State private var syncIntervalText: String = "10"
    
    @State private var exportURLs: [Any]? = nil
    @State private var savedToast: Bool = false
    @State private var showingResetAlert: Bool = false
    @State private var showingNewStoreSheet: Bool = false
    @State private var storePendingDeletion: StoreProfile? = nil
    @State private var showingDeleteStoreAlert: Bool = false
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(store.stores) { profile in
                        Button {
                            if profile.id != store.activeStoreID {
                                store.switchStore(to: profile.id)
                                loadFromStore()
                            }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile.name)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    Text("Room: \(profile.roomCode)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if profile.id == store.activeStoreID {
                                    Label("Active", systemImage: "checkmark.circle.fill")
                                        .font(.caption.bold())
                                        .foregroundStyle(.green)
                                }
                                if store.stores.count > 1 {
                                    Button(role: .destructive) {
                                        storePendingDeletion = profile
                                        showingDeleteStoreAlert = true
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            let target = store.stores[idx]
                            if target.id != store.activeStoreID {
                                store.deleteStore(id: target.id)
                            }
                        }
                    }
                    
                    Button {
                        showingNewStoreSheet = true
                    } label: {
                        Label("Add New Store...", systemImage: "plus.circle.fill")
                            .fontWeight(.semibold)
                    }
                } header: {
                    Text("Stores")
                } footer: {
                    Text("Each store has its own separate products, inventory, sales history, schedule, and cloud sync room.")
                }
                
                Section("Appearance") {
                    Picker("Theme", selection: $appearanceMode) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: appearanceMode) { newMode in
                        store.settings.appearanceMode = newMode
                        store.save(triggerCloudPush: false)
                    }
                }
                
                Section("Store & Receipt Branding") {
                    TextField("Store Name", text: $storeName)
                    TextField("Tagline / Subtitle", text: $storeSubtitle)
                    TextField("Receipt Footer Message", text: $receiptFooter)
                    HStack {
                        Text("Currency Symbol")
                        Spacer()
                        TextField("$", text: $currencySymbol)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 60)
                    }
                    HStack {
                        Text("Register Device ID")
                        Spacer()
                        Text(store.deviceID)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
                
                Section("Tax & Cash Drawer") {
                    Picker("Tax Mode", selection: $taxModeIsPercent) {
                        Text("Flat Fee").tag(false)
                        Text("Percentage (%)").tag(true)
                    }
                    .pickerStyle(.segmented)
                    
                    if taxModeIsPercent {
                        HStack {
                            Text("Sales Tax Rate (%)")
                            Spacer()
                            TextField("5.0", text: $taxPercentText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 80)
                        }
                    } else {
                        HStack {
                            Text("Flat Tax Per Order (\(currencySymbol))")
                            Spacer()
                            TextField("0.25", text: $flatTaxText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 80)
                        }
                    }
                    
                    HStack {
                        Text("Round Cash Change To (cents)")
                        Spacer()
                        TextField("5", text: $roundChangeText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                }
                
                Section("Inventory & Buy Suggestions") {
                    HStack {
                        Text("Low Stock Warning Threshold")
                        Spacer()
                        TextField("5", text: $lowStockText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 70)
                    }
                    HStack {
                        Text("Default Item Target Stock")
                        Spacer()
                        TextField("15", text: $defaultTargetText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 70)
                    }
                    HStack {
                        Text("Sales Lookback Window (days)")
                        Spacer()
                        TextField("14", text: $buyDemandWindowText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 70)
                    }
                    HStack {
                        Text("Buy Safety Buffer (%)")
                        Spacer()
                        TextField("20", text: $buyBufferPercentText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 70)
                    }
                }
                
                Section("Reports & Expense Calculator") {
                    Toggle("Show Expense & Tax Calculator in Reports", isOn: Binding(
                        get: { store.showExpenseTaxCalculator },
                        set: { newVal in
                            store.showExpenseTaxCalculator = newVal
                            store.save(triggerCloudPush: false)
                        }
                    ))
                }
                
                Section("Register Behavior & Security") {
                    Toggle("Haptic Tap Feedback", isOn: $enableHaptics)
                    Toggle("Prompt Receipt Share After Sale", isOn: $autoPrintOrShareReceipt)
                    SecureField("Manager PIN (Optional)", text: $managerPIN)
                        .keyboardType(.numberPad)
                }
                
                Section {
                    Toggle("Enable Multi-Device Cloud Sync", isOn: $syncEnabled)
                    if syncEnabled {
                        TextField("Backend Endpoint URL", text: $syncEndpoint)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                        SecureField("API Key / Bearer Token", text: $syncApiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Store Room Code", text: $syncStoreCode)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        HStack {
                            Text("Auto-Sync Interval (sec)")
                            Spacer()
                            TextField("10", text: $syncIntervalText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 70)
                        }
                        HStack {
                            Text("Sync Status")
                            Spacer()
                            Text(store.syncStatusText)
                                .font(.caption)
                                .foregroundStyle(store.syncErrorText == nil ? .green : .orange)
                        }
                        if let err = store.syncErrorText {
                            Text(err)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                        Button {
                            applySettings()
                            Task { await store.syncNow(pushFirst: false) }
                        } label: {
                            HStack {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                Text(store.isSyncing ? "Syncing..." : "Sync Now")
                            }
                        }
                        .disabled(store.isSyncing)
                    }
                } header: {
                    Text("Multi-Device Cloud Sync")
                }
                
                Section {
                    Button {
                        applySettings()
                    } label: {
                        HStack {
                            Spacer()
                            Text(savedToast ? "Saved!" : "Save All Settings")
                                .fontWeight(.semibold)
                            Spacer()
                        }
                    }
                }
                
                Section("Data & Backups") {
                    Button("Export Full JSON Backup") {
                        if let url = store.exportJSONFileURL() { exportURLs = [url] }
                    }
                    Button("Reset to 12 Starter Products", role: .destructive) {
                        showingResetAlert = true
                    }
                }
            }
            .navigationTitle("Settings")
            .onAppear(perform: loadFromStore)
            .alert("Reset Starter Catalog?", isPresented: $showingResetAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Reset Products", role: .destructive) {
                    store.resetToStarterProducts()
                }
            } message: {
                Text("This will replace your current product list with the 12 default items.")
            }
            .sheet(isPresented: $showingNewStoreSheet, onDismiss: loadFromStore) {
                NewStoreSetupSheet()
            }
            .alert(
                "Delete Store?",
                isPresented: $showingDeleteStoreAlert,
                presenting: storePendingDeletion
            ) { target in
                Button("Delete", role: .destructive) {
                    store.deleteStore(id: target.id)
                    loadFromStore()
                    storePendingDeletion = nil
                }
                Button("Cancel", role: .cancel) {
                    storePendingDeletion = nil
                }
            } message: { target in
                Text("This permanently deletes \"\(target.name)\" and its local products, sales, and schedule data.")
            }
            .sheet(isPresented: Binding(get: { exportURLs != nil }, set: { if !$0 { exportURLs = nil } })) {
                if let items = exportURLs { ShareSheet(items: items) }
            }
        }
    }
    
    private func loadFromStore() {
        storeName = store.settings.storeName
        storeSubtitle = store.settings.storeSubtitle
        receiptFooter = store.settings.receiptFooter
        currencySymbol = store.settings.currencySymbol
        appearanceMode = store.settings.appearanceMode
        
        taxModeIsPercent = store.settings.taxModeIsPercent
        flatTaxText = MoneyHelper.dollarsString(store.settings.flatTax)
        taxPercentText = String(format: "%.2f", store.settings.taxPercent)
        roundChangeText = String(store.settings.roundChangeTo)
        
        lowStockText = String(store.settings.lowStock)
        defaultTargetText = String(store.settings.defaultTargetStock)
        buyDemandWindowText = String(store.settings.buyDemandWindowDays)
        buyBufferPercentText = String(store.settings.buyBufferPercent)
        
        enableHaptics = store.settings.enableHaptics
        autoPrintOrShareReceipt = store.settings.autoPrintOrShareReceipt
        managerPIN = store.settings.managerPIN
        
        syncEnabled = store.settings.cloudSync.isEnabled
        syncEndpoint = store.settings.cloudSync.endpointURL
        syncApiKey = store.settings.cloudSync.apiKey
        syncStoreCode = store.settings.cloudSync.storeCode
        syncIntervalText = String(store.settings.cloudSync.autoSyncIntervalSeconds)
    }
    
    private func applySettings() {
        let trimmed = storeName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { store.settings.storeName = trimmed }
        store.settings.storeSubtitle = storeSubtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        store.settings.receiptFooter = receiptFooter.trimmingCharacters(in: .whitespacesAndNewlines)
        let sym = currencySymbol.trimmingCharacters(in: .whitespacesAndNewlines)
        store.settings.currencySymbol = sym.isEmpty ? "$" : String(sym.prefix(3))
        store.settings.appearanceMode = appearanceMode
        
        store.settings.taxModeIsPercent = taxModeIsPercent
        if let tax = MoneyHelper.parseCents(flatTaxText) { store.settings.flatTax = max(0, tax) }
        if let pct = Double(taxPercentText), pct >= 0 { store.settings.taxPercent = pct }
        if let rnd = Int(roundChangeText), rnd >= 1 { store.settings.roundChangeTo = rnd }
        
        if let low = Int(lowStockText), low >= 0 { store.settings.lowStock = low }
        if let target = Int(defaultTargetText), target >= 1 { store.settings.defaultTargetStock = target }
        if let days = Int(buyDemandWindowText), days >= 1 { store.settings.buyDemandWindowDays = days }
        if let buf = Int(buyBufferPercentText), buf >= 0 { store.settings.buyBufferPercent = buf }
        
        store.settings.enableHaptics = enableHaptics
        store.settings.autoPrintOrShareReceipt = autoPrintOrShareReceipt
        store.settings.managerPIN = managerPIN.trimmingCharacters(in: .whitespacesAndNewlines)
        
        store.settings.cloudSync.isEnabled = syncEnabled
        store.settings.cloudSync.endpointURL = syncEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        store.settings.cloudSync.apiKey = syncApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCode = syncStoreCode.trimmingCharacters(in: .whitespacesAndNewlines)
        store.settings.cloudSync.storeCode = cleanCode.isEmpty ? "payoff-main" : cleanCode
        if let interval = Int(syncIntervalText), interval >= 5 {
            store.settings.cloudSync.autoSyncIntervalSeconds = interval
        }
        
        store.save()
        store.restartSyncTimer()
        store.notify("Settings saved.")
        savedToast = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { savedToast = false }
    }
}

struct NewStoreSetupSheet: View {
    @EnvironmentObject var store: POSStore
    @Environment(\.dismiss) private var dismiss
    
    @State private var name: String = ""
    @State private var subtitle: String = ""
    @State private var receiptFooter: String = ""
    @State private var currencySymbol: String = "$"
    @State private var roomCode: String = ""
    @State private var roomCodeEditedManually: Bool = false
    @State private var copyCloudCredentials: Bool = true
    
    @State private var taxModeIsPercent: Bool = false
    @State private var flatTaxText: String = "0.25"
    @State private var taxPercentText: String = "5.0"
    @State private var lowStockText: String = "5"
    @State private var defaultTargetText: String = "15"
    
    @State private var selectedPreset: StorePreset = .blank
    @State private var customProducts: [Product] = []
    @State private var newProdName: String = ""
    @State private var newProdPrice: String = ""
    @State private var newProdStock: String = "10"
    @State private var newProdTarget: String = "15"
    
    var body: some View {
        NavigationStack {
            Form {
                Section("1. Store Identity & Sync Room") {
                    TextField("Store Name (e.g. North Campus Stand)", text: $name)
                        .onChange(of: name) { newVal in
                            if !roomCodeEditedManually {
                                roomCode = newVal
                                    .lowercased()
                                    .trimmingCharacters(in: .whitespacesAndNewlines)
                                    .replacingOccurrences(of: " ", with: "-")
                            }
                        }
                    TextField("Tagline / Subtitle (Optional)", text: $subtitle)
                    TextField("Receipt Footer Message", text: $receiptFooter)
                    HStack {
                        Text("Currency Symbol")
                        Spacer()
                        TextField("$", text: $currencySymbol)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 60)
                    }
                    TextField("Cloud Sync Room Code", text: $roomCode)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: roomCode) { _ in
                            roomCodeEditedManually = true
                        }
                    if store.settings.cloudSync.isEnabled {
                        Toggle("Use Current Supabase URL & Key", isOn: $copyCloudCredentials)
                    }
                }
                
                Section("2. Tax & Inventory Defaults") {
                    Picker("Tax Mode", selection: $taxModeIsPercent) {
                        Text("Flat Fee").tag(false)
                        Text("Percentage (%)").tag(true)
                    }
                    .pickerStyle(.segmented)
                    
                    if taxModeIsPercent {
                        HStack {
                            Text("Sales Tax Rate (%)")
                            Spacer()
                            TextField("5.0", text: $taxPercentText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 80)
                        }
                    } else {
                        HStack {
                            Text("Flat Tax Per Order (\(currencySymbol))")
                            Spacer()
                            TextField("0.25", text: $flatTaxText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 80)
                        }
                    }
                    
                    HStack {
                        Text("Low Stock Threshold")
                        Spacer()
                        TextField("5", text: $lowStockText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 70)
                    }
                    HStack {
                        Text("Default Target Stock")
                        Spacer()
                        TextField("15", text: $defaultTargetText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 70)
                    }
                }
                
                Section("3. Starter Product Catalog") {
                    Picker("Starter Preset", selection: $selectedPreset) {
                        ForEach(StorePreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                    .onChange(of: selectedPreset) { preset in
                        customProducts = preset.makeProducts(currentProducts: store.products)
                    }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Quick-Add Custom Product")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        HStack {
                            TextField("Item Name", text: $newProdName)
                            TextField("Price", text: $newProdPrice)
                                .keyboardType(.decimalPad)
                                .frame(width: 70)
                        }
                        HStack {
                            TextField("Stock", text: $newProdStock)
                                .keyboardType(.numberPad)
                            TextField("Target", text: $newProdTarget)
                                .keyboardType(.numberPad)
                            Button("Add Item") {
                                guard let priceCents = MoneyHelper.parseCents(newProdPrice) else { return }
                                let clean = newProdName.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !clean.isEmpty else { return }
                                let nextSKU = String((customProducts.compactMap { Int($0.sku) }.max() ?? 4000) + 1)
                                customProducts.append(Product(
                                    sku: nextSKU,
                                    name: clean,
                                    price: priceCents,
                                    costCents: 0,
                                    stock: max(0, Int(newProdStock) ?? 10),
                                    barcode: "",
                                    targetStock: max(0, Int(newProdTarget) ?? 15),
                                    updatedAt: Date()
                                ))
                                newProdName = ""
                                newProdPrice = ""
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(newProdName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || MoneyHelper.parseCents(newProdPrice) == nil)
                        }
                    }
                    .padding(.vertical, 4)
                    
                    if !customProducts.isEmpty {
                        ForEach(customProducts) { prod in
                            HStack {
                                Text(prod.name)
                                    .font(.subheadline)
                                Spacer()
                                Text("\(MoneyHelper.format(prod.price, symbol: currencySymbol)) • Stock \(prod.stock)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .onDelete { offsets in
                            customProducts.remove(atOffsets: offsets)
                        }
                    }
                }
            }
            .navigationTitle("New Store Setup")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create Store") {
                        store.createNewStore(
                            name: name,
                            subtitle: subtitle,
                            receiptFooter: receiptFooter,
                            currencySymbol: currencySymbol,
                            taxModeIsPercent: taxModeIsPercent,
                            flatTaxCents: MoneyHelper.parseCents(flatTaxText) ?? 25,
                            taxPercent: Double(taxPercentText) ?? 5.0,
                            lowStock: Int(lowStockText) ?? 5,
                            defaultTargetStock: Int(defaultTargetText) ?? 15,
                            roomCode: roomCode,
                            copyCloudCredentials: copyCloudCredentials,
                            initialProducts: customProducts
                        )
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
