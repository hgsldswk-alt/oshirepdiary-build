import SwiftUI
import LocalAuthentication

@main
struct OshiRepApp: App {
    @StateObject private var store = DiaryStore()
    @StateObject private var purchases = Purchases.shared
    @StateObject private var lock = AppLock()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store).environmentObject(purchases).environmentObject(lock)
                .environment(\.accent, purchases.hasPro ? store.prefs.theme.accent : .coral)
                .dynamicTypeSize(store.prefs.fontScale > 1.05 ? .xLarge : store.prefs.fontScale < 0.95 ? .medium : .large)
                .task {
                    lock.lockIfNeeded(store.prefs.lockEnabled || Launch.has("-locked"))
                    await purchases.start()
                    store.cloud = CloudSync(store: store)
                    store.cloud?.start()
                }
                .onChange(of: phase) { _, p in if p == .background { lock.lockIfNeeded(store.prefs.lockEnabled) } }
        }
    }
}

@MainActor
final class AppLock: ObservableObject {
    @Published var locked = false
    func lockIfNeeded(_ enabled: Bool) { if enabled { locked = true } }
    func unlock() {
        if Launch.uiTesting { locked = false; return }
        let c = LAContext()
        c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: L.t("lock.reason")) { ok, _ in
            Task { @MainActor in if ok { self.locked = false } }
        }
    }
}

enum Tab: Hashable { case home, search, calendar, oshi, summary }

struct RootView: View {
    @EnvironmentObject var store: DiaryStore
    @EnvironmentObject var lock: AppLock
    @State private var tab: Tab = Launch.has("-tab-summary") ? .summary : Launch.has("-tab-oshi") ? .oshi
        : Launch.has("-tab-calendar") ? .calendar : Launch.has("-tab-search") ? .search : .home
    @State private var composeFocus = 0
    @State private var incomingCode: String?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            if Launch.has("-widget-shot") { WidgetShowcase().zIndex(2) }
            TabView(selection: $tab) {
                HomeView(focusTick: composeFocus, openSummary: { tab = .summary })
                    .tabItem { Label(L.t("tab.home"), systemImage: "house.fill") }.tag(Tab.home)
                SearchView().tabItem { Label(L.t("tab.search"), systemImage: "magnifyingglass") }.tag(Tab.search)
                CalendarScreen().tabItem { Label(L.t("tab.calendar"), systemImage: "calendar") }.tag(Tab.calendar)
                OshiListView(incoming: $incomingCode).tabItem { Label(L.t("tab.oshi"), systemImage: "star.fill") }.tag(Tab.oshi)
                SummaryScreen().tabItem { Label(L.t("tab.summary"), systemImage: "gift.fill") }.tag(Tab.summary)
            }
            .tint(Color.coral)
            if lock.locked { LockScreen().transition(.opacity) }
        }
        .onChange(of: phase) { _, p in
            guard p == .active, let d = UserDefaults(suiteName: WidgetFeed.groupID) else { return }
            let t = d.double(forKey: "compose.requested")
            if t > 0, Date().timeIntervalSince1970 - t < 15 { d.removeObject(forKey: "compose.requested"); tab = .home; composeFocus += 1 }
        }
        .onOpenURL { url in
            if url.scheme == "oshirep", url.host == "compose" { tab = .home; composeFocus += 1 }
            else if url.isFileURL, let s = try? String(contentsOf: url, encoding: .utf8) { incomingCode = s; tab = .oshi }
            else if url.scheme == "oshirep", url.host == "oshi", let q = url.query { incomingCode = q.removingPercentEncoding; tab = .oshi }
        }
    }
}

struct LockScreen: View {
    @EnvironmentObject var lock: AppLock
    @EnvironmentObject var store: DiaryStore
    var body: some View {
        ZStack {
            Color.cream.ignoresSafeArea()
            VStack(spacing: 14) {
                Spacer()
                Art(name: "lock", size: 150)
                Text(L.t("lock.title")).font(.system(size: 22, weight: .heavy)).foregroundStyle(Color.ink)
                Text(L.t("lock.sub")).font(.system(size: 14)).foregroundStyle(Color.mute).multilineTextAlignment(.center)
                BigButton(title: L.t("lock.open"), id: "lock.open") { lock.unlock() }
                if store.cloud?.status == .failed {
                    Label(L.t("cloud.failed"), systemImage: "icloud.slash").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(hex: 0x8A4B00)).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(hex: 0xFFE9D6), in: RoundedRectangle(cornerRadius: 14))
                }
                Spacer(); Spacer()
            }
            .padding(.horizontal, 20)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lock.screen")
    }
}

struct WidgetShowcase: View {
    @EnvironmentObject var store: DiaryStore
    var body: some View {
        let recent = store.journalNotes.filter { $0.replyTo == nil }.prefix(3).map(\.text)
        ZStack {
            LinearGradient(colors: [Color(hex: 0x5A3D52), Color(hex: 0xC06A5C), Color(hex: 0xF0A07A)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 14) {
                Text(Date().formatted(.dateTime.month().day().weekday(.wide))).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                Text(Date().formatted(date: .omitted, time: .shortened)).font(.system(size: 76, weight: .thin)).foregroundStyle(.white)
                HStack(spacing: 10) {
                    pill("bubble.left.fill", L.t("widget.compose"))
                    pill("gift.fill", L.f("widget.month %d", store.monthNotes(Date()).count))
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack { Text(L.t("app.name")).font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.coralInk); Spacer()
                        Text(L.f("widget.month %d", store.monthNotes(Date()).count)).font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.coralInk) }
                    ForEach(Array(recent.enumerated()), id: \.offset) { _, t in Text("・" + t).font(.system(size: 14)).foregroundStyle(Color.ink).lineLimit(1) }
                    Text(L.t("widget.compose")).font(.system(size: 16, weight: .heavy)).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 40)
                        .background(Color.coral, in: RoundedRectangle(cornerRadius: 14))
                }
                .padding(16).background(Color.cream.opacity(0.95), in: RoundedRectangle(cornerRadius: 24))
                Spacer()
                Text(L.t("widget.showcase.caption")).font(.system(size: 15, weight: .bold)).foregroundStyle(.white).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 20).padding(.top, 50).padding(.bottom, 40)
        }
        .accessibilityIdentifier("widget.showcase")
    }
    private func pill(_ icon: String, _ t: String) -> some View {
        Label(t, systemImage: icon).font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 8).background(.white.opacity(0.22), in: Capsule())
    }
}
