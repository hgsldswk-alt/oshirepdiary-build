import SwiftUI
import StoreKit
import CoreImage.CIFilterBuiltins
import UniformTypeIdentifiers

struct CardData {
    var title: String
    var summary: Summary
    var topOshi: (String, Int)?
    var bestNote: Note?
    var year: Bool
}

enum CardFace: Int, CaseIterable { case coral, butter, charcoal }

struct SummaryScreen: View {
    @EnvironmentObject var store: DiaryStore
    @EnvironmentObject var purchases: Purchases
    @Environment(\.requestReview) private var requestReview
    @State private var yearMode = Launch.has("-year")
    @State private var face: CardFace = .coral
    @State private var hideWords = false
    @State private var paywall = false

    var body: some View {
        ZStack {
            Color.cream.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 12) {
                    ScreenHeader(title: yearMode ? L.f("summary.year.title %@", Self.yearText(yearToShow)) : L.f("summary.month.title %@", L.monthTitle(Date()))) {
                        if let d = data { ShareLink(item: ShareCards.cardImage(d, face: face, hideWords: hideWords), preview: SharePreview(L.t("app.name"), image: ShareCards.cardImage(d, face: face, hideWords: hideWords))) {
                            Image(systemName: "arrow.up.right").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.ink)
                                .frame(width: 44, height: 44).background(.white, in: Circle())
                        }.accessibilityIdentifier("summary.shareIcon") }
                    }
                    Picker("", selection: $yearMode) {
                        Text(L.t("summary.month")).tag(false); Text(L.t("summary.year")).tag(true)
                    }
                    .pickerStyle(.segmented).accessibilityIdentifier("summary.mode")
                    if let d = data {
                        SummaryCard(data: d, face: face, hideWords: hideWords).onTapGesture { hideWords.toggle() }
                            .accessibilityIdentifier("summary.card")
                        HStack(spacing: 10) {
                            ShareLink(item: ShareCards.cardImage(d, face: face, hideWords: hideWords), preview: SharePreview(L.t("app.name"), image: ShareCards.cardImage(d, face: face, hideWords: hideWords))) {
                                Text(L.t("common.share")).font(.system(size: 18, weight: .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 52)
                                    .background(Color.coral, in: RoundedRectangle(cornerRadius: 18)).shadow(color: .coralDeep, radius: 0, y: 4)
                            }
                            .accessibilityIdentifier("summary.share")
                            BigButton(title: L.t("summary.face"), filled: false, id: "summary.face") {
                                let next = CardFace(rawValue: (face.rawValue + 1) % CardFace.allCases.count) ?? .coral
                                if next != .coral && !purchases.hasPro { paywall = true } else { face = next }
                            }
                        }
                        Text(L.t("summary.hint")).font(.system(size: 13)).foregroundStyle(Color.mute)
                    } else { yearEmpty }
                }
                .padding(.horizontal, 14).padding(.bottom, 30)
            }
        }
        .sheet(isPresented: $paywall) { PaywallView() }
        .onAppear(perform: maybeAskReview)
    }

    private var yearToShow: Int {
        let cal = Calendar.current, now = Date(), y = cal.component(.year, from: now)
        let lastDay = cal.component(.month, from: now) == 12 && cal.component(.day, from: now) == 31
        if lastDay || Launch.has("-year-ready") { return y }
        let prev = store.notes.contains { $0.deletedAt == nil && cal.component(.year, from: $0.created) == y - 1 }
        return prev ? y - 1 : y
    }

    private var data: CardData? {
        let cal = Calendar.current, now = Date()
        if yearMode {
            let y = yearToShow
            let thisYearWaiting = y == cal.component(.year, from: now) && !(cal.component(.month, from: now) == 12 && cal.component(.day, from: now) == 31) && !Launch.has("-year-ready")
            if thisYearWaiting { return nil }
            let from = cal.date(from: DateComponents(year: y, month: 1, day: 1))!, to = cal.date(from: DateComponents(year: y + 1, month: 1, day: 1))!
            return build(title: L.f("card.year.title %@", Self.yearText(y)), from: from, to: to, year: true)
        }
        let r = cal.dateInterval(of: .month, for: now)!
        return build(title: L.f("card.month.title %@", L.monthTitle(now)), from: r.start, to: r.end, year: false)
    }

    private func build(title: String, from: Date, to: Date, year: Bool) -> CardData {
        let ns = store.notes.filter { $0.journalID == store.journalID }
        let s = SummaryBuilder.build(ns, from: from, to: to)
        var replies = [UUID: Int]()
        for n in ns where n.deletedAt == nil && n.created >= from && n.created < to { for r in n.oshiReplies { replies[r.oshiID, default: 0] += 1 } }
        let top = replies.max { $0.value < $1.value }.flatMap { kv in store.oshi(kv.key).map { ($0.name, kv.value) } }
        return CardData(title: title, summary: s, topOshi: top, bestNote: s.mostHearted.flatMap(store.note), year: year)
    }

    private var yearEmpty: some View {
        let cal = Calendar.current, now = Date(), y = cal.component(.year, from: now)
        let ns = store.notes.filter { $0.deletedAt == nil && cal.component(.year, from: $0.created) == y }
        let days = Set(ns.map { cal.startOfDay(for: $0.created) }).count
        let nextMonth = cal.date(byAdding: .month, value: 1, to: cal.dateInterval(of: .month, for: now)!.start)!
        return VStack(spacing: 10) {
            Art(name: "mascot_empty", size: 170).padding(.top, 10)
            Text(L.f("summary.year.wait %@", Self.yearText(y))).font(.system(size: 20, weight: .heavy)).foregroundStyle(Color.ink).multilineTextAlignment(.center)
            Text(L.f("summary.year.progress %d %d", ns.count, days)).font(.system(size: 13)).foregroundStyle(Color.mute)
            HStack {
                Text(L.f("summary.month.title %@", L.monthTitle(now))).font(.system(size: 15, weight: .bold))
                Spacer()
                Text(L.f("summary.month.when %@", nextMonth.formatted(.dateTime.month(.defaultDigits).day()))).font(.system(size: 13)).foregroundStyle(Color.mute)
            }
            .rowStyle()
            Button { yearMode = false } label: {
                HStack { Text(L.t("summary.month.open")).font(.system(size: 15, weight: .bold)).foregroundStyle(Color.ink); Spacer(); Image(systemName: "chevron.right").foregroundStyle(Color.mute) }.rowStyle()
            }
            .buttonStyle(.plain).accessibilityIdentifier("summary.toMonth")
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("summary.yearEmpty")
    }

    private func maybeAskReview() {
        let ym = Date().formatted(.dateTime.year().month(.twoDigits))
        store.prefs.seenMonthCard = ym
        let days = Date().timeIntervalSince(store.prefs.firstLaunch) / 86400
        if !store.prefs.reviewAsked, days >= 7, !Launch.uiTesting {
            store.prefs.reviewAsked = true
            requestReview()
        }
        store.persist()
    }

    static func yearText(_ y: Int) -> String { L.isJapanese ? "\(y)年" : "\(y)" }
}

struct SummaryCard: View {
    let data: CardData
    var face: CardFace = .coral
    var hideWords = false
    var forExport = false

    private var bg: LinearGradient {
        switch face {
        case .coral: return LinearGradient(colors: [Color(hex: 0xFF8A7A), .coral, Color(hex: 0xF25A4C)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .butter: return LinearGradient(colors: [Color(hex: 0xFFE39A), .butter], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .charcoal: return LinearGradient(colors: [Color(hex: 0x3A3A44), .ink], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
    private var fg: Color { face == .butter ? .ink : .white }

    var body: some View {
        let s = data.summary
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(data.title).font(.system(size: 15, weight: .bold)).opacity(0.9)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(s.posts)").font(.system(size: 52, weight: .black))
                        Text(L.t("card.posts")).font(.system(size: 18, weight: .heavy))
                    }
                }
                Spacer()
                QRView(text: ShareCards.storeURL).frame(width: 52, height: 52).padding(4).background(.white, in: RoundedRectangle(cornerRadius: 8))
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                tile(L.t("card.streak"), L.f("card.days %d", s.longestStreak))
                tile(L.t("card.hour"), s.peakHour.map { L.f("card.hour.value %d", $0) } ?? "—")
                tile(L.t("card.words"), hideWords ? "＊＊＊" : (s.topWords.isEmpty ? "—" : s.topWords.joined(separator: "・")))
                tile(L.t("card.oshi"), data.topOshi.map { L.f("card.oshi.value %@ %d", $0.0, $0.1) } ?? "—")
            }
            if let b = data.bestNote {
                HStack(spacing: 6) {
                    Image(systemName: "heart.fill").foregroundStyle(Color.heart)
                    Text("\(b.hearts)").font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.heart)
                    Text(L.f("card.best %@", String(b.text.prefix(24)))).font(.system(size: 13)).foregroundStyle(Color.ink).lineLimit(2)
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading).background(.white, in: RoundedRectangle(cornerRadius: 14))
            }
            Text(L.t(data.year ? "card.tags.year" : "card.tags.month") + "  " + L.t("app.name")).font(.system(size: 11, weight: .bold)).opacity(0.85)
        }
        .foregroundStyle(fg)
        .padding(18)
        .background(bg, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: forExport ? .clear : .coralDeep.opacity(face == .coral ? 1 : 0.3), radius: 0, y: 6)
    }

    private func tile(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(k).font(.system(size: 11, weight: .bold)).opacity(0.85)
            Text(v).font(.system(size: 17, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 10).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(face == .butter ? 0.5 : 0.18), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct QRView: View {
    let text: String
    var body: some View {
        if let img = ShareCards.qr(text) { Image(uiImage: img).interpolation(.none).resizable().scaledToFit() }
    }
}

@MainActor
enum ShareCards {
    static var storeURL: String {
        let id = Bundle.main.object(forInfoDictionaryKey: "APP_STORE_ID") as? String ?? ""
        return id.allSatisfy(\.isNumber) && !id.isEmpty ? "https://apps.apple.com/app/id\(id)" : "https://apps.apple.com/"
    }

    static func qr(_ s: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator(); f.message = Data(s.utf8); f.correctionLevel = "M"
        guard let o = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = CIContext().createCGImage(o, from: o.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    static func cardImage(_ d: CardData, face: CardFace, hideWords: Bool) -> Image {
        let v = ZStack {
            Color.cream
            SummaryCard(data: d, face: face, hideWords: hideWords, forExport: true).padding(24)
        }
        .frame(width: 360, height: 640)
        let r = ImageRenderer(content: v); r.scale = 3
        return r.uiImage.map { Image(uiImage: $0) } ?? Image(systemName: "photo")
    }

    @MainActor static func noteImage(_ n: Note, store: DiaryStore) -> UIImage? {
        let v = VStack(spacing: 12) {
            NoteCard(note: n, compact: true, forImage: true).environmentObject(store)
            HStack {
                Text("#" + L.t("app.name")).font(.system(size: 12, weight: .bold)).foregroundStyle(Color.mute)
                Spacer()
                QRView(text: storeURL).frame(width: 44, height: 44)
            }
        }
        .padding(20).frame(width: 360).background(Color.cream)
        let r = ImageRenderer(content: v); r.scale = 3
        return r.uiImage
    }
}

struct NoteShareItem: Transferable {
    let note: Note
    let store: DiaryStore
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            let data = await MainActor.run { ShareCards.noteImage(item.note, store: item.store)?.pngData() }
            guard let data else { throw CocoaError(.fileWriteUnknown) }
            return data
        }
    }
}
