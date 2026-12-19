import Foundation
import SwiftUI

struct StoreProfile: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var roomCode: String
    var createdAt: Date = Date()
}

enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "dark"
    
    var id: String { rawValue }
    
    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
    
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum StorePreset: String, CaseIterable, Identifiable {
    case blank = "Blank Store"
    case snackBar = "Snack & Drink Bar (12 items)"
    case cafe = "Cafe & Bakery (8 items)"
    case retail = "Retail & Merch (6 items)"
    case copyCurrent = "Copy Current Store Products"
    
    var id: String { rawValue }
    
    func makeProducts(currentProducts: [Product]) -> [Product] {
        let now = Date()
        switch self {
        case .blank:
            return []
        case .snackBar:
            return StarterCatalog.products.map {
                var p = $0
                p.updatedAt = now
                return p
            }
        case .cafe:
            return [
                Product(sku: "2001", name: "Drip Coffee", price: 300, costCents: 65, stock: 40, barcode: "", targetStock: 40, updatedAt: now),
                Product(sku: "2002", name: "Iced Latte", price: 475, costCents: 135, stock: 30, barcode: "", targetStock: 30, updatedAt: now),
                Product(sku: "2003", name: "Matcha Latte", price: 525, costCents: 160, stock: 25, barcode: "", targetStock: 25, updatedAt: now),
                Product(sku: "2004", name: "Butter Croissant", price: 375, costCents: 140, stock: 18, barcode: "", targetStock: 20, updatedAt: now),
                Product(sku: "2005", name: "Blueberry Muffin", price: 350, costCents: 120, stock: 16, barcode: "", targetStock: 18, updatedAt: now),
                Product(sku: "2006", name: "Bagel & Cream Cheese", price: 425, costCents: 145, stock: 20, barcode: "", targetStock: 20, updatedAt: now),
                Product(sku: "2007", name: "Hot Chocolate", price: 400, costCents: 110, stock: 25, barcode: "", targetStock: 25, updatedAt: now),
                Product(sku: "2008", name: "Bottled Water", price: 200, costCents: 50, stock: 36, barcode: "", targetStock: 36, updatedAt: now)
            ]
        case .retail:
            return [
                Product(sku: "3001", name: "Classic T-Shirt", price: 2200, costCents: 850, stock: 25, barcode: "", targetStock: 25, updatedAt: now),
                Product(sku: "3002", name: "Pullover Hoodie", price: 4500, costCents: 1900, stock: 15, barcode: "", targetStock: 15, updatedAt: now),
                Product(sku: "3003", name: "Embroidered Cap", price: 2000, costCents: 750, stock: 20, barcode: "", targetStock: 20, updatedAt: now),
                Product(sku: "3004", name: "Canvas Tote Bag", price: 1500, costCents: 500, stock: 30, barcode: "", targetStock: 30, updatedAt: now),
                Product(sku: "3005", name: "Vinyl Sticker Pack", price: 500, costCents: 120, stock: 50, barcode: "", targetStock: 50, updatedAt: now),
                Product(sku: "3006", name: "Insulated Tumbler", price: 2800, costCents: 1100, stock: 15, barcode: "", targetStock: 15, updatedAt: now)
            ]
        case .copyCurrent:
            return currentProducts.map {
                var copy = $0
                copy.updatedAt = now
                return copy
            }
        }
    }
}

struct Product: Identifiable, Codable, Equatable {
    var id: String { sku }
    var sku: String
    var name: String
    var price: Int       // in cents
    var costCents: Int = 0
    var stock: Int
    var barcode: String
    var targetStock: Int = 15
    var updatedAt: Date = Date()
}

struct Line: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var qty: Int
    var price: Int       // in cents
    
    enum CodingKeys: String, CodingKey {
        case name, qty, price
    }
}

struct Sale: Identifiable, Codable, Equatable {
    var id: Int
    var date: Date
    var lines: [Line]
    var subtotal: Int
    var tax: Int
    var total: Int
    var card: Bool
    var paid: Int
    var change: Int
    var exactChange: Int
    var deviceID: String = ""
}

struct DailyCloseout: Identifiable, Codable, Equatable {
    var id: Int
    var closedAt: Date
    var orderCount: Int
    var itemsSold: Int
    var preTaxRevenue: Int
    var taxCollected: Int
    var cashSales: Int
    var cardSales: Int
    var totalRevenue: Int
    var countedCash: Int?
    var cashDifference: Int?
    var sales: [Sale]
}

enum ScheduleKind: String, Codable, CaseIterable, Identifiable {
    case shift = "Shift"
    case event = "Event"
    
    var id: String { rawValue }
}

struct ScheduleEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var date: Date
    var title: String
    var kind: ScheduleKind = .shift
    var notes: String = ""
    var reminderMinutesBefore: Int? = nil
    
    enum CodingKeys: String, CodingKey {
        case id, date, title, kind, notes, reminderMinutesBefore
    }
    
    init(id: UUID = UUID(), date: Date, title: String, kind: ScheduleKind = .shift, notes: String = "", reminderMinutesBefore: Int? = nil) {
        self.id = id
        self.date = date
        self.title = title
        self.kind = kind
        self.notes = notes
        self.reminderMinutesBefore = reminderMinutesBefore
    }
    
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.date = try c.decode(Date.self, forKey: .date)
        self.title = try c.decode(String.self, forKey: .title)
        self.kind = try c.decodeIfPresent(ScheduleKind.self, forKey: .kind) ?? .shift
        self.notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        self.reminderMinutesBefore = try c.decodeIfPresent(Int.self, forKey: .reminderMinutesBefore)
    }
}

struct CloudSyncConfig: Codable, Equatable {
    var isEnabled: Bool = false
    var endpointURL: String = ""
    var apiKey: String = ""
    var storeCode: String = "payoff-main"
    var autoSyncIntervalSeconds: Int = 10
}

struct POSSettings: Codable, Equatable {
    var storeName: String = "Payoff"
    var storeSubtitle: String = "Snack & Drink Bar"
    var receiptFooter: String = "Thanks for visiting Payoff!"
    var currencySymbol: String = "$"
    var taxModeIsPercent: Bool = false
    var flatTax: Int = 25          // cents per sale
    var taxPercent: Double = 5.0   // percentage if taxModeIsPercent is true
    var roundChangeTo: Int = 5     // round cash change to nearest N cents
    var lowStock: Int = 5
    var defaultTargetStock: Int = 15
    var buyDemandWindowDays: Int = 14
    var buyBufferPercent: Int = 20
    var enableHaptics: Bool = true
    var autoPrintOrShareReceipt: Bool = false
    var managerPIN: String = ""
    var appearanceMode: AppearanceMode = .system
    var cloudSync: CloudSyncConfig = CloudSyncConfig()
    
    enum CodingKeys: String, CodingKey {
        case storeName, storeSubtitle, receiptFooter, currencySymbol
        case taxModeIsPercent, flatTax, taxPercent, roundChangeTo
        case lowStock, defaultTargetStock, buyDemandWindowDays, buyBufferPercent
        case enableHaptics, autoPrintOrShareReceipt, managerPIN, appearanceMode, cloudSync
    }
    
    init() {}
    
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        storeName = try c.decodeIfPresent(String.self, forKey: .storeName) ?? "Payoff"
        storeSubtitle = try c.decodeIfPresent(String.self, forKey: .storeSubtitle) ?? "Snack & Drink Bar"
        receiptFooter = try c.decodeIfPresent(String.self, forKey: .receiptFooter) ?? "Thanks for visiting Payoff!"
        currencySymbol = try c.decodeIfPresent(String.self, forKey: .currencySymbol) ?? "$"
        taxModeIsPercent = try c.decodeIfPresent(Bool.self, forKey: .taxModeIsPercent) ?? false
        flatTax = try c.decodeIfPresent(Int.self, forKey: .flatTax) ?? 25
        taxPercent = try c.decodeIfPresent(Double.self, forKey: .taxPercent) ?? 5.0
        roundChangeTo = try c.decodeIfPresent(Int.self, forKey: .roundChangeTo) ?? 5
        lowStock = try c.decodeIfPresent(Int.self, forKey: .lowStock) ?? 5
        defaultTargetStock = try c.decodeIfPresent(Int.self, forKey: .defaultTargetStock) ?? 15
        buyDemandWindowDays = try c.decodeIfPresent(Int.self, forKey: .buyDemandWindowDays) ?? 14
        buyBufferPercent = try c.decodeIfPresent(Int.self, forKey: .buyBufferPercent) ?? 20
        enableHaptics = try c.decodeIfPresent(Bool.self, forKey: .enableHaptics) ?? true
        autoPrintOrShareReceipt = try c.decodeIfPresent(Bool.self, forKey: .autoPrintOrShareReceipt) ?? false
        managerPIN = try c.decodeIfPresent(String.self, forKey: .managerPIN) ?? ""
        appearanceMode = try c.decodeIfPresent(AppearanceMode.self, forKey: .appearanceMode) ?? .system
        cloudSync = try c.decodeIfPresent(CloudSyncConfig.self, forKey: .cloudSync) ?? CloudSyncConfig()
    }
}


struct ExpenseTaxItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var category: String
    var amountCents: Int
    var ratePercent: Double = 0.0
    var isEnabled: Bool = true
    
    var calculatedTotalCents: Int {
        guard isEnabled else { return 0 }
        let rateExtra = Int((Double(amountCents) * (max(0.0, ratePercent) / 100.0)).rounded())
        return amountCents + rateExtra
    }
}

enum DefaultExpenseCatalog {
    static func makeDefaultItems() -> [ExpenseTaxItem] {
        [
            ExpenseTaxItem(name: "Water", category: "Utilities", amountCents: 0, ratePercent: 0.0, isEnabled: true),
            ExpenseTaxItem(name: "Gas", category: "Utilities", amountCents: 0, ratePercent: 0.0, isEnabled: true),
            ExpenseTaxItem(name: "Heating", category: "Utilities", amountCents: 0, ratePercent: 0.0, isEnabled: true),
            ExpenseTaxItem(name: "Electricity", category: "Utilities", amountCents: 0, ratePercent: 0.0, isEnabled: true),
            ExpenseTaxItem(name: "Rent", category: "Occupancy", amountCents: 0, ratePercent: 0.0, isEnabled: true),
            ExpenseTaxItem(name: "Internet & Phone", category: "Operations", amountCents: 0, ratePercent: 0.0, isEnabled: true),
            ExpenseTaxItem(name: "Property & Business Tax", category: "Taxes", amountCents: 0, ratePercent: 0.0, isEnabled: true),
            ExpenseTaxItem(name: "Sales / GST / HST Tax", category: "Taxes", amountCents: 0, ratePercent: 0.0, isEnabled: true),
            ExpenseTaxItem(name: "Insurance", category: "Protection", amountCents: 0, ratePercent: 0.0, isEnabled: true),
            ExpenseTaxItem(name: "Supplies & Payroll", category: "Operations", amountCents: 0, ratePercent: 0.0, isEnabled: true)
        ]
    }
}

struct DataFile: Codable {
    var products: [Product]
    var sales: [Sale]
    var settings: POSSettings?
    var lastCloseoutDate: Date?
    var closeouts: [DailyCloseout]?
    var scheduleEntries: [ScheduleEntry]?
    var expenseTaxItems: [ExpenseTaxItem]?
    var showExpenseTaxCalculator: Bool?
    var lastUpdated: Date?
}

enum StarterCatalog {
    static let products: [Product] = [
        Product(sku: "1004", name: "Sandwich", price: 500, costCents: 250, stock: 20, barcode: "", targetStock: 20),
        Product(sku: "1005", name: "Cookie", price: 150, costCents: 60, stock: 60, barcode: "", targetStock: 50),
        Product(sku: "1006", name: "Sprite", price: 200, costCents: 85, stock: 7, barcode: "", targetStock: 18),
        Product(sku: "1001", name: "Brownie", price: 300, costCents: 120, stock: 10, barcode: "", targetStock: 15),
        Product(sku: "1002", name: "Ramen", price: 400, costCents: 160, stock: 10, barcode: "", targetStock: 15),
        Product(sku: "1003", name: "Dr. pepper", price: 200, costCents: 85, stock: 10, barcode: "", targetStock: 18),
        Product(sku: "1007", name: "Cove", price: 250, costCents: 110, stock: 10, barcode: "", targetStock: 15),
        Product(sku: "1008", name: "Coconut water", price: 200, costCents: 90, stock: 10, barcode: "", targetStock: 15),
        Product(sku: "1009", name: "Chips", price: 200, costCents: 80, stock: 10, barcode: "", targetStock: 15),
        Product(sku: "1010", name: "Candy Bar", price: 200, costCents: 85, stock: 10, barcode: "", targetStock: 15),
        Product(sku: "1011", name: "Gatorade", price: 250, costCents: 115, stock: 10, barcode: "", targetStock: 15),
        Product(sku: "1012", name: "Blue Monkey", price: 250, costCents: 115, stock: 10, barcode: "", targetStock: 15)
    ]
}

enum MoneyHelper {
    static func format(_ cents: Int, symbol: String = "$") -> String {
        let c = abs(cents)
        let r = c % 100
        return (cents < 0 ? "-" : "") + "\(symbol)\(c / 100)." + (r < 10 ? "0" : "") + "\(r)"
    }
    
    static func compactDollars(_ cents: Int, symbol: String = "$") -> String {
        if cents % 100 == 0 {
            return "\(symbol)\(cents / 100)"
        }
        return format(cents, symbol: symbol)
    }
    
    static func parseCents(_ raw: String) -> Int? {
        let cleaned = raw.filter { "0123456789.".contains($0) }
        guard !cleaned.isEmpty, let v = Double(cleaned) else { return nil }
        return Int((v * 100).rounded())
    }
    
    static func dollarsString(_ cents: Int) -> String {
        String(format: "%.2f", Double(cents) / 100.0)
    }
}
