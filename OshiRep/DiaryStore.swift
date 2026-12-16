import SwiftUI
import UIKit
import WidgetKit

struct Prefs: Codable, Equatable {
    var replyChoiceMade = false
    var lockEnabled = false
    var iCloudEnabled = false
    var iCloudAsked = false
    var theme: Theme = .coral
    var fontScale: Double = 1.0
    var journalID: UUID?
    var quota = DailyQuota()
    var lastVersion = ""
    var firstLaunch = Date()
    var seenMonthCard = ""          // "2026-12" once the user opened that month's card
    var dismissedMilestones: [String] = []
    var reviewAsked = false
    var pinnedTags: [String] = []
}

@MainActor
final class DiaryStore: ObservableObject {
    @Published var notes: [Note] = []
    @Published var oshis: [Oshi] = []
    @Published var journals: [Journal] = []
    @Published var prefs = Prefs()
    @Published var typing: Set<UUID> = []
    @Published var toast: ToastInfo?
    @Published var saveError = false

    struct ToastInfo: Equatable { var text: String; var undoNote: UUID? }

    let root: URL
    var media: URL { root.appendingPathComponent("Media", isDirectory: true) }
    var snapshots: SnapshotStore { SnapshotStore(dir: root.appendingPathComponent("Snapshots", isDirectory: true)) }
    private var dataURL: URL { root.appendingPathComponent("diary.json") }
    private var prefsURL: URL { root.appendingPathComponent("prefs.json") }
    var cloud: CloudSync?

    init(root: URL? = nil) {
        let base = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OshiRep", isDirectory: true)
        self.root = base
        if Launch.reset { try? FileManager.default.removeItem(at: base) }
        try? FileManager.default.createDirectory(at: media, withIntermediateDirectories: true)
        load()
        if Launch.seed { Seed.fill(self) }
        if journals.isEmpty { journals = [Journal(name: L.t("journal.default"))] }
        if prefs.journalID == nil || !journals.contains(where: { $0.id == prefs.journalID }) { prefs.journalID = journals[0].id }
        purgeDeleted()
        launchBackups()
        persist()
    }


    var archive: Archive { Archive(exported: Date(), notes: notes, oshis: oshis, journals: journals) }

    private func load() {
        if let d = try? Data(contentsOf: prefsURL), let p = try? JSONDecoder.iso.decode(Prefs.self, from: d) { prefs = p }
        guard let d = try? Data(contentsOf: dataURL) else { return }
        if let a = try? SnapshotStore.decode(d) { apply(a) }
    }

    func apply(_ a: Archive) {
        notes = a.notes; oshis = a.oshis
        if let j = a.journals, !j.isEmpty { journals = j }
    }

    func persist() {
        do {
            try snapshots.encode(archive).write(to: dataURL, options: .atomic)
            try JSONEncoder.iso.encode(prefs).write(to: prefsURL, options: .atomic)
            saveError = false
        } catch { saveError = true }
        let live = journalNotes.filter { $0.replyTo == nil }
        WidgetFeed(recent: live.prefix(3).map(\.text), monthCount: monthNotes(Date()).count, updated: Date()).save()
        WidgetCenter.shared.reloadAllTimelines()
        cloud?.scheduleUpload()
    }

    private func launchBackups() {
        guard !Launch.uiTesting || Launch.has("-backups") else { return }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        if !prefs.lastVersion.isEmpty, prefs.lastVersion != version, !notes.isEmpty {
            _ = try? snapshots.writePreUpgrade(archive, from: prefs.lastVersion, to: version)
        }
        prefs.lastVersion = version
        if !notes.isEmpty { _ = try? snapshots.writeDailyIfNeeded(archive) }
    }

    private func purgeDeleted(now: Date = Date()) {
        notes.removeAll { n in n.deletedAt.map { now.timeIntervalSince($0) > 30 * 86400 } ?? false }
    }


    var journalID: UUID { prefs.journalID ?? journals.first?.id ?? UUID() }
    var journalNotes: [Note] {
        notes.filter { $0.journalID == journalID && $0.deletedAt == nil }
            .sorted { ($0.pinned ? 1 : 0, $0.created) > ($1.pinned ? 1 : 0, $1.created) }
    }
    var deletedNotes: [Note] { notes.filter { $0.deletedAt != nil }.sorted { $0.deletedAt! > $1.deletedAt! } }
    var activeOshis: [Oshi] { oshis.filter { $0.enabled ?? true } }
    func oshi(_ id: UUID) -> Oshi? { oshis.first { $0.id == id } }
    func note(_ id: UUID) -> Note? { notes.first { $0.id == id } }
    func thread(of id: UUID) -> [Note] { notes.filter { $0.replyTo == id && $0.deletedAt == nil }.sorted { $0.created < $1.created } }

    func monthNotes(_ d: Date, cal: Calendar = .current) -> [Note] {
        guard let r = cal.dateInterval(of: .month, for: d) else { return [] }
        return notes.filter { $0.deletedAt == nil && $0.journalID == journalID && r.contains($0.created) }
    }

    func avatarImage(_ o: Oshi) -> UIImage? {
        guard let f = o.avatar else { return nil }
        return UIImage(contentsOfFile: media.appendingPathComponent(f).path)
    }


    func post(_ raw: String, replyTo: UUID? = nil, quoteOf: UUID? = nil, image: UIImage? = nil, now: Date = Date()) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty || image != nil else { return }
        var n = Note(journalID: journalID, text: text, created: now, replyTo: replyTo, quoteOf: quoteOf)
        n.tags = text.matches(of: /#([^\s#]+)/).map { "#" + $0.1 }
        if let image, let d = image.jpegData(compressionQuality: 0.82) {
            let name = UUID().uuidString + ".jpg"
            if (try? d.write(to: media.appendingPathComponent(name))) != nil { n.media = [name] }
        }
        notes.append(n)
        persist()
        if replyTo == nil { Task { await self.reply(to: n.id) } }
    }

    func reply(to noteID: UUID) async {
        guard let n = note(noteID) else { return }
        let premium = Purchases.shared.hasPro
        var cast = premium ? activeOshis : Array(activeOshis.prefix(1))
        if !Launch.uiTesting { cast = cast.filter { Double.random(in: 0..<1) < $0.frequency } }
        for o in cast {
            let router = ReplyRouter(aiAvailable: Replier.aiAvailable, premium: premium)
            let used = prefs.quota.current(now: Date())
            let route = router.route(text: n.text, usedToday: used)
            var reply: OshiReply
            switch route {
            case .safety(let selfHarm):
                reply = OshiReply(oshiID: o.id, text: L.t(selfHarm ? "reply.safety.selfharm" : "reply.safety"), kind: .safety, created: Date())
            case .quotaCanned:
                reply = OshiReply(oshiID: o.id, text: L.t("reply.heart"), kind: .heart, created: Date())
            case .ai:
                typing.insert(noteID)
                if let t = await Replier.ai(o, note: n.text) {
                    prefs.quota.consume(now: Date())
                    reply = OshiReply(oshiID: o.id, text: t, kind: .ai, created: Date())
                } else {
                    reply = OshiReply(oshiID: o.id, text: Replier.canned(o, seed: notes.count), kind: .canned, created: Date())
                }
            case .canned:
                typing.insert(noteID)
                try? await Task.sleep(nanoseconds: Launch.has("-slow-reply") ? 30_000_000_000 : 1_200_000_000)
                reply = OshiReply(oshiID: o.id, text: Replier.canned(o, seed: notes.count + o.name.count), kind: .canned, created: Date())
            }
            typing.remove(noteID)
            guard let i = notes.firstIndex(where: { $0.id == noteID }) else { return }
            withAnimation(.spring(duration: 0.35)) { notes[i].oshiReplies.append(reply) }
        }
        persist()
    }

    func update(_ id: UUID, _ change: (inout Note) -> Void) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        change(&notes[i]); persist()
    }

    func delete(_ id: UUID) {
        update(id) { $0.deletedAt = Date() }
        toast = ToastInfo(text: L.t("toast.deleted"), undoNote: id)
    }
    func undoDelete(_ id: UUID) { update(id) { $0.deletedAt = nil }; toast = nil }
    func restoreDeleted(_ id: UUID) { update(id) { $0.deletedAt = nil } }

    func saveOshi(_ o: Oshi, avatar: UIImage?) {
        var o = o
        if let avatar, let d = avatar.jpegData(compressionQuality: 0.85) {
            let name = "oshi-\(o.id.uuidString).jpg"
            if (try? d.write(to: media.appendingPathComponent(name), options: .atomic)) != nil { o.avatar = name }
        }
        if let i = oshis.firstIndex(where: { $0.id == o.id }) { oshis[i] = o } else { oshis.append(o) }
        persist()
    }
    func removeOshi(_ id: UUID) { oshis.removeAll { $0.id == id }; persist() }

    var oshiLimit: Int { Purchases.shared.hasPro ? 10 : 1 }
    var journalLimit: Int { Purchases.shared.hasPro ? 5 : 1 }


    func restore(_ url: URL) throws {
        let a = try snapshots.load(url)
        _ = try? snapshots.writePreUpgrade(archive, from: "before-restore", to: Self.stamp(Date()))
        apply(a); persist()
    }

    func importArchive(_ data: Data) throws -> Int {
        let a = try SnapshotStore.decode(data)
        let have = Set(notes.map(\.id))
        let add = a.notes.filter { !have.contains($0.id) }
        notes += add
        for o in a.oshis where !oshis.contains(where: { $0.id == o.id }) { oshis.append(o) }
        persist()
        return add.count
    }

    func importPasted(_ text: String) -> Int {
        let ns = TextIO.importPasted(text, journal: journalID, fallback: Date())
        notes += ns; persist()
        return ns.count
    }

    static func stamp(_ d: Date) -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmm"; return f.string(from: d)
    }


    func currentStreak(now: Date = Date(), cal: Calendar = .current) -> Int {
        let days = Set(notes.filter { $0.deletedAt == nil }.map { cal.startOfDay(for: $0.created) })
        var d = cal.startOfDay(for: now)
        if !days.contains(d) { d = cal.date(byAdding: .day, value: -1, to: d)! }
        var n = 0
        while days.contains(d) { n += 1; d = cal.date(byAdding: .day, value: -1, to: d)! }
        return n
    }

    var milestone: String? {
        let s = currentStreak(), total = notes.filter { $0.deletedAt == nil }.count
        let hit = [365, 100, 30, 7].first { s >= $0 }.map { "streak-\($0)" }
            ?? [1000, 100].first { total >= $0 }.map { "total-\($0)" }
        guard let hit, !prefs.dismissedMilestones.contains(hit) else { return nil }
        return hit
    }
}

extension JSONDecoder {
    static var iso: JSONDecoder { let j = JSONDecoder(); j.dateDecodingStrategy = .iso8601; return j }
}
extension JSONEncoder {
    static var iso: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = .sortedKeys; return e }
}
