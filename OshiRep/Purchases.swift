import SwiftUI
import StoreKit

@MainActor
final class Purchases: ObservableObject {
    static let shared = Purchases()
    static let proID = "com.hgsldswk.oshirepdiary.pro"

    @Published private(set) var purchased = UserDefaults.standard.bool(forKey: "pro")
    @Published private(set) var product: Product?
    @Published private(set) var busy = false
    @Published var failed = false
    @Published var message: String?
    private var listener: Task<Void, Never>?

    var hasPro: Bool {
        if Launch.uiTesting { return Launch.proForTests }
        return purchased
    }
    var displayPrice: String? { Launch.uiTesting ? (L.isJapanese ? "¥600" : "$3.99") : product?.displayPrice }

    func start() async {
        guard listener == nil, !Launch.uiTesting else { return }
        listener = Task { [weak self] in
            for await r in StoreKit.Transaction.updates {
                if case .verified(let t) = r, t.productID == Self.proID { await self?.apply(t) }
            }
        }
        await refresh()
        product = try? await Product.products(for: [Self.proID]).first
    }

    func refresh() async {
        var owned = false
        for await r in StoreKit.Transaction.currentEntitlements {
            if case .verified(let t) = r, t.productID == Self.proID, t.revocationDate == nil { owned = true }
        }
        set(owned)
    }

    func buy() async {
        if Launch.uiTesting { failed = Launch.has("-buy-fails"); return }
        if product == nil { product = try? await Product.products(for: [Self.proID]).first }
        guard !busy, let product else { failed = true; return }
        busy = true; defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let t)): await apply(t)
            case .success(.unverified): failed = true
            case .pending: message = L.t("paywall.pending")
            case .userCancelled: break
            @unknown default: break
            }
        } catch { failed = true }
    }

    func restore() async {
        guard !busy, !Launch.uiTesting else { return }
        busy = true; defer { busy = false }
        do { try await AppStore.sync(); await refresh(); message = L.t(hasPro ? "paywall.restored" : "paywall.none") }
        catch { message = L.t("paywall.restore-error") }
    }

    private func apply(_ t: StoreKit.Transaction) async {
        set(t.revocationDate == nil); failed = false
        await t.finish()
    }
    private func set(_ v: Bool) { purchased = v; UserDefaults.standard.set(v, forKey: "pro") }
}

struct PaywallView: View {
    @ObservedObject var purchases = Purchases.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accent) private var accent

    private let perks: [(String, String, String)] = [
        ("bubble.left.fill", "paywall.perk.words", "paywall.perk.words.free"),
        ("star.fill", "paywall.perk.oshi", "paywall.perk.oshi.free"),
        ("book.closed.fill", "paywall.perk.journals", "paywall.perk.journals.sub"),
        ("paintpalette.fill", "paywall.perk.themes", "paywall.perk.themes.sub"),
        ("doc.richtext.fill", "paywall.perk.pdf", "paywall.perk.pdf.sub"),
    ]

    var body: some View {
        ZStack {
            Color.cream.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 12) {
                    ScreenHeader(title: L.t("paywall.title")) { RoundIcon(system: "xmark", id: "paywall.close") { dismiss() } }
                    Image("oshi_a").resizable().scaledToFill().frame(width: 84, height: 84).clipShape(Circle())
                        .overlay(Circle().stroke(Color.butter, lineWidth: 3))
                    Text(L.t("paywall.headline")).font(.system(size: 22, weight: .heavy)).foregroundStyle(Color.ink)
                        .multilineTextAlignment(.center)
                    ForEach(perks, id: \.1) { p in
                        HStack(spacing: 12) {
                            Image(systemName: p.0).font(.system(size: 18)).foregroundStyle(accent).frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L.t(p.1)).font(.system(size: 15, weight: .bold)).foregroundStyle(Color.ink)
                                Text(L.t(p.2)).font(.system(size: 12)).foregroundStyle(Color.mute)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 8).rowStyle()
                    }
                    if purchases.hasPro {
                        Label(L.t("paywall.owned"), systemImage: "checkmark.seal.fill").font(.headline).foregroundStyle(accent)
                            .accessibilityIdentifier("paywall.owned")
                    } else {
                        BigButton(title: purchases.displayPrice.map { L.f("paywall.buy %@", $0) } ?? L.t("paywall.loading"), id: "paywall.buy") {
                            Task { await purchases.buy() }
                        }
                        .disabled(purchases.busy)
                    }
                    Text(L.t("paywall.footer")).font(.system(size: 13)).foregroundStyle(Color.mute).multilineTextAlignment(.center)
                    Button(L.t("paywall.restore")) { Task { await purchases.restore() } }
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mute).underline()
                        .accessibilityIdentifier("paywall.restore")
                    if let m = purchases.message { Text(m).font(.caption).foregroundStyle(Color.mute) }
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
            if purchases.failed { failedSheet }
        }
    }

    private var failedSheet: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { purchases.failed = false }
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark").font(.system(size: 24, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 52, height: 52).background(Color.heart, in: Circle())
                Text(L.t("paywall.failed")).font(.system(size: 20, weight: .heavy)).foregroundStyle(Color.ink)
                Text(L.t("paywall.failed.sub")).font(.system(size: 14)).foregroundStyle(Color.mute)
                BigButton(title: L.t("paywall.retry"), id: "paywall.retry") { purchases.failed = false; Task { await purchases.buy() } }
                BigButton(title: L.t("paywall.restore"), filled: false, id: "paywall.failed.restore") {
                    purchases.failed = false; Task { await purchases.restore() }
                }
            }
            .padding(22).frame(maxWidth: .infinity)
            .background(Color.cream, in: UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30))
            .accessibilityElement(children: .contain).accessibilityIdentifier("paywall.failedSheet")
        }
        .ignoresSafeArea(edges: .bottom)
    }
}
