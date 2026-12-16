import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct OshiListView: View {
    @Binding var incoming: String?
    @EnvironmentObject var store: DiaryStore
    @EnvironmentObject var purchases: Purchases
    @State private var editing: Oshi?
    @State private var importing = Launch.has("-import") ? (Launch.has("-bad-code") ? "OR1:@@broken" : Self.sampleCode) : nil as String?
    @State private var paywall = false

    static var sampleCode: String {
        var o = Oshi(name: L.isJapanese ? "レン" : "Ren", tone: .butler, suffix: L.isJapanese ? "〜でございます" : "", callsYou: L.isJapanese ? "お嬢様" : "my lady", frequency: 1, emojis: ["☕️", "✨"])
        o.canned = L.isJapanese ? ["おかえりなさいませ", "本日もお美しい", "殺す"] : ["Welcome home", "Lovely as ever", "kill you"]
        let code = OshiCode.encode(Oshi(name: o.name, tone: o.tone, suffix: o.suffix, callsYou: o.callsYou, frequency: 1, emojis: o.emojis, canned: []))
        let p = OshiCode.Payload(name: o.name, tone: o.tone, suffix: o.suffix, callsYou: o.callsYou, frequency: 1, emojis: o.emojis, canned: o.canned)
        let b = ((try? JSONEncoder().encode(p))?.base64EncodedString() ?? "").replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return b.isEmpty ? code : OshiCode.prefix + b
    }

    var body: some View {
        ZStack {
            Color.cream.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 10) {
                    ScreenHeader(title: L.t("tab.oshi")) {
                        RoundIcon(system: "plus", id: "oshi.add") { add() }
                    }
                    if store.oshis.isEmpty {
                        VStack(spacing: 8) {
                            Art(name: "mascot_empty", size: 120)
                            Text(L.t("oshi.empty")).font(.system(size: 16, weight: .heavy)).multilineTextAlignment(.center)
                        }
                        .padding(.vertical, 16)
                    }
                    ForEach(store.oshis) { o in
                        HStack(spacing: 12) {
                            Button { editing = o } label: {
                                HStack(spacing: 12) {
                                    Avatar(oshi: o, size: 46)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(o.name).font(.system(size: 16, weight: .heavy)).foregroundStyle(Color.ink)
                                        Text("\(Self.toneName(o.tone))・\(Self.freqName(o.frequency))").font(.system(size: 12)).foregroundStyle(Color.mute)
                                    }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityIdentifier("oshi.row")
                            Toggle(o.name, isOn: Binding(get: { o.enabled ?? true }, set: { v in var x = o; x.enabled = v; store.saveOshi(x, avatar: nil) }))
                                .labelsHidden().tint(Color.coral).accessibilityIdentifier("oshi.enabled")
                        }
                        .padding(.vertical, 8).rowStyle()
                    }
                    BigButton(title: L.t("oshi.paste"), filled: false, id: "oshi.paste") {
                        importing = UIPasteboard.general.string ?? ""
                    }
                    Text(L.t("oshi.limit.note")).font(.system(size: 12)).foregroundStyle(Color.mute).multilineTextAlignment(.center)
                }
                .padding(.horizontal, 14).padding(.bottom, 30)
            }
        }
        .sheet(item: $editing) { OshiEditor(oshi: $0) }
        .sheet(isPresented: Binding(get: { importing != nil }, set: { if !$0 { importing = nil } })) {
            CodeImportView(code: importing ?? "", paywall: $paywall)
        }
        .sheet(isPresented: $paywall) { PaywallView() }
        .onChange(of: incoming) { _, v in if let v { importing = v; incoming = nil } }
    }

    private func add() {
        if store.oshis.count >= store.oshiLimit { paywall = true; return }
        var o = Oshi(name: "", tone: .casual, callsYou: L.t("starter.you"))
        o.preset = ["oshi_a", "oshi_b", "oshi_c", "oshi_d"][store.oshis.count % 4]
        editing = o
    }

    static func toneName(_ t: Oshi.Tone) -> String { L.t("tone.\(t.rawValue)") }
    static func freqName(_ f: Double) -> String { L.t(f >= 0.99 ? "freq.always" : f >= 0.5 ? "freq.often" : "freq.sometimes") }
}

struct OshiEditor: View {
    @State var oshi: Oshi
    @EnvironmentObject var store: DiaryStore
    @Environment(\.dismiss) private var dismiss
    @State private var photo: PhotosPickerItem?
    @State private var picked: UIImage?
    @State private var showCode = false
    @State private var newLine = ""

    var body: some View {
        ZStack {
            Color.cream.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ScreenHeader(title: L.t(store.oshis.contains { $0.id == oshi.id } ? "oshi.edit" : "oshi.new")) {
                        RoundIcon(system: "xmark", id: "oshi.close") { dismiss() }
                    }
                    PhotosPicker(selection: $photo, matching: .images) {
                        VStack(spacing: 4) {
                            Group {
                                if let picked { Image(uiImage: picked).resizable().scaledToFill() } else { Avatar(oshi: oshi, size: 92) }
                            }
                            .frame(width: 92, height: 92).clipShape(Circle())
                            Text(L.t("oshi.photo")).font(.system(size: 12)).foregroundStyle(Color.mute)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("oshi.photo")
                    field(L.t("oshi.name"), text: $oshi.name, id: "oshi.name")
                    Text(L.t("oshi.tone")).font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.mute)
                    FlowChips(items: Oshi.Tone.allCases.map { ($0.rawValue, OshiListView.toneName($0)) }, selected: oshi.tone.rawValue) {
                        oshi.tone = Oshi.Tone(rawValue: $0) ?? .casual
                    }
                    field(L.t("oshi.suffix"), text: $oshi.suffix, id: "oshi.suffix")
                    field(L.t("oshi.calls"), text: $oshi.callsYou, id: "oshi.calls")
                    HStack {
                        Text(L.t("oshi.freq")).font(.system(size: 15, weight: .bold))
                        Spacer()
                        Picker("", selection: $oshi.frequency) {
                            Text(L.t("freq.always")).tag(1.0); Text(L.t("freq.often")).tag(0.6); Text(L.t("freq.sometimes")).tag(0.3)
                        }
                        .tint(Color.coralInk)
                    }
                    .rowStyle()
                    field(L.t("oshi.emojis"), text: Binding(get: { oshi.emojis.joined() }, set: { oshi.emojis = Array($0.map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.prefix(5)) }), id: "oshi.emojis")
                    Text(L.f("oshi.canned %d", oshi.canned.count)).font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.mute)
                    ForEach(oshi.canned, id: \.self) { line in
                        HStack { Text(line).font(.system(size: 14)); Spacer(); Button { oshi.canned.removeAll { $0 == line } } label: { Image(systemName: "minus.circle.fill").foregroundStyle(Color.mute) } }.rowStyle()
                    }
                    if oshi.canned.count < 30 {
                        HStack {
                            TextField(L.t("oshi.canned.add"), text: $newLine).accessibilityIdentifier("oshi.canned.field")
                            Button(L.t("common.add")) {
                                let t = newLine.trimmingCharacters(in: .whitespaces)
                                if !t.isEmpty, SafetyFilter.check(t) == .ok { oshi.canned.append(String(t.prefix(60))) }
                                newLine = ""
                            }
                            .foregroundStyle(Color.coralInk)
                        }
                        .rowStyle()
                    }
                    HStack(spacing: 10) {
                        BigButton(title: L.t("common.save"), id: "oshi.save") {
                            if oshi.name.trimmingCharacters(in: .whitespaces).isEmpty { oshi.name = L.t("starter.oshi.name") }
                            store.saveOshi(oshi, avatar: picked); dismiss()
                        }
                        BigButton(title: L.t("oshi.code"), filled: false, id: "oshi.code") { showCode = true }
                    }
                    if store.oshis.contains(where: { $0.id == oshi.id }) {
                        Button(role: .destructive) { store.removeOshi(oshi.id); dismiss() } label: { Text(L.t("oshi.remove")).frame(maxWidth: .infinity) }
                            .padding(.top, 6)
                    }
                }
                .padding(.horizontal, 14).padding(.bottom, 30)
            }
        }
        .onChange(of: photo) { _, item in Task { if let d = try? await item?.loadTransferable(type: Data.self) { picked = UIImage(data: d) } } }
        .sheet(isPresented: $showCode) { CodeShareView(oshi: oshi) }
    }

    private func field(_ label: String, text: Binding<String>, id: String) -> some View {
        HStack {
            Text(label).font(.system(size: 15, weight: .bold)).foregroundStyle(Color.ink)
            TextField("", text: text).multilineTextAlignment(.trailing).foregroundStyle(Color.mute).accessibilityIdentifier(id)
        }
        .rowStyle()
    }
}

struct FlowChips: View {
    let items: [(String, String)]
    let selected: String
    let pick: (String) -> Void
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 6)], alignment: .leading, spacing: 8) {
            ForEach(items, id: \.0) { k, v in
                Button { pick(k) } label: {
                    Text(v).font(.system(size: 14, weight: .bold)).foregroundStyle(k == selected ? .white : Color.ink)
                        .padding(.horizontal, 10).frame(minHeight: 36).frame(maxWidth: .infinity)
                        .background(k == selected ? Color.ink : .white, in: Capsule()).shadow(color: .line, radius: 0, y: 2)
                }
                .buttonStyle(.plain).accessibilityIdentifier("tone.\(k)")
            }
        }
    }
}

struct CodeShareView: View {
    let oshi: Oshi
    @Environment(\.dismiss) private var dismiss
    var code: String { OshiCode.encode(oshi) }
    var file: URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("\(oshi.name.isEmpty ? "oshi" : oshi.name).oshi")
        try? code.write(to: u, atomically: true, encoding: .utf8)
        return u
    }
    var body: some View {
        ZStack {
            Color.cream.ignoresSafeArea()
            VStack(spacing: 12) {
                ScreenHeader(title: L.t("oshi.code")) { RoundIcon(system: "xmark", id: "code.close") { dismiss() } }
                QRView(text: "oshirep://oshi?" + (code.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? code))
                    .frame(width: 180, height: 180).padding(10).background(.white, in: RoundedRectangle(cornerRadius: 16))
                Text(code).font(.system(size: 12, design: .monospaced)).foregroundStyle(Color(hex: 0x6D5A52)).lineLimit(4)
                    .padding(10).background(.white, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: 0xFFB8AE), style: StrokeStyle(lineWidth: 2, dash: [5])))
                HStack(spacing: 10) {
                    BigButton(title: L.t("code.copy"), id: "code.copy") { UIPasteboard.general.string = code }
                    ShareLink(item: file) {
                        Text(L.t("code.file")).font(.system(size: 18, weight: .heavy)).foregroundStyle(Color.coralInk).frame(maxWidth: .infinity, minHeight: 52)
                            .background(.white, in: RoundedRectangle(cornerRadius: 18)).shadow(color: Color(hex: 0xEBD5C6), radius: 0, y: 4)
                    }
                    .accessibilityIdentifier("code.file")
                }
                Text(L.t("code.privacy")).font(.system(size: 12)).foregroundStyle(Color.mute).multilineTextAlignment(.center)
                Spacer()
            }
            .padding(.horizontal, 16)
        }
    }
}

struct CodeImportView: View {
    let code: String
    @Binding var paywall: Bool
    @EnvironmentObject var store: DiaryStore
    @Environment(\.dismiss) private var dismiss
    @State private var added: String?

    var body: some View {
        let decoded = OshiCode.decode(code)
        ZStack {
            Color.cream.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ScreenHeader(title: L.t("import.title")) { RoundIcon(system: "xmark", id: "import.close") { dismiss() } }
                    if let d = decoded, added == nil {
                        Text(code).font(.system(size: 12, design: .monospaced)).foregroundStyle(Color(hex: 0x6D5A52)).lineLimit(3)
                            .padding(10).background(.white, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: 0xFFB8AE), style: StrokeStyle(lineWidth: 2, dash: [5])))
                        VStack(alignment: .leading, spacing: 4) {
                            HStack { Avatar(oshi: d.oshi, size: 40); Text(d.oshi.name).font(.system(size: 16, weight: .heavy)); Spacer()
                                Text(OshiListView.toneName(d.oshi.tone) + (d.oshi.suffix.isEmpty ? "" : "・" + d.oshi.suffix)).font(.system(size: 12)).foregroundStyle(Color.mute) }
                            Text(L.f("import.calls %@", d.oshi.callsYou)).font(.system(size: 13))
                            if !d.oshi.emojis.isEmpty { Text(L.f("import.emojis %@", d.oshi.emojis.joined())).font(.system(size: 13)) }
                        }
                        .card()
                        Text(L.f("import.canned %d", d.oshi.canned.count)).font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.mute)
                        ForEach(d.oshi.canned, id: \.self) { Label($0, systemImage: "checkmark").font(.system(size: 14)).rowStyle() }
                        ForEach(d.dropped, id: \.self) { _ in
                            Label(L.t("import.dropped"), systemImage: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Color.heart)
                                .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .background(Color(hex: 0xFFEDEA), in: RoundedRectangle(cornerRadius: 16))
                                .accessibilityIdentifier("import.dropped")
                        }
                        Text(L.t("import.nophoto")).font(.system(size: 12)).foregroundStyle(Color.mute)
                        BigButton(title: L.t("import.add"), id: "import.add") {
                            if store.oshis.count >= store.oshiLimit { dismiss(); paywall = true; return }
                            var o = d.oshi; o.preset = "oshi_b"
                            store.saveOshi(o, avatar: nil); added = o.name
                        }
                    } else if let added {
                        Label(L.f("import.done %@", added), systemImage: "checkmark").font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color(hex: 0x2E7D32)).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(hex: 0xE3F4E1), in: RoundedRectangle(cornerRadius: 14)).accessibilityIdentifier("import.done")
                    } else {
                        VStack(spacing: 8) {
                            Art(name: "torn", size: 160)
                            Text(L.t("import.bad")).font(.system(size: 20, weight: .heavy)).multilineTextAlignment(.center)
                            Text(L.t("import.bad.sub")).font(.system(size: 13)).foregroundStyle(Color.mute)
                        }
                        .frame(maxWidth: .infinity).accessibilityIdentifier("import.bad")
                        BigButton(title: L.t("import.repaste"), filled: false, id: "import.repaste") { dismiss() }
                    }
                }
                .padding(.horizontal, 14).padding(.bottom, 30)
            }
        }
    }
}
