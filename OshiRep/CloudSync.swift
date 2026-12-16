import CloudKit
import Foundation

@MainActor
final class CloudSync: ObservableObject {
    enum Status: Equatable { case off, syncing, ok(Date), failed }
    @Published var status: Status = .off

    private weak var store: DiaryStore?
    private var pending: Task<Void, Never>?
    private let recordID = CKRecord.ID(recordName: "archive")
    private lazy var db = CKContainer(identifier: "iCloud.com.hgsldswk.oshirepdiary").privateCloudDatabase

    init(store: DiaryStore) { self.store = store }

    func start() {
        guard let store, store.prefs.iCloudEnabled, !Launch.uiTesting else { status = .off; return }
        Task { await pullThenPush() }
    }

    func scheduleUpload() {
        guard let store, store.prefs.iCloudEnabled, !Launch.uiTesting else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            await self?.push()
        }
    }

    func pullThenPush() async {
        guard let store else { return }
        status = .syncing
        do {
            if store.notes.isEmpty, let rec = try? await db.record(for: recordID),
               let asset = rec["data"] as? CKAsset, let url = asset.fileURL {
                let a = try SnapshotStore.decode(Data(contentsOf: url))
                store.apply(a)
                store.persist()
            }
            await push()
        } catch { status = .failed }
    }

    func push() async {
        guard let store else { return }
        status = .syncing
        do {
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("archive-\(UUID().uuidString).json")
            try store.snapshots.encode(store.archive).write(to: tmp)
            defer { try? FileManager.default.removeItem(at: tmp) }
            let rec = (try? await db.record(for: recordID)) ?? CKRecord(recordType: "Archive", recordID: recordID)
            rec["data"] = CKAsset(fileURL: tmp)
            rec["modified"] = Date() as NSDate
            _ = try await db.modifyRecords(saving: [rec], deleting: [], savePolicy: .changedKeys)
            status = .ok(Date())
        } catch { status = .failed }
    }
}
