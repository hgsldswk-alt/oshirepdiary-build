import SwiftUI

struct SearchView: View {
    @EnvironmentObject var store: DiaryStore
    @State private var query = Launch.has("-search-empty") ? (L.isJapanese ? "カフェ -作業" : "cafe -working") : ""  // 12-16: seed note カフェで作業 matched the old query
    @FocusState private var focused: Bool

    static func matches(_ text: String, query: String) -> Bool {
        let parts = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let minus = parts.filter { $0.hasPrefix("-") && $0.count > 1 }.map { String($0.dropFirst()) }
        let plus = parts.filter { !$0.hasPrefix("-") }
        return plus.allSatisfy { text.localizedCaseInsensitiveContains($0) } && !minus.contains { text.localizedCaseInsensitiveContains($0) }
    }

    static func trends(_ notes: [Note], now: Date = Date(), cal: Calendar = .current) -> [(String, Int)] {
        let from = cal.date(byAdding: .day, value: -7, to: now)!
        let ns = notes.filter { $0.deletedAt == nil && $0.created >= from }
        var count = [String: Int]()
        for n in ns { for t in Set(n.tags) { count[t, default: 0] += 1 } }
        for w in SummaryBuilder.topWords(ns.map(\.text), n: 10) where !w.hasPrefix("#") {
            count[w] = ns.filter { $0.text.contains(w) }.count
        }
        return count.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(10).map { ($0.key, $0.value) }
    }

    private var results: [Note] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return store.journalNotes.filter { Self.matches($0.text, query: query) }
    }

    var body: some View {
        ZStack {
            Color.cream.ignoresSafeArea()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ScreenHeader(title: L.t("tab.search")) { EmptyView() }
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.mute)
                        TextField(L.t("search.placeholder"), text: $query).focused($focused).submitLabel(.search)
                            .accessibilityIdentifier("search.field")
                        if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.mute) } }
                    }
                    .padding(.horizontal, 16).frame(minHeight: 46)
                    .background(.white, in: RoundedRectangle(cornerRadius: 22)).overlay(RoundedRectangle(cornerRadius: 22).stroke(Color(hex: 0xFFD2CB), lineWidth: 2))
                    if !query.isEmpty {
                        if results.isEmpty {
                            VStack(spacing: 8) {
                                Art(name: "mascot_search", size: 130)
                                Text(L.f("search.none %@", query)).font(.system(size: 17, weight: .heavy)).foregroundStyle(Color.ink).multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity).accessibilityIdentifier("search.empty")
                        } else {
                            Text(L.f("search.count %d", results.count)).font(.system(size: 13, weight: .bold)).foregroundStyle(Color.mute)
                            ForEach(results) { NoteCard(note: $0) }
                        }
                    }
                    let tr = Self.trends(store.journalNotes)
                    if !tr.isEmpty && (query.isEmpty || results.isEmpty) {
                        Text(L.t("search.trends")).font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.mute).padding(.top, 4)
                        ForEach(Array(tr.prefix(5).enumerated()), id: \.offset) { i, t in
                            Button { query = t.0 } label: {
                                HStack(spacing: 14) {
                                    Text("\(i + 1)").font(.system(size: 14, weight: .heavy)).foregroundStyle(Color.coral)
                                    Text(t.0).font(.system(size: 15, weight: .bold)).foregroundStyle(Color.ink)
                                    Spacer()
                                    Text(L.f("search.items %d", t.1)).font(.system(size: 13)).foregroundStyle(Color.mute)
                                }
                                .rowStyle()
                            }
                            .buttonStyle(.plain).accessibilityIdentifier("search.trend.\(i)")
                        }
                    }
                }
                .padding(.horizontal, 14).padding(.bottom, 30)
            }
        }
    }
}

struct CalendarScreen: View {
    @EnvironmentObject var store: DiaryStore
    @State private var month = Date()
    @State private var selected = Calendar.current.startOfDay(for: Date())
    private let cal = Calendar.current

    var body: some View {
        let start = cal.dateInterval(of: .month, for: month)!.start
        let daysIn = cal.range(of: .day, in: .month, for: month)!.count
        let lead = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        let counts = Dictionary(grouping: store.journalNotes, by: { cal.startOfDay(for: $0.created) }).mapValues(\.count)
        let dayNotes = store.journalNotes.filter { cal.isDate($0.created, inSameDayAs: selected) }
        ZStack {
            Color.cream.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ScreenHeader(title: L.t("tab.calendar")) {
                        HStack(spacing: 6) {
                            RoundIcon(system: "chevron.left", id: "cal.prev") { month = cal.date(byAdding: .month, value: -1, to: month)! }
                            RoundIcon(system: "chevron.right", id: "cal.next") { month = cal.date(byAdding: .month, value: 1, to: month)! }
                        }
                    }
                    Text(L.monthTitle(month)).font(.system(size: 18, weight: .heavy))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                        ForEach(100..<107, id: \.self) { k in
                            let i = k - 100
                            Text(cal.veryShortStandaloneWeekdaySymbols[(i + cal.firstWeekday - 1) % 7]).font(.system(size: 12, weight: .bold)).foregroundStyle(Color.mute)
                        }
                        ForEach((0..<lead).map { -1 - $0 }, id: \.self) { _ in Color.clear.frame(height: 40) }
                        ForEach(1...daysIn, id: \.self) { d in
                            let day = cal.date(byAdding: .day, value: d - 1, to: start)!
                            let c = counts[day] ?? 0
                            Button { selected = day } label: {
                                Text("\(d)").font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(c >= 4 ? .white : Color.ink)
                                    .frame(maxWidth: .infinity, minHeight: 40)
                                    .background(Self.heat(c), in: RoundedRectangle(cornerRadius: 11))
                                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.ink, lineWidth: cal.isDate(day, inSameDayAs: selected) ? 3 : 0))
                            }
                            .buttonStyle(.plain).accessibilityIdentifier("cal.day.\(d)").accessibilityValue("\(c)")
                        }
                    }
                    Text(L.f("cal.day.title %@ %d", selected.formatted(.dateTime.month().day().weekday(.abbreviated)), dayNotes.count))
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(Color.mute).padding(.top, 4)
                    if dayNotes.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "calendar.badge.minus").font(.system(size: 34)).foregroundStyle(Color.line)
                            Text(L.t("cal.rest")).font(.system(size: 15, weight: .bold)).foregroundStyle(Color.mute)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 20).accessibilityIdentifier("cal.rest")
                    }
                    ForEach(dayNotes) { NoteCard(note: $0) }
                }
                .padding(.horizontal, 14).padding(.bottom, 30)
            }
        }
    }

    static func heat(_ c: Int) -> Color {
        switch c {
        case 0: return .white
        case 1...2: return Color(hex: 0xFFE3DE)
        case 3: return Color(hex: 0xFFB8AE)
        case 4...6: return Color(hex: 0xFF8A7A)
        default: return Color(hex: 0xE5574A)
        }
    }
}
