import SwiftUI
import PhotosUI
import StoreKit

struct HomeView: View {
    let focusTick: Int
    let openSummary: () -> Void
    @EnvironmentObject var store: DiaryStore
    @EnvironmentObject var purchases: Purchases
    @State private var draft = ""
    @FocusState private var focused: Bool
    @State private var replyTo: Note?
    @State private var quoteOf: Note?
    @State private var editing: Note?
    @State private var heartEdit: Note?
    @State private var heartText = ""
    @State private var photo: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var showSettings = Launch.has("-open-settings")
    @State private var showJournals = false
    @State private var paywall = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.cream.ignoresSafeArea()
            ScrollView {
                LazyVStack(spacing: 10) {
                    ScreenHeader(title: L.t("tab.home")) {
                        HStack(spacing: 8) {
                            RoundIcon(system: "book.closed.fill", id: "home.journals") { showJournals = true }
                            RoundIcon(system: "gearshape", id: "home.settings") { showSettings = true }
                        }
                    }
                    composer
                    if !store.prefs.pinnedTags.isEmpty { tagRow }
                    if store.journalNotes.isEmpty { onboarding } else {
                        monthBanner
                        if let m = store.milestone { milestoneRow(m) }
                        ForEach(store.journalNotes.filter { $0.replyTo == nil }) { n in
                            NoteCard(note: n, onReply: { replyTo = n; focused = true }, onQuote: { quoteOf = n; focused = true },
                                     onEdit: { editing = n; draft = n.text; focused = true },
                                     onHeartEdit: { heartEdit = n; heartText = "\(n.hearts)" }, paywall: { paywall = true })
                        }
                    }
                }
                .padding(.horizontal, 14).padding(.bottom, 90)
            }
            .scrollDismissesKeyboard(.interactively)
            if let t = store.toast {
                Toast(text: t.text, action: t.undoNote == nil ? nil : L.t("toast.undo"), id: "toast") {
                    if let id = t.undoNote { store.undoDelete(id) }
                }
                .padding(.bottom, 16)
                .task(id: t) { try? await Task.sleep(nanoseconds: 6_000_000_000); if store.toast == t { store.toast = nil } }
            }
        }
        .onAppear { if store.journalNotes.isEmpty || Launch.has("-focus") { focused = true } }
        .onChange(of: focusTick) { _, _ in focused = true }
        .onChange(of: photo) { _, item in
            Task { if let d = try? await item?.loadTransferable(type: Data.self) { image = UIImage(data: d) } }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showJournals) { JournalPicker(paywall: $paywall) }
        .sheet(isPresented: $paywall) { PaywallView() }
        .alert(L.t("note.hearts.edit"), isPresented: Binding(get: { heartEdit != nil }, set: { if !$0 { heartEdit = nil } })) {
            TextField("0", text: $heartText).keyboardType(.numberPad)
            Button(L.t("common.save")) { if let n = heartEdit { store.update(n.id) { $0.hearts = min(Int(heartText) ?? $0.hearts, 99_999) } } }
            Button(L.t("common.cancel"), role: .cancel) {}
        }
    }


    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let r = replyTo ?? quoteOf ?? editing {
                HStack {
                    Text(L.t(editing != nil ? "compose.editing" : replyTo != nil ? "compose.replying" : "compose.quoting") + "「\(r.text.prefix(18))」")
                        .font(.system(size: 12, weight: .bold)).foregroundStyle(Color.mute).lineLimit(1)
                    Spacer()
                    Button { replyTo = nil; quoteOf = nil; if editing != nil { editing = nil; draft = "" } } label: { Image(systemName: "xmark.circle.fill") }
                        .foregroundStyle(Color.mute).accessibilityIdentifier("compose.cancelContext")
                }
                .padding(.horizontal, 6)
            }
            HStack(spacing: 8) {
                TextField(store.journalNotes.isEmpty ? L.t("compose.first") : L.t("compose.placeholder"), text: $draft, axis: .vertical)
                    .lineLimit(1...6).font(.system(size: 16)).focused($focused)
                    .accessibilityIdentifier("compose.field")
                PhotosPicker(selection: $photo, matching: .images) {
                    Image(systemName: image == nil ? "photo" : "photo.fill").foregroundStyle(image == nil ? Color.mute : Color.coral)
                        .frame(width: 32, height: 40)
                }
                .accessibilityIdentifier("compose.photo")
                Button(action: send) {
                    Text(L.t(editing == nil ? "compose.send" : "common.save")).font(.system(size: 15, weight: .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 14).frame(minHeight: 40).background(Color.coral, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty && image == nil)
                .accessibilityIdentifier("compose.send")
            }
            .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8)
            .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color(hex: 0xFFD2CB), lineWidth: 2))
            .shadow(color: .line, radius: 0, y: 3)
        }
    }

    private func send() {
        if let e = editing {
            let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            store.update(e.id) { $0.text = t; $0.tags = t.matches(of: /#([^\s#]+)/).map { "#" + $0.1 } }
            editing = nil
        } else {
            store.post(draft, replyTo: replyTo?.id, quoteOf: quoteOf?.id, image: image)
        }
        draft = ""; replyTo = nil; quoteOf = nil; image = nil; photo = nil
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private var tagRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(store.prefs.pinnedTags, id: \.self) { t in
                    Button(t) { draft += (draft.isEmpty || draft.hasSuffix(" ") ? "" : " ") + t + " " }
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(Color.coralInk)
                        .padding(.horizontal, 10).padding(.vertical, 6).background(Color.coralSoft, in: Capsule())
                }
            }
        }
    }


    @ViewBuilder private var monthBanner: some View {
        let cal = Calendar.current, now = Date()
        let lastDay = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        let left = lastDay - cal.component(.day, from: now)
        let count = store.monthNotes(now).count
        if left == 0 || Launch.has("-month-ready") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Art(name: "summary_card", size: 40)
                    Text(L.f("home.month.ready %@", L.monthTitle(now))).font(.system(size: 15, weight: .heavy)).foregroundStyle(Color.ink)
                }
                Text(L.f("home.month.ready.sub %d %d", count, SummaryBuilder.build(store.monthNotes(now), from: .distantPast, to: .distantFuture).longestStreak))
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ink)
                HStack(spacing: 10) {
                    BigButton(title: L.t("home.month.open"), id: "home.month.open") { openSummary() }
                    BigButton(title: L.t("common.share"), filled: false, id: "home.month.share") { openSummary() }
                }
            }
            .card(Color(hex: 0xFFF0B8), shadow: Color(hex: 0xEFD98A))
            .accessibilityElement(children: .contain).accessibilityIdentifier("home.month.ready")
        } else {
            Button(action: openSummary) {
                HStack(spacing: 8) {
                    Image(systemName: "gift.fill").foregroundStyle(Color.coral)
                    Text(L.f("home.month.progress %@ %d %d", L.monthTitle(now), left, count))
                        .font(.system(size: 14, weight: .bold)).foregroundStyle(Color(hex: 0x6B4E00)).lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, 12).padding(.vertical, 9).background(Color(hex: 0xFFF0B8), in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain).accessibilityIdentifier("home.month.progress")
        }
    }

    private func milestoneRow(_ m: String) -> some View {
        let parts = m.split(separator: "-"), n = Int(parts.last ?? "0") ?? 0
        return HStack(spacing: 10) {
            Image(systemName: "medal.fill").foregroundStyle(Color(hex: 0xE0A100)).font(.title3)
            Text(L.f(parts.first == "streak" ? "milestone.streak %d" : "milestone.total %d", n)).font(.system(size: 15, weight: .heavy))
            Spacer()
            Button(L.t("milestone.card")) { openSummary() }.font(.system(size: 12, weight: .bold)).foregroundStyle(Color.mute)
            Button { store.prefs.dismissedMilestones.append(m); store.persist() } label: { Image(systemName: "xmark") }
                .font(.system(size: 12, weight: .bold)).foregroundStyle(Color.mute).accessibilityIdentifier("milestone.dismiss")
        }
        .card().accessibilityElement(children: .contain).accessibilityIdentifier("home.milestone")
    }


    private var onboarding: some View {
        VStack(spacing: 10) {
            Art(name: "mascot_hello", size: 150).padding(.top, 8)
            Text(L.t("onboard.title")).font(.system(size: 22, weight: .heavy)).foregroundStyle(Color.ink).multilineTextAlignment(.center)
            Text(L.t("onboard.sub")).font(.system(size: 13)).foregroundStyle(Color.mute)
            if !store.prefs.replyChoiceMade {
                Text(L.t("onboard.who")).font(.system(size: 14, weight: .heavy)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                HStack(spacing: 8) {
                    choice("star.fill", "onboard.oshi") { addStarter(oshi: true) }
                    choice("person.2.fill", "onboard.follower") { addStarter(oshi: false) }
                    choice("moon.zzz.fill", "onboard.none") { store.prefs.replyChoiceMade = true; store.persist() }
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("home.onboarding")
    }

    private func choice(_ icon: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).foregroundStyle(Color.coral)
                Text(L.t(key)).font(.system(size: 14, weight: .bold)).foregroundStyle(Color.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 64).background(.white, in: RoundedRectangle(cornerRadius: 16)).shadow(color: .line, radius: 0, y: 2)
        }
        .buttonStyle(.plain).accessibilityIdentifier(key)
    }

    private func addStarter(oshi: Bool) {
        var o = Oshi(name: L.t(oshi ? "starter.oshi.name" : "starter.follower.name"), tone: oshi ? .casual : .polite,
                     callsYou: L.t("starter.you"), frequency: 1)
        o.preset = oshi ? "oshi_a" : "oshi_c"
        store.prefs.replyChoiceMade = true
        store.saveOshi(o, avatar: nil)
    }
}


struct NoteCard: View {
    let note: Note
    var onReply: () -> Void = {}
    var onQuote: () -> Void = {}
    var onEdit: () -> Void = {}
    var onHeartEdit: () -> Void = {}
    var paywall: () -> Void = {}
    var compact = false
    var forImage = false
    @EnvironmentObject var store: DiaryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Avatar(oshi: nil, size: 38, me: true)
                Text(L.t("me.name")).font(.system(size: 15, weight: .heavy)).foregroundStyle(Color.ink)
                if note.pinned { Image(systemName: "pin.fill").font(.caption).foregroundStyle(Color.coral) }
                Spacer()
                Text(Self.when(note.created)).font(.system(size: 13)).foregroundStyle(Color.mute)
            }
            Text(Self.highlight(note.text)).font(.system(size: 16)).foregroundStyle(Color.ink).lineSpacing(3)
                .padding(.leading, 46).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("note.text")
            if let m = note.media.first, let img = UIImage(contentsOfFile: store.media.appendingPathComponent(m).path) {
                Image(uiImage: img).resizable().scaledToFill().frame(height: 170).frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 14)).padding(.leading, 46)
            }
            if let q = note.quoteOf.flatMap(store.note) {
                Text(q.text).font(.system(size: 14)).foregroundStyle(Color.mute).lineLimit(3).padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.line, lineWidth: 1.5)).padding(.leading, 46)
            }
            if !compact { actions }
            ForEach(store.thread(of: note.id)) { r in
                Text("↳ " + r.text).font(.system(size: 15)).foregroundStyle(Color.ink).padding(.leading, 46)
            }
            ForEach(Array(note.oshiReplies.enumerated()), id: \.offset) { _, r in ReplyBubble(reply: r, paywall: paywall) }
            if store.typing.contains(note.id), let o = store.activeOshis.first {
                HStack(alignment: .bottom, spacing: 6) {
                    Avatar(oshi: o, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(o.name).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(hex: 0x8A6A00))
                        HStack(spacing: 4) { Text(L.t("reply.typing")).font(.system(size: 14)); TypingDots() }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Color.butterSoft, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18))
                    .overlay(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18).stroke(Color.butter, lineWidth: 2))
                }
                .padding(.leading, 30).accessibilityElement(children: .combine).accessibilityIdentifier("reply.typing")
            }
        }
        .card()
        .contextMenu { if !forImage { menu } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("note.card")
    }

    private var actions: some View {
        HStack(spacing: 18) {
            Button(action: onReply) { Label(L.t("note.reply"), systemImage: "arrowshape.turn.up.left") }.accessibilityIdentifier("note.reply")
            Button(action: onQuote) { Label(L.t("note.quote"), systemImage: "quote.opening") }.accessibilityIdentifier("note.quote")
            Button { store.update(note.id) { $0.hearts += 1 }; UIImpactFeedbackGenerator(style: .soft).impactOccurred() } label: {
                Label("\(note.hearts)", systemImage: note.hearts > 0 ? "heart.fill" : "heart")
                    .foregroundStyle(note.hearts > 0 ? Color.heart : Color.mute)
            }
            .accessibilityIdentifier("note.heart")
            Button { store.update(note.id) { $0.bookmarked.toggle() } } label: {
                Image(systemName: note.bookmarked ? "bookmark.fill" : "bookmark").foregroundStyle(note.bookmarked ? Color.coral : Color.mute)
            }
            .accessibilityIdentifier("note.bookmark")
            Spacer()
        }
        .labelStyle(.titleAndIcon).font(.system(size: 13, weight: .bold)).foregroundStyle(Color.mute)
        .buttonStyle(.plain).padding(.leading, 46)
    }

    @ViewBuilder private var menu: some View {
        Button { onEdit() } label: { Label(L.t("note.edit"), systemImage: "pencil") }
        Button { onHeartEdit() } label: { Label(L.t("note.hearts.edit"), systemImage: "heart.text.square") }
        Button { store.update(note.id) { $0.pinned.toggle() } } label: { Label(L.t(note.pinned ? "note.unpin" : "note.pin"), systemImage: "pin") }
        Button { onQuote() } label: { Label(L.t("note.quote"), systemImage: "quote.opening") }
        ShareLink(item: NoteShareItem(note: note, store: store), preview: SharePreview(L.t("app.name"))) {
            Label(L.t("common.share"), systemImage: "square.and.arrow.up")
        }
        Button(role: .destructive) { store.delete(note.id) } label: { Label(L.t("note.delete"), systemImage: "trash") }
    }

    static func when(_ d: Date) -> String {
        let s = Date().timeIntervalSince(d)
        if s < 120 { return L.t("time.now") }
        if Calendar.current.isDateInToday(d) { return L.time(d) }
        return d.formatted(.dateTime.month(.defaultDigits).day().hour().minute())
    }

    static func highlight(_ s: String) -> AttributedString {
        var a = AttributedString(s)
        for m in s.matches(of: /#[^\s#]+/) {
            if let r = Range(m.range, in: a) { a[r].foregroundColor = .coralInk; a[r].font = .system(size: 16, weight: .bold) }
        }
        return a
    }
}

struct ReplyBubble: View {
    let reply: OshiReply
    var paywall: () -> Void = {}
    @EnvironmentObject var store: DiaryStore

    var body: some View {
        let o = store.oshi(reply.oshiID)
        let (fill, stroke): (Color, Color) = switch reply.kind {
        case .ai: (.butterSoft, .butter)
        case .canned, .heart: (Color(hex: 0xF3EEE9), Color(hex: 0xE2D6CC))
        case .safety: (Color(hex: 0xFFEDEA), Color(hex: 0xFFB3AA))
        }
        HStack(alignment: .bottom, spacing: 6) {
            Avatar(oshi: o, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(o?.name ?? "").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(hex: 0x8A6A00))
                if reply.kind == .heart { Label(reply.text, systemImage: "heart.fill").font(.system(size: 15)) }
                else { Text(reply.text).font(.system(size: 15)).foregroundStyle(Color.ink).fixedSize(horizontal: false, vertical: true) }
                switch reply.kind {
                case .ai: Text(L.t("reply.ondevice")).font(.system(size: 11)).foregroundStyle(Color(hex: 0xA8946A))
                case .canned: Text(L.t("reply.canned")).font(.system(size: 11)).foregroundStyle(Color(hex: 0xA8946A))
                case .heart:
                    Button(action: paywall) { Text(L.f("reply.quota %d", ReplyRouter.freeDaily)).font(.system(size: 11)).foregroundStyle(Color(hex: 0xA8946A)) }
                        .buttonStyle(.plain).accessibilityIdentifier("reply.quota")
                case .safety: EmptyView()
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(fill, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18))
            .overlay(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18).stroke(stroke, lineWidth: 2))
        }
        .padding(.leading, 30)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reply.\(reply.kind.rawValue)")
        if reply.kind == .safety, reply.text == L.t("reply.safety.selfharm") {
            Link(destination: URL(string: "https://www.mhlw.go.jp/mamorouyokokoro/")!) {
                Label(L.t("reply.helpline"), systemImage: "heart.circle.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.coralInk)
            }
            .padding(.leading, 76).accessibilityIdentifier("reply.helpline")
        }
    }
}

struct TypingDots: View {
    @State private var on = false
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<3) { i in
                Circle().fill(Color(hex: 0xD9B44A)).frame(width: 6, height: 6).opacity(on ? 1 : 0.3)
                    .animation(.easeInOut(duration: 0.5).repeatForever().delay(Double(i) * 0.15), value: on)
            }
        }
        .onAppear { on = true }
    }
}

struct JournalPicker: View {
    @Binding var paywall: Bool
    @EnvironmentObject var store: DiaryStore
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""
    var body: some View {
        NavigationStack {
            List {
                ForEach(store.journals) { j in
                    Button { store.prefs.journalID = j.id; store.persist(); dismiss() } label: {
                        HStack { Text(j.name).foregroundStyle(Color.ink); Spacer(); if j.id == store.journalID { Image(systemName: "checkmark").foregroundStyle(Color.coral) } }
                    }
                }
                HStack {
                    TextField(L.t("journal.new"), text: $newName).accessibilityIdentifier("journal.name")
                    Button(L.t("common.add")) {
                        guard !newName.isEmpty else { return }
                        if store.journals.count >= store.journalLimit { dismiss(); paywall = true; return }
                        store.journals.append(Journal(name: newName)); newName = ""; store.persist()
                    }
                    .accessibilityIdentifier("journal.add")
                }
            }
            .navigationTitle(L.t("journal.title")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L.t("common.done")) { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}
