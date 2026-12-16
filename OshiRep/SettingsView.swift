import SwiftUI
import UIKit
import CoreText
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var store: DiaryStore
    @EnvironmentObject var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    @State private var paywall = false
    @State private var pasteImport = false
    @State private var pasted = ""
    @State private var result: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink { DataView() } label: { Label(L.t("data.title"), systemImage: "externaldrive.fill.badge.checkmark") }
                        .accessibilityIdentifier("settings.data")
                    Toggle(isOn: Binding(get: { store.prefs.lockEnabled }, set: { store.prefs.lockEnabled = $0; store.persist() })) {
                        Label(L.t("settings.lock"), systemImage: "lock.fill")
                    }
                    .tint(Color.coral).accessibilityIdentifier("settings.lock")
                } footer: { Text(L.t("settings.lock.footer")) }

                Section(L.t("settings.replies")) {
                    Text(Replier.aiAvailable ? L.t("settings.ai.on") : L.t("settings.ai.off")).font(.footnote)
                    if !purchases.hasPro {
                        Text(L.f("settings.quota %d %d", store.prefs.quota.current(now: Date()), ReplyRouter.freeDaily)).font(.footnote)
                    }
                }

                Section(L.t("settings.look")) {
                    Picker(L.t("settings.theme"), selection: Binding(get: { store.prefs.theme }, set: { t in
                        if t != .coral && !purchases.hasPro { paywall = true } else { store.prefs.theme = t; store.persist() }
                    })) { ForEach(Theme.allCases, id: \.self) { Text($0.name).tag($0) } }
                    Picker(L.t("settings.font"), selection: Binding(get: { store.prefs.fontScale }, set: { store.prefs.fontScale = $0; store.persist() })) {
                        Text(L.t("font.small")).tag(0.9); Text(L.t("font.normal")).tag(1.0); Text(L.t("font.large")).tag(1.1)
                    }
                    NavigationLink { TagEditor() } label: { Text(L.t("settings.tags")) }
                }

                Section(L.t("settings.import")) {
                    Button(L.t("settings.import.paste")) { pasteImport = true }.accessibilityIdentifier("settings.importPaste")
                    NavigationLink { DeletedView() } label: { Text(L.f("settings.deleted %d", store.deletedNotes.count)) }
                }

                Section(L.t("settings.purchase")) {
                    Button(purchases.hasPro ? L.t("paywall.owned") : L.t("settings.unlock")) { paywall = true }.accessibilityIdentifier("settings.unlock")
                    Button(L.t("paywall.restore")) { Task { await purchases.restore() } }
                    Link(L.t("settings.contact"), destination: URL(string: "mailto:2522855586@qq.com?subject=OshiRep")!)
                }
                if let result { Text(result).font(.footnote).foregroundStyle(Color.mute) }
            }
            .scrollContentBackground(.hidden).background(Color.cream)
            .navigationTitle(L.t("settings.title")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L.t("common.done")) { dismiss() }.accessibilityIdentifier("settings.done") } }
            .sheet(isPresented: $paywall) { PaywallView() }
            .alert(L.t("settings.import.paste"), isPresented: $pasteImport) {
                TextField(L.t("settings.import.hint"), text: $pasted)
                Button(L.t("common.add")) { result = L.f("import.count %d", store.importPasted(pasted)); pasted = "" }
                Button(L.t("common.cancel"), role: .cancel) {}
            } message: { Text(L.t("settings.import.hint")) }
        }
    }
}

struct DataView: View {
    @EnvironmentObject var store: DiaryStore
    @EnvironmentObject var purchases: Purchases
    @State private var confirm: URL?
    @State private var importFile = false
    @State private var msg: String?
    @State private var paywall = false

    private var dailies: [URL] { ((try? store.snapshots.dailies()) ?? []).sorted { $0.lastPathComponent > $1.lastPathComponent } }
    private var upgrades: [URL] {
        let dir = store.snapshots.dir
        return ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("upgrade-") }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.cream.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ScreenHeader(title: L.t("data.title")) { EmptyView() }
                    Art(name: "shield", size: 120).frame(maxWidth: .infinity)
                    Text(L.t("data.auto")).font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.mute)
                    HStack { Text(L.t("data.daily")).font(.system(size: 15, weight: .bold)); Spacer(); Text(L.f("data.daily.count %d", dailies.count)).foregroundStyle(Color.mute) }.rowStyle()
                    ForEach(dailies.prefix(3), id: \.self) { u in snapRow(u, title: Self.label(u)) }
                    ForEach(upgrades.prefix(2), id: \.self) { u in snapRow(u, title: Self.label(u)) }
                    Text("iCloud").font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.mute).padding(.top, 4)
                    Toggle(isOn: Binding(get: { store.prefs.iCloudEnabled }, set: { v in
                        store.prefs.iCloudEnabled = v; store.prefs.iCloudAsked = true; store.persist()
                        if v { Task { await store.cloud?.pullThenPush() } }
                    })) { Text(L.t("data.icloud")).font(.system(size: 15, weight: .bold)) }
                        .tint(Color(hex: 0x34C759)).rowStyle().accessibilityIdentifier("data.icloud")
                    Text(cloudLine).font(.system(size: 12)).foregroundStyle(Color.mute).padding(.horizontal, 4)
                    Text(L.t("data.export")).font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.mute).padding(.top, 4)
                    HStack(spacing: 8) {
                        ShareLink(item: exportFile("txt", TextIO.export(Array(store.journalNotes.reversed())))) { chip(L.t("data.text")) }.accessibilityIdentifier("data.text")
                        ShareLink(item: exportFile("json", String(data: (try? store.snapshots.encode(store.archive)) ?? Data(), encoding: .utf8) ?? "")) { chip("JSON") }
                            .accessibilityIdentifier("data.json")
                        if purchases.hasPro { ShareLink(item: PDFExport.make(Array(store.journalNotes.reversed()))) { chip("PDF") }.accessibilityIdentifier("data.pdf") }
                        else { Button { paywall = true } label: { chip("PDF 👑") }.buttonStyle(.plain).accessibilityIdentifier("data.pdf") }
                    }
                    Button { importFile = true } label: { chip(L.t("data.importJSON")) }.buttonStyle(.plain).accessibilityIdentifier("data.import")
                    if let msg { Text(msg).font(.footnote).foregroundStyle(Color.mute) }
                }
                .padding(.horizontal, 14).padding(.bottom, 40)
            }
            if let u = confirm { restoreSheet(u) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .fileImporter(isPresented: $importFile, allowedContentTypes: [.json]) { r in
            guard case .success(let url) = r else { return }
            let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
            if let d = try? Data(contentsOf: url), let n = try? store.importArchive(d) { msg = L.f("import.count %d", n) } else { msg = L.t("import.failed") }
        }
        .sheet(isPresented: $paywall) { PaywallView() }
    }

    private var cloudLine: String {
        switch store.cloud?.status ?? .off {
        case .off: return L.t("cloud.off")
        case .syncing: return L.t("cloud.syncing")
        case .ok(let d): return L.f("cloud.ok %@", d.formatted(.relative(presentation: .named)))
        case .failed: return L.t("cloud.failed")
        }
    }

    private func chip(_ t: String) -> some View {
        Text(t).font(.system(size: 14, weight: .bold)).foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 44)
            .background(.white, in: RoundedRectangle(cornerRadius: 14)).shadow(color: .line, radius: 0, y: 2)
    }

    private func snapRow(_ u: URL, title: String) -> some View {
        Button { confirm = u } label: {
            HStack { Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(Color.ink); Spacer()
                Text(L.t("data.restore")).font(.system(size: 13)).foregroundStyle(Color.mute); Image(systemName: "chevron.right").font(.caption).foregroundStyle(Color.mute) }
                .rowStyle()
        }
        .buttonStyle(.plain).accessibilityIdentifier("data.snapshot")
    }

    private func restoreSheet(_ u: URL) -> some View {
        let a = try? store.snapshots.load(u)
        return ZStack(alignment: .bottom) {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { confirm = nil }
            VStack(spacing: 10) {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 30)).foregroundStyle(Color.ink)
                Text(L.f("restore.title %@", Self.label(u))).font(.system(size: 20, weight: .heavy)).multilineTextAlignment(.center)
                Text(L.f("restore.sub %d %d", a?.notes.count ?? 0, a?.oshis.count ?? 0)).font(.system(size: 13)).foregroundStyle(Color.mute).multilineTextAlignment(.center)
                BigButton(title: L.t("restore.ok"), id: "restore.ok") { try? store.restore(u); confirm = nil; msg = L.t("restore.done") }
                BigButton(title: L.t("common.cancel"), filled: false, id: "restore.cancel") { confirm = nil }
            }
            .padding(22).frame(maxWidth: .infinity)
            .background(Color.cream, in: UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30))
            .accessibilityElement(children: .contain).accessibilityIdentifier("restore.sheet")
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func exportFile(_ ext: String, _ body: String) -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("OshiRep-\(DiaryStore.stamp(Date())).\(ext)")
        try? body.write(to: u, atomically: true, encoding: .utf8)
        return u
    }

    static func label(_ u: URL) -> String {
        let n = u.deletingPathExtension().lastPathComponent
        if n.hasPrefix("upgrade-before-restore") { return L.t("data.beforeRestore") }
        if n.hasPrefix("upgrade-") {
            let p = n.dropFirst(8).components(separatedBy: "-to-")
            return L.f("data.upgrade %@ %@", p.first ?? "", p.last ?? "")
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: u.path)
        let d = attrs?[.modificationDate] as? Date ?? Date()
        return d.formatted(.dateTime.month(.defaultDigits).day().hour().minute())
    }
}

struct DeletedView: View {
    @EnvironmentObject var store: DiaryStore
    var body: some View {
        List {
            if store.deletedNotes.isEmpty { Text(L.t("deleted.none")).foregroundStyle(Color.mute) }
            ForEach(store.deletedNotes) { n in
                HStack {
                    Text(n.text).lineLimit(2)
                    Spacer()
                    Button(L.t("deleted.restore")) { store.restoreDeleted(n.id) }.foregroundStyle(Color.coralInk)
                }
            }
        }
        .navigationTitle(L.t("deleted.title"))
    }
}

struct TagEditor: View {
    @EnvironmentObject var store: DiaryStore
    @State private var new = ""
    var body: some View {
        List {
            ForEach(store.prefs.pinnedTags, id: \.self) { Text($0) }
                .onDelete { store.prefs.pinnedTags.remove(atOffsets: $0); store.persist() }
            HStack {
                TextField("#", text: $new)
                Button(L.t("common.add")) {
                    var t = new.trimmingCharacters(in: .whitespaces); if t.isEmpty { return }
                    if !t.hasPrefix("#") { t = "#" + t }
                    store.prefs.pinnedTags.append(t); new = ""; store.persist()
                }
            }
        }
        .navigationTitle(L.t("settings.tags"))
    }
}

enum PDFExport {
    static func make(_ notes: [Note]) -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("OshiRep.pdf")
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let text = TextIO.export(notes)
        let attr: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12)]
        let r = UIGraphicsPDFRenderer(bounds: page)
        try? r.writePDF(to: u) { ctx in
            let s = NSAttributedString(string: text, attributes: attr)
            let setter = CTFramesetterCreateWithAttributedString(s)
            var start = 0
            repeat {
                ctx.beginPage()
                let path = CGPath(rect: page.insetBy(dx: 40, dy: 40), transform: nil)
                let frame = CTFramesetterCreateFrame(setter, CFRange(location: start, length: 0), path, nil)
                let c = ctx.cgContext
                c.saveGState(); c.translateBy(x: 0, y: page.height); c.scaleBy(x: 1, y: -1)
                CTFrameDraw(frame, c); c.restoreGState()
                let vis = CTFrameGetVisibleStringRange(frame)
                start += max(vis.length, 1)
            } while start < s.length
        }
        return u
    }
}
