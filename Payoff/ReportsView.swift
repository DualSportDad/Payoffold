import SwiftUI

struct ReportsView: View {
    @EnvironmentObject var store: POSStore
    @State private var selectedSegment: Int = 0
    @State private var showingEndOfDaySheet = false
    @State private var showingClearArchiveAlert = false
    @State private var editingItem: ExpenseTaxItem? = nil
    @State private var showingAddExpenseSheet = false
    
    private var sevenDayGrossCents: Int {
        store.last7CalendarDaysRevenue().reduce(0) { $0 + $1.revenueCents }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Report Mode", selection: $selectedSegment) {
                    Text("Summary").tag(0)
                    Text("Charts").tag(1)
                    Text("Archive (\(store.closeouts.count))").tag(2)
                }
                .pickerStyle(.segmented)
                .padding()
                
                if selectedSegment == 1 {
                    ChartsSectionView()
                } else if selectedSegment == 2 {
                    CloseoutArchiveView(showingClearAlert: $showingClearArchiveAlert)
                } else {
                    List {
                        Section("Open Shift Summary") {
                            ReportRow(label: "Orders", value: "\(store.todayOrderCount)")
                            ReportRow(label: "Items Sold", value: "\(store.todayItemsSold)")
                            ReportRow(label: "Revenue (pre-tax)", value: store.formatMoney(store.todayPreTaxRevenue))
                            ReportRow(label: "Tax Collected", value: store.formatMoney(store.todayTaxCollected))
                            ReportRow(label: "Cash Sales", value: store.formatMoney(store.todayCashSales))
                            ReportRow(label: "Card Sales", value: store.formatMoney(store.todayCardSales))
                            ReportRow(label: "Total Revenue", value: store.formatMoney(store.todayTotalRevenue))
                            Button("End of Day Closeout", role: .destructive) {
                                showingEndOfDaySheet = true
                            }
                        }
                        
                        if store.showExpenseTaxCalculator {
                            Section {
                                ForEach(store.expenseTaxItems) { item in
                                    Button {
                                        editingItem = item
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 6) {
                                                    Text(item.name)
                                                        .font(.subheadline.weight(.semibold))
                                                        .foregroundStyle(item.isEnabled ? .primary : .secondary)
                                                    Text(item.category)
                                                        .font(.caption2)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(Color.secondary.opacity(0.12))
                                                        .clipShape(Capsule())
                                                        .foregroundStyle(.secondary)
                                                }
                                                if item.ratePercent > 0 {
                                                    Text("Base \(store.formatMoney(item.amountCents)) + \(String(format: "%.1f", item.ratePercent))% tax")
                                                        .font(.caption2)
                                                        .foregroundStyle(.secondary)
                                                } else {
                                                    Text("Tap to edit amount or tax %")
                                                        .font(.caption2)
                                                        .foregroundStyle(.secondary)
                                                }
                                            }
                                            Spacer()
                                            Text(item.isEnabled ? store.formatMoney(item.calculatedTotalCents) : "Off")
                                                .font(.subheadline.bold())
                                                .foregroundStyle(item.isEnabled ? .orange : .secondary)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                                .onDelete(perform: store.removeExpenseTaxItems)
                                
                                Button {
                                    showingAddExpenseSheet = true
                                } label: {
                                    Label("Add Custom Expense or Tax", systemImage: "plus.circle.fill")
                                }
                                
                                Button("Reset Default Categories", role: .destructive) {
                                    store.resetExpenseTaxDefaults()
                                }
                                .font(.caption)
                            } header: {
                                Text("Expense & Tax Calculator")
                            } footer: {
                                Text("Includes Water, Gas, Heating, Electricity, Rent, Internet & Phone, Property & Business Tax, Sales / GST / HST Tax, Insurance, and Supplies & Payroll. Toggle on/off in Settings.")
                            }
                            
                            Section("Net Revenue After Expenses & Taxes") {
                                let expensesCents = store.totalExpenseAndTaxCents
                                let netShiftCents = store.netRevenueAfterExpenses(grossRevenueCents: store.todayTotalRevenue)
                                let net7DayCents = store.netRevenueAfterExpenses(grossRevenueCents: sevenDayGrossCents)
                                
                                ReportRow(label: "Open Shift Gross Revenue", value: store.formatMoney(store.todayTotalRevenue))
                                ReportRow(label: "Total Expenses & Taxes", value: "-\(store.formatMoney(expensesCents))")
                                HStack {
                                    Text("Net Revenue (Open Shift)")
                                        .font(.headline.bold())
                                    Spacer()
                                    Text(store.formatMoney(netShiftCents))
                                        .font(.headline.bold())
                                        .foregroundStyle(netShiftCents >= 0 ? .green : .red)
                                }
                                
                                Divider()
                                
                                ReportRow(label: "7-Day Gross Revenue", value: store.formatMoney(sevenDayGrossCents))
                                ReportRow(label: "Total Expenses & Taxes", value: "-\(store.formatMoney(expensesCents))")
                                HStack {
                                    Text("Net Revenue (7-Day)")
                                        .font(.subheadline.bold())
                                    Spacer()
                                    Text(store.formatMoney(net7DayCents))
                                        .font(.subheadline.bold())
                                        .foregroundStyle(net7DayCents >= 0 ? .green : .red)
                                }
                            }
                        }
                        
                        Section {
                            Button {
                                selectedSegment = 2
                            } label: {
                                HStack {
                                    Text("View Closeout Archive")
                                    Spacer()
                                    Text("\(store.closeouts.count)")
                                        .foregroundStyle(.secondary)
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            
                            if !store.closeouts.isEmpty {
                                Button(role: .destructive) {
                                    showingClearArchiveAlert = true
                                } label: {
                                    Label("Clear Archive (\(store.closeouts.count))", systemImage: "trash")
                                }
                            }
                        } header: {
                            Text("Archived Closeouts")
                        }
                    }
                }
            }
            .navigationTitle("Reports")
            .toolbar {
                if !store.closeouts.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .destructive) {
                            showingClearArchiveAlert = true
                        } label: {
                            Label("Clear Archive", systemImage: "trash")
                        }
                    }
                }
            }
            .alert("Clear Closeout Archive?", isPresented: $showingClearArchiveAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Clear Archive", role: .destructive) {
                    store.clearCloseoutArchive()
                }
            } message: {
                Text("This will permanently delete all \(store.closeouts.count) archived end-of-day closeout reports.")
            }
            .sheet(isPresented: $showingEndOfDaySheet) { EndOfDayCloseoutSheet() }
            .sheet(item: $editingItem) { item in
                ExpenseTaxEditorSheet(item: item)
            }
            .sheet(isPresented: $showingAddExpenseSheet) {
                ExpenseTaxEditorSheet(item: nil)
            }
        }
    }
}

struct ExpenseTaxEditorSheet: View {
    @EnvironmentObject var store: POSStore
    @Environment(\.dismiss) private var dismiss
    let item: ExpenseTaxItem?
    
    @State private var name: String = ""
    @State private var category: String = "Utilities"
    @State private var amountText: String = "0.00"
    @State private var rateText: String = "0.0"
    @State private var isEnabled: Bool = true
    
    private let categories = ["Utilities", "Occupancy", "Taxes", "Protection", "Operations", "Other"]
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Item Details") {
                    TextField("Name (e.g. Water, Gas, Heating, Electricity, Rent)", text: $name)
                    Picker("Category", selection: $category) {
                        ForEach(categories, id: \.self) { cat in
                            Text(cat).tag(cat)
                        }
                    }
                    Toggle("Include in Total & Net Revenue", isOn: $isEnabled)
                }
                
                Section("Amount & Optional Tax Rate") {
                    HStack {
                        Text("Amount (\(store.settings.currencySymbol))")
                        Spacer()
                        TextField("0.00", text: $amountText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 100)
                    }
                    HStack {
                        Text("Additional Tax / Surcharge (%)")
                        Spacer()
                        TextField("0.0", text: $rateText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                }
            }
            .navigationTitle(item == nil ? "Add Expense / Tax" : "Edit Expense / Tax")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let cents = MoneyHelper.parseCents(amountText) ?? 0
                        let rate = Double(rateText) ?? 0.0
                        if let existing = item {
                            store.updateExpenseTaxItem(
                                id: existing.id,
                                name: name,
                                category: category,
                                amountCents: cents,
                                ratePercent: rate,
                                isEnabled: isEnabled
                            )
                        } else {
                            store.addExpenseTaxItem(
                                name: name,
                                category: category,
                                amountCents: cents,
                                ratePercent: rate
                            )
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let existing = item {
                    name = existing.name
                    category = existing.category
                    amountText = MoneyHelper.dollarsString(existing.amountCents)
                    rateText = String(format: "%.1f", existing.ratePercent)
                    isEnabled = existing.isEnabled
                }
            }
        }
    }
}

struct CloseoutArchiveView: View {
    @EnvironmentObject var store: POSStore
    @Binding var showingClearAlert: Bool
    @State private var exportURLs: [Any]? = nil
    
    var body: some View {
        List {
            Section {
                Button {
                    if let url = store.exportSalesCSVFileURL() {
                        exportURLs = [url]
                    }
                } label: {
                    HStack {
                        Spacer()
                        Label("Export All Sales (Numbers / Excel)", systemImage: "tablecells.badge.ellipsis")
                            .fontWeight(.semibold)
                        Spacer()
                    }
                }
            }
            
            if store.closeouts.isEmpty {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "archivebox")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("No Archived Closeouts")
                            .font(.headline)
                        Text("Run an End of Day Closeout from the Summary tab to archive a shift report.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                }
            } else {
                Section {
                    Button(role: .destructive) {
                        showingClearAlert = true
                    } label: {
                        HStack {
                            Spacer()
                            Label("Clear All Archived Closeouts (\(store.closeouts.count))", systemImage: "trash.fill")
                                .fontWeight(.semibold)
                            Spacer()
                        }
                    }
                }
                
                Section("Saved Shift Reports") {
                    ForEach(store.closeouts) { closeout in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Closeout #\(closeout.id)")
                                    .font(.headline)
                                Spacer()
                                Text(closeout.closedAt, style: .date)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(closeout.closedAt, style: .time)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            HStack {
                                Text("\(closeout.orderCount) orders • \(closeout.itemsSold) items")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(store.formatMoney(closeout.totalRevenue))
                                    .font(.subheadline.bold())
                            }
                            HStack(spacing: 12) {
                                Text("Cash: \(store.formatMoney(closeout.cashSales))")
                                Text("Card: \(store.formatMoney(closeout.cardSales))")
                                if let diff = closeout.cashDifference {
                                    Text("Drawer Diff: \(store.formatMoney(diff))")
                                        .foregroundStyle(diff == 0 ? .green : .orange)
                                }
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                    .onDelete(perform: store.deleteCloseout)
                }
            }
        }
        .sheet(isPresented: Binding(get: { exportURLs != nil }, set: { if !$0 { exportURLs = nil } })) {
            if let items = exportURLs {
                ShareSheet(items: items)
            }
        }
    }
}

struct EndOfDayCloseoutSheet: View {
    @EnvironmentObject var store: POSStore
    @Environment(\.dismiss) private var dismiss
    @State private var countedCashInput: String = ""
    
    var body: some View {
        NavigationStack {
            Form {
                ReportRow(label: "Expected Cash", value: store.formatMoney(store.todayCashSales))
                TextField("Actual Counted Cash (\(store.settings.currencySymbol))", text: $countedCashInput).keyboardType(.decimalPad)
                Button("Confirm Closeout", role: .destructive) {
                    store.performEndOfDayCloseout(countedCashCents: MoneyHelper.parseCents(countedCashInput))
                    dismiss()
                }
            }
            .navigationTitle("End of Day")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }
}

struct ReportRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack { Text(label); Spacer(); Text(value).fontWeight(.semibold) }
    }
}
