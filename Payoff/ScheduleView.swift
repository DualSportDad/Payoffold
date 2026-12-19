import SwiftUI

struct ScheduleView: View {
    @EnvironmentObject var store: POSStore
    @State private var monthOffset: Int = 0
    @State private var selectedDay: IdentifiableDate? = nil
    
    private let calendar = Calendar.current
    private let weekdaySymbols = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    
    private var displayedMonthDate: Date {
        let base = calendar.date(from: calendar.dateComponents([.year, .month], from: Date())) ?? Date()
        return calendar.date(byAdding: .month, value: monthOffset, to: base) ?? base
    }
    
    private var monthTitle: String {
        let df = DateFormatter()
        df.dateFormat = "MMMM yyyy"
        return df.string(from: displayedMonthDate)
    }
    
    private var monthGridDays: [Date?] {
        let startOfMonth = displayedMonthDate
        guard let range = calendar.range(of: .day, in: .month, for: startOfMonth) else { return [] }
        let firstWeekday = calendar.component(.weekday, from: startOfMonth) // 1 = Sun ... 7 = Sat
        let leadingBlanks = firstWeekday - 1
        var cells: [Date?] = Array(repeating: nil, count: leadingBlanks)
        for day in range {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: startOfMonth) {
                cells.append(date)
            }
        }
        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        return cells
    }
    
    private var monthTotalRevenue: Int {
        let comps = calendar.dateComponents([.year, .month], from: displayedMonthDate)
        return store.sales
            .filter {
                let sc = calendar.dateComponents([.year, .month], from: $0.date)
                return sc.year == comps.year && sc.month == comps.month
            }
            .reduce(0) { $0 + $1.total }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                // Month navigation + revenue summary bar
                HStack {
                    Button {
                        withAnimation { monthOffset -= 1 }
                    } label: {
                        Image(systemName: "chevron.left.circle.fill")
                            .font(.title2)
                    }
                    
                    Spacer()
                    
                    VStack(spacing: 2) {
                        Text(monthTitle)
                            .font(.headline)
                        Text("Month Revenue: \(store.formatMoney(monthTotalRevenue))")
                            .font(.caption.bold())
                            .foregroundStyle(.green)
                    }
                    
                    Spacer()
                    
                    if monthOffset != 0 {
                        Button("Today") {
                            withAnimation { monthOffset = 0 }
                        }
                        .font(.caption.bold())
                        .buttonStyle(.bordered)
                    }
                    
                    Button {
                        withAnimation { monthOffset += 1 }
                    } label: {
                        Image(systemName: "chevron.right.circle.fill")
                            .font(.title2)
                    }
                }
                .padding(.horizontal)
                .padding(.top, 6)
                
                // Weekday headers
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                    ForEach(weekdaySymbols, id: \.self) { sym in
                        Text(sym)
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 8)
                
                // Full-month calendar grid
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                        ForEach(Array(monthGridDays.enumerated()), id: \.offset) { _, dateOpt in
                            if let dayDate = dateOpt {
                                CalendarDayCell(date: dayDate)
                                    .onTapGesture {
                                        selectedDay = IdentifiableDate(date: dayDate)
                                    }
                            } else {
                                Color.clear
                                    .frame(minHeight: 78)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 12)
                }
                .gesture(
                    DragGesture(minimumDistance: 35)
                        .onEnded { value in
                            if value.translation.width < -40 {
                                withAnimation { monthOffset += 1 }
                            } else if value.translation.width > 40 {
                                withAnimation { monthOffset -= 1 }
                            }
                        }
                )
            }
            .navigationTitle("Schedule & Revenue")
            .sheet(item: $selectedDay) { item in
                DayScheduleDetailSheet(date: item.date)
            }
        }
    }
}

struct IdentifiableDate: Identifiable {
    var id: TimeInterval { date.timeIntervalSince1970 }
    let date: Date
}

struct CalendarDayCell: View {
    @EnvironmentObject var store: POSStore
    let date: Date
    
    private var dayNumber: String {
        String(Calendar.current.component(.day, from: date))
    }
    
    private var isToday: Bool {
        Calendar.current.isDateInToday(date)
    }
    
    var body: some View {
        let dayEntries = store.entries(on: date)
        let shifts = dayEntries.filter { $0.kind == .shift }
        let events = dayEntries.filter { $0.kind == .event }
        let rev = store.revenueCents(on: date)
        
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 2) {
                Text(dayNumber)
                    .font(.caption.bold())
                    .foregroundStyle(isToday ? .white : .primary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(isToday ? Color.accentColor : Color.clear)
                    .clipShape(Capsule())
                Spacer(minLength: 0)
            }
            
            if rev > 0 {
                Text(store.formatCompactMoney(rev))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.green)
                    .lineLimit(1)
            }
            
            ForEach(shifts.prefix(2)) { shift in
                Text(shift.title)
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 3)
                    .padding(.vertical, 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.blue.opacity(0.16))
                    .foregroundStyle(.blue)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            }
            
            ForEach(events.prefix(1)) { ev in
                Text(ev.title)
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 3)
                    .padding(.vertical, 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.purple.opacity(0.16))
                    .foregroundStyle(.purple)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            }
            
            let extraCount = max(0, dayEntries.count - min(2, shifts.count) - min(1, events.count))
            if extraCount > 0 {
                Text("+\(extraCount) more")
                    .font(.system(size: 8))
                    .foregroundStyle(.secondary)
            }
            
            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(maxWidth: .infinity, minHeight: 82, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isToday ? Color.accentColor.opacity(0.08) : Color(.secondarySystemBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isToday ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: isToday ? 1.5 : 0.8)
        )
    }
}

struct DayScheduleDetailSheet: View {
    @EnvironmentObject var store: POSStore
    @Environment(\.dismiss) private var dismiss
    let date: Date
    
    @State private var entryKind: ScheduleKind = .shift
    @State private var titleText: String = ""
    @State private var notesText: String = ""
    @State private var entryTime: Date = Date()
    
    private var formattedDateTitle: String {
        let df = DateFormatter()
        df.dateStyle = .full
        return df.string(from: date)
    }
    
    var body: some View {
        NavigationStack {
            List {
                Section("Daily Revenue Summary") {
                    let daySales = store.sales(on: date)
                    let rev = store.revenueCents(on: date)
                    HStack {
                        Text("Total Revenue")
                        Spacer()
                        Text(store.formatMoney(rev))
                            .font(.headline.bold())
                            .foregroundStyle(.green)
                    }
                    HStack {
                        Text("Orders Recorded")
                        Spacer()
                        Text("\(daySales.count)")
                            .fontWeight(.semibold)
                    }
                }
                
                Section("Add Worker Shift or Event") {
                    Picker("Type", selection: $entryKind) {
                        ForEach(ScheduleKind.allCases) { kind in
                            Text(kind.rawValue).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    
                    TextField(entryKind == .shift ? "Worker Name (e.g. Alex 9am-2pm)" : "Event Name (e.g. Restock Delivery)", text: $titleText)
                    DatePicker("Time", selection: $entryTime, displayedComponents: .hourAndMinute)
                    TextField("Notes (Optional)", text: $notesText)
                    
                    Button("Add \(entryKind.rawValue)") {
                        let cal = Calendar.current
                        let dayComps = cal.dateComponents([.year, .month, .day], from: date)
                        let timeComps = cal.dateComponents([.hour, .minute], from: entryTime)
                        var merged = DateComponents()
                        merged.year = dayComps.year
                        merged.month = dayComps.month
                        merged.day = dayComps.day
                        merged.hour = timeComps.hour
                        merged.minute = timeComps.minute
                        let finalDate = cal.date(from: merged) ?? date
                        store.addScheduleEntry(date: finalDate, title: titleText, kind: entryKind, notes: notesText)
                        titleText = ""
                        notesText = ""
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(titleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                
                let dayEntries = store.entries(on: date)
                Section("Scheduled Shifts & Events (\(dayEntries.count))") {
                    if dayEntries.isEmpty {
                        Text("No workers or events scheduled for this day.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(dayEntries) { entry in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(entry.kind.rawValue.uppercased())
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(entry.kind == .shift ? Color.blue.opacity(0.15) : Color.purple.opacity(0.15))
                                            .foregroundStyle(entry.kind == .shift ? .blue : .purple)
                                            .clipShape(Capsule())
                                        Text(entry.title)
                                            .font(.headline)
                                    }
                                    Text(entry.date, style: .time)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if !entry.notes.isEmpty {
                                        Text(entry.notes)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    store.removeScheduleEntry(id: entry.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .foregroundStyle(.red)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .navigationTitle(formattedDateTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
