import SwiftUI
import Charts

struct SevenDayRevenuePoint: Identifiable {
    let id = UUID()
    let dayStart: Date
    let dayLabel: String
    let revenueCents: Int
    
    var revenueDollars: Double {
        Double(revenueCents) / 100.0
    }
}

struct BestSellerSlice: Identifiable {
    let id = UUID()
    let name: String
    let qty: Int
    let revenueCents: Int
}

struct ChartsSectionView: View {
    @EnvironmentObject var store: POSStore
    
    private let sliceColors: [Color] = [.blue, .green, .orange, .purple, .pink, .teal, .gray]
    
    private var last7DaysSeries: [SevenDayRevenuePoint] {
        store.last7CalendarDaysRevenue().map { row in
            SevenDayRevenuePoint(
                dayStart: row.dayStart,
                dayLabel: row.label,
                revenueCents: row.revenueCents
            )
        }
    }
    
    private var pieSlices: [BestSellerSlice] {
        let ranked = store.allSoldItemsRanked
        guard !ranked.isEmpty else { return [] }
        let topLimit = 6
        if ranked.count <= topLimit {
            return ranked.map { BestSellerSlice(name: $0.name, qty: $0.qty, revenueCents: $0.revenueCents) }
        }
        let head = ranked.prefix(topLimit).map { BestSellerSlice(name: $0.name, qty: $0.qty, revenueCents: $0.revenueCents) }
        let tail = ranked.dropFirst(topLimit)
        let otherQty = tail.reduce(0) { $0 + $1.qty }
        let otherRev = tail.reduce(0) { $0 + $1.revenueCents }
        return head + [BestSellerSlice(name: "Other", qty: otherQty, revenueCents: otherRev)]
    }
    
    var body: some View {
        List {
            Section("Last 7 Days Revenue (Days vs. Revenue)") {
                let series = last7DaysSeries
                let sevenDayTotalCents = series.reduce(0) { $0 + $1.revenueCents }
                
                HStack {
                    Text("7-Day Gross Revenue")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(store.formatMoney(sevenDayTotalCents))
                        .font(.headline.bold())
                        .foregroundStyle(.green)
                }
                
                Chart(series) { point in
                    LineMark(
                        x: .value("Day", point.dayLabel),
                        y: .value("Revenue", point.revenueDollars)
                    )
                    .foregroundStyle(.blue)
                    .interpolationMethod(.catmullRom)
                    
                    PointMark(
                        x: .value("Day", point.dayLabel),
                        y: .value("Revenue", point.revenueDollars)
                    )
                    .foregroundStyle(.blue)
                }
                .chartXAxisLabel("Days (Last 7 Calendar Days)", alignment: .center)
                .chartYAxisLabel("Revenue (\(store.settings.currencySymbol))", alignment: .leading)
                .chartYAxis {
                    AxisMarks(position: .leading) { val in
                        AxisGridLine()
                        AxisTick()
                        AxisValueLabel {
                            if let d = val.as(Double.self) {
                                Text(store.formatCompactMoney(Int((d * 100.0).rounded())))
                            }
                        }
                    }
                }
                .frame(height: 220)
                .padding(.vertical, 6)
                
                ForEach(series.reversed()) { point in
                    HStack {
                        Text(point.dayLabel)
                            .font(.subheadline)
                        Spacer()
                        Text(store.formatMoney(point.revenueCents))
                            .font(.subheadline.bold())
                    }
                }
            }
            
            Section("Best Selling Items (Pie Chart)") {
                let slices = pieSlices
                let totalUnits = slices.reduce(0) { $0 + $1.qty }
                if slices.isEmpty || totalUnits == 0 {
                    Text("No sales recorded yet.")
                        .foregroundStyle(.secondary)
                } else {
                    if #available(iOS 17.0, *) {
                        Chart(slices) { slice in
                            SectorMark(
                                angle: .value("Units Sold", slice.qty),
                                innerRadius: .ratio(0.35),
                                angularInset: 1.5
                            )
                            .cornerRadius(4)
                            .foregroundStyle(by: .value("Item", slice.name))
                        }
                        .frame(height: 230)
                        .padding(.vertical, 6)
                    } else {
                        GeometryReader { geo in
                            HStack(spacing: 2) {
                                ForEach(Array(slices.enumerated()), id: \.element.id) { idx, slice in
                                    let ratio = CGFloat(slice.qty) / CGFloat(max(1, totalUnits))
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(sliceColors[idx % sliceColors.count])
                                        .frame(width: max(6, geo.size.width * ratio))
                                }
                            }
                        }
                        .frame(height: 26)
                        .padding(.vertical, 6)
                    }
                    
                    ForEach(Array(slices.enumerated()), id: \.element.id) { idx, slice in
                        let pct = Int(((Double(slice.qty) / Double(totalUnits)) * 100.0).rounded())
                        HStack(spacing: 8) {
                            Circle()
                                .fill(sliceColors[idx % sliceColors.count])
                                .frame(width: 10, height: 10)
                            Text(slice.name)
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text("\(slice.qty) sold (\(pct)%) • \(store.formatMoney(slice.revenueCents))")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}
