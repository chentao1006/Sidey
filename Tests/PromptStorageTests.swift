import Foundation

// Only unrelated application services are stubbed. Tests compile the production
// persistence, cloud transport, and observable store sources unchanged.
func L(_ key: String) -> String { key }
extension Bundle { static var sideyModule: Bundle { .main } }
final class HotKeyManager {
    static let shared = HotKeyManager()
    func registerHotkey() {}
}
final class DebugLogger {
    enum LogType { case error }
    static let shared = DebugLogger()
    func log(_ message: String, type: LogType) {}
}

@main
struct PromptStorageTests {
    static var passed = 0
    static let root = FileManager.default.temporaryDirectory.appendingPathComponent("sidey-storage-tests-\(UUID())")
    static let original = SyncData(prompts: [Prompt(id: "custom", name: "My assistant", system: "Keep my instructions", apps: ["*"])])
    static let examples = SyncData(prompts: [Prompt(id: "example", name: "Example", system: "Example", apps: ["*"])])

    static func check(_ condition: Bool, _ message: String) {
        guard condition else { fatalError(message) }
    }
    static func rejects(_ body: () throws -> Void) {
        do { try body(); fatalError("Expected failure") } catch {}
    }
    static func test(_ name: String, _ body: (URL) throws -> Void) throws {
        let directory = root.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try body(directory)
        passed += 1
        print("PASS \(name)")
    }
    static func write(_ document: SyncData, _ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(document).write(to: url, options: .atomic)
    }
    static func cloud(_ root: URL) -> PromptCloudStorage {
        PromptCloudStorage(container: { root }, archive: { try PromptPersistence(directory: root).archive($0) }, confirmMissing: { _ in false }, minimumRepairAge: 0)
    }
    static func defaults() -> UserDefaults {
        // Volatile settings only: no test changes to the actual Sidey preferences.
        let defaults = UserDefaults(suiteName: "sidey.storage.tests.\(UUID())")!
        defaults.setVolatileDomain(["isiCloudSyncEnabled": true], forName: UserDefaults.argumentDomain)
        return defaults
    }
    static func settle(_ store: PromptStore) {
        let deadline = Date().addingTimeInterval(5)
        while store.isSyncing && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        check(!store.isSyncing, "Sync did not finish")
    }
    static func main() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try test("legacy object and array decode; invalid/duplicate/empty payloads rejected") { _ in
            check(try SyncData.decode(JSONEncoder().encode(original)) == original, "object decode")
            check(try SyncData.decode(JSONEncoder().encode(original.prompts)) == original, "array decode")
            rejects { _ = try SyncData.decode(Data("{\"prompts\":[]}".utf8)) }
            rejects { _ = try SyncData.decode(Data("{\"prompts\":".utf8)) }
            rejects { _ = try SyncData.decode(JSONEncoder().encode(SyncData(prompts: original.prompts + original.prompts))) }
        }
        try test("local save is readable and private") { dir in
            let disk = PromptPersistence(directory: dir)
            let state = LocalPromptState(document: original)
            try disk.save(state)
            check(try disk.readState(at: disk.stateURL) == state, "saved state")
            let permissions = try FileManager.default.attributesOfItem(atPath: disk.stateURL.path)[.posixPermissions] as? Int
            check(permissions == 0o600, "private file")
        }
        try test("corrupt current file recovers previous copy and preserves damaged bytes") { dir in
            let disk = PromptPersistence(directory: dir)
            try disk.save(LocalPromptState(document: original))
            try disk.save(LocalPromptState(document: examples))
            let damaged = Data("partial write".utf8)
            try damaged.write(to: disk.stateURL)
            let loaded = disk.load()
            check(loaded.recovered && loaded.state?.document == original, "recover previous")
            try disk.save(loaded.state!)
            let archived = try FileManager.default.contentsOfDirectory(at: dir.appendingPathComponent("Assistant Recovery"), includingPropertiesForKeys: nil)
            check(try archived.count == 1 && Data(contentsOf: archived[0]) == damaged, "preserve damaged source")
        }
        try test("missing primary recovers backup instead of defaults") { dir in
            let disk = PromptPersistence(directory: dir)
            try disk.save(LocalPromptState(document: original))
            try disk.save(LocalPromptState(document: examples))
            try FileManager.default.removeItem(at: disk.stateURL)
            check(disk.load().state?.document == original, "backup recovery")
        }
        try test("intentional empty survives restart and preserves last nonempty backup") { dir in
            let disk = PromptPersistence(directory: dir)
            try disk.save(LocalPromptState(document: original))
            let empty = SyncData(prompts: [], allowsEmptyPrompts: true)
            try disk.save(LocalPromptState(document: empty))
            try disk.save(LocalPromptState(document: empty, pendingCloudUpload: true))
            check(disk.load().state?.document == empty, "intentional deletion persists")
            check(try disk.readState(at: disk.nonemptyBackupURL).document == original, "last nonempty retained")
        }
        try test("failed backup write leaves primary intact") { dir in
            let disk = PromptPersistence(directory: dir)
            try disk.save(LocalPromptState(document: original))
            try FileManager.default.createDirectory(at: disk.backupURL, withIntermediateDirectories: false)
            rejects { try disk.save(LocalPromptState(document: examples)) }
            check(try disk.readState(at: disk.stateURL).document == original, "primary preserved")
        }
        try test("legacy migration is non-destructive and handles corrupt newer file") { dir in
            let legacy = dir.appendingPathComponent("prompts.json")
            try JSONEncoder().encode(original.prompts).write(to: legacy)
            try Data("broken".utf8).write(to: dir.appendingPathComponent("settings.json"))
            let disk = PromptPersistence(directory: dir)
            let loaded = disk.load()
            check(loaded.state?.document == original, "legacy recovered")
            try disk.save(loaded.state!)
            check(FileManager.default.fileExists(atPath: legacy.path), "legacy kept")
        }
        try test("pending edits and baseline survive restart") { dir in
            let disk = PromptPersistence(directory: dir)
            let pending = LocalPromptState(document: examples, pendingCloudUpload: true, cloudBaseline: original)
            try disk.save(pending)
            check(disk.load().state == pending, "pending metadata persisted")
            check(PromptReconciler.merge(local: pending, remote: original) == examples, "unchanged cloud accepts offline edits")
            check(PromptReconciler.merge(local: pending, remote: SyncData(prompts: original.prompts, settings: ["appLanguage": "en"])).settings?["appLanguage"] == "en", "independent remote settings preserved")
        }
        try test("missing cloud file is never seeded automatically") { dir in
            let pending = LocalPromptState(document: original, pendingCloudUpload: true)
            rejects { _ = try cloud(dir).synchronize(pending, cancellation: PromptSyncCancellation()) }
            check(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("Documents/settings.json").path), "no automatic seed")
        }
        try test("corrupt and unexpected empty cloud files automatically recover from verified local data") { dir in
            let url = dir.appendingPathComponent("Documents/settings.json")
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            for bytes in [Data("broken".utf8), Data("{\"prompts\":[]}".utf8)] {
                try bytes.write(to: url)
                _ = try cloud(dir).synchronize(LocalPromptState(document: original), cancellation: PromptSyncCancellation())
                check(try SyncData.decode(Data(contentsOf: url)) == original, "remote automatically repaired")
                let archives = try FileManager.default.contentsOfDirectory(at: dir.appendingPathComponent("Assistant Recovery"), includingPropertiesForKeys: nil)
                check(try archives.contains { try Data(contentsOf: $0) == bytes }, "original bytes preserved")
            }
        }
        try test("cloud conflicts automatically merge both versions") { dir in
            let url = dir.appendingPathComponent("Documents/settings.json")
            try write(original, url)
            let pending = LocalPromptState(document: examples, pendingCloudUpload: true)
            let received = try cloud(dir).synchronize(pending, cancellation: PromptSyncCancellation())
            check(Set(received.document.prompts.map(\.id)) == Set(["custom", "example"]), "both assistants merged")
            check(try SyncData.decode(Data(contentsOf: url)) == received.document, "merged cloud saved")
        }
        try test("automatic cloud repair archives even invalid original bytes") { dir in
            let url = dir.appendingPathComponent("Documents/settings.json")
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let broken = Data("damaged original".utf8)
            try broken.write(to: url)
            _ = try cloud(dir).synchronize(LocalPromptState(document: original), cancellation: PromptSyncCancellation())
            check(try SyncData.decode(Data(contentsOf: url)) == original, "automatic recovery")
            let archives = try FileManager.default.contentsOfDirectory(at: dir.appendingPathComponent("Assistant Recovery"), includingPropertiesForKeys: nil)
            check(try Data(contentsOf: archives[0]) == broken, "invalid original archived")
        }
        try test("offline startup immediately displays saved assistants") { dir in
            try PromptPersistence(directory: dir).save(LocalPromptState(document: original))
            let store = PromptStore(directory: dir, defaults: defaults(), bundledDocument: examples,
                                    cloudStorage: PromptCloudStorage(container: { nil }, archive: { _ in }), monitorsChanges: false)
            check(store.allPrompts == original.prompts, "synchronous local startup")
            store.loadPrompts(); settle(store)
            check(store.allPrompts == original.prompts && store.cloudRetryPending, "offline preservation and warning")
        }
        try test("late cloud download replaces provisional examples on retry") { dir in
            let remoteRoot = dir.appendingPathComponent("cloud")
            let store = PromptStore(directory: dir, defaults: defaults(), bundledDocument: examples, cloudStorage: cloud(remoteRoot), monitorsChanges: false)
            store.loadPrompts(); settle(store)
            check(store.allPrompts == examples.prompts, "fallback available")
            try write(original, remoteRoot.appendingPathComponent("Documents/settings.json"))
            store.loadPrompts(); settle(store)
            check(store.allPrompts == original.prompts && !store.cloudRetryPending, "late download loaded")
            check(PromptPersistence(directory: dir).load().state?.document == original, "cloud cached locally")
        }
        try test("empty save and legacy KVS cannot clear a loaded collection") { dir in
            try PromptPersistence(directory: dir).save(LocalPromptState(document: original))
            let store = PromptStore(directory: dir, defaults: defaults(), bundledDocument: examples, cloudStorage: cloud(dir.appendingPathComponent("cloud")), monitorsChanges: false)
            store.allPrompts = []
            check(!store.savePrompts(), "reject accidental empty save")
            store.recoverLegacyCloudCopy(try JSONEncoder().encode([Prompt]()))
            store.recoverLegacyCloudCopy(try JSONEncoder().encode(examples.prompts))
            check(store.allPrompts == original.prompts, "loaded collection protected from KVS")
        }
        try test("explicit last deletion is durable") { dir in
            try PromptPersistence(directory: dir).save(LocalPromptState(document: original))
            let store = PromptStore(directory: dir, defaults: defaults(), bundledDocument: examples, cloudStorage: PromptCloudStorage(container: { nil }, archive: { _ in }), monitorsChanges: false)
            store.allPrompts = []
            check(store.savePrompts(allowEmpty: true), "explicit deletion accepted")
            settle(store)
            check(PromptPersistence(directory: dir).load().state?.document.allowsEmptyPrompts == true, "empty marker durable")
        }
        try test("edit during cloud read is never replaced by the old completion") { dir in
            let remoteRoot = dir.appendingPathComponent("cloud")
            try write(original, remoteRoot.appendingPathComponent("Documents/settings.json"))
            try PromptPersistence(directory: dir).save(LocalPromptState(document: original, cloudBaseline: original))
            let entered = DispatchSemaphore(value: 0)
            let resume = DispatchSemaphore(value: 0)
            var first = true
            let transport = PromptCloudStorage(container: {
                if first { first = false; entered.signal(); resume.wait() }
                return remoteRoot
            }, archive: { _ in })
            let store = PromptStore(directory: dir, defaults: defaults(), bundledDocument: examples, cloudStorage: transport, monitorsChanges: false)
            store.loadPrompts()
            check(entered.wait(timeout: .now() + 3) == .success, "entered background I/O")
            store.allPrompts[0].name = "Edited while syncing"
            check(store.savePrompts(), "local edit saved")
            resume.signal()
            settle(store)
            check(store.allPrompts[0].name == "Edited while syncing", "late completion did not erase edit")
            let remote = try SyncData.decode(Data(contentsOf: remoteRoot.appendingPathComponent("Documents/settings.json")))
            check(remote.prompts[0].name == "Edited while syncing", "pending edit subsequently uploaded")
        }
        try test("cancellation blocks writes") { dir in
            let token = PromptSyncCancellation(); token.cancel()
            rejects { _ = try cloud(dir).synchronize(LocalPromptState(document: original), cancellation: token) }
            check(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("Documents/settings.json").path), "cancelled upload blocked")
        }
        try test("confirmed empty cloud initializes automatically, provisional defaults never upload") { dir in
            let transport = PromptCloudStorage(container: { dir }, archive: { _ in }, confirmMissing: { _ in true })
            rejects { _ = try transport.synchronize(LocalPromptState(document: examples, isProvisional: true), cancellation: PromptSyncCancellation()) }
            let received = try transport.synchronize(LocalPromptState(document: original), cancellation: PromptSyncCancellation())
            check(received.uploaded && received.document == original, "verified local data initializes cloud")
        }
        try test("divergent same-field edits retain both versions without repeated duplicates") { _ in
            var left = original, right = original
            left.prompts[0].system = "Left instructions"
            right.prompts[0].system = "Right instructions"
            let merged = PromptReconciler.merge(local: LocalPromptState(document: left, pendingCloudUpload: true, cloudBaseline: original), remote: right)
            check(merged.prompts.count == 2, "both variants kept")
            check(Set(merged.prompts.map(\.system)) == Set(["Left instructions", "Right instructions"]), "no content lost")
            let reversed = PromptReconciler.merge(local: LocalPromptState(document: right, pendingCloudUpload: true, cloudBaseline: original), remote: left)
            check(reversed == merged, "device-independent result")
            let repeated = PromptReconciler.merge(local: LocalPromptState(document: merged, pendingCloudUpload: true), remote: right)
            check(repeated == merged, "retry idempotence")
        }
        try test("independent field edits combine into one assistant") { _ in
            var local = original, remote = original
            local.prompts[0].name = "Renamed"
            remote.prompts[0].system = "Updated instructions"
            let merged = PromptReconciler.merge(local: LocalPromptState(document: local, pendingCloudUpload: true, cloudBaseline: original), remote: remote)
            check(merged.prompts.count == 1 && merged.prompts[0].name == "Renamed" && merged.prompts[0].system == "Updated instructions", "field merge")
        }
        try test("edit/delete conflict preserves edited content; unchanged deletions propagate") { _ in
            let deleted = SyncData(prompts: [], allowsEmptyPrompts: true)
            var edited = original; edited.prompts[0].system = "New content"
            let keepEdit = PromptReconciler.merge(local: LocalPromptState(document: deleted, pendingCloudUpload: true, cloudBaseline: original), remote: edited)
            check(keepEdit.prompts == edited.prompts, "keep remote edit")
            let keepLocal = PromptReconciler.merge(local: LocalPromptState(document: edited, pendingCloudUpload: true, cloudBaseline: original), remote: deleted)
            check(keepLocal.prompts == edited.prompts, "keep local edit")
            let remove = PromptReconciler.merge(local: LocalPromptState(document: deleted, pendingCloudUpload: true, cloudBaseline: original), remote: original)
            check(remove.prompts.isEmpty && remove.allowsEmptyPrompts == true, "intentional deletion propagates")
        }
        try test("failed recovery archive blocks cloud repair") { dir in
            let url = dir.appendingPathComponent("Documents/settings.json")
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let damaged = Data("do not destroy me".utf8)
            try damaged.write(to: url)
            let transport = PromptCloudStorage(container: { dir }, archive: { _ in throw PromptStorageError.unavailable }, minimumRepairAge: 0)
            rejects { _ = try transport.synchronize(LocalPromptState(document: original), cancellation: PromptSyncCancellation()) }
            check(try Data(contentsOf: url) == damaged, "failed backup never destroys original")
        }
        try test("first save already has a recoverable copy") { dir in
            let disk = PromptPersistence(directory: dir)
            try disk.save(LocalPromptState(document: original))
            try Data("bad".utf8).write(to: disk.stateURL)
            check(disk.load().state?.document == original, "initial backup recovers")
        }
        try test("sync acknowledgements do not rotate away content history") { dir in
            let disk = PromptPersistence(directory: dir)
            try disk.save(LocalPromptState(document: original))
            try disk.save(LocalPromptState(document: examples, pendingCloudUpload: true))
            try disk.save(LocalPromptState(document: examples, cloudBaseline: examples))
            check(try disk.readState(at: disk.backupURL).document == original, "pre-edit backup retained")
        }
        try test("cloud legacy filename loads without destructive migration") { dir in
            let legacy = dir.appendingPathComponent("Documents/prompts.json")
            try FileManager.default.createDirectory(at: legacy.deletingLastPathComponent(), withIntermediateDirectories: true)
            let bytes = try JSONEncoder().encode(original.prompts)
            try bytes.write(to: legacy)
            let received = try cloud(dir).synchronize(LocalPromptState(document: examples, isProvisional: true), cancellation: PromptSyncCancellation())
            check(received.document == original, "legacy cloud read")
            check(try Data(contentsOf: legacy) == bytes, "legacy source kept")
        }
        try test("late completion preserves remote additions and unsaved UI binding edits") { dir in
            let remoteRoot = dir.appendingPathComponent("cloud")
            let remote = SyncData(prompts: original.prompts + examples.prompts)
            try write(remote, remoteRoot.appendingPathComponent("Documents/settings.json"))
            try PromptPersistence(directory: dir).save(LocalPromptState(document: original, cloudBaseline: original))
            let entered = DispatchSemaphore(value: 0), resume = DispatchSemaphore(value: 0)
            var first = true
            let transport = PromptCloudStorage(container: {
                if first { first = false; entered.signal(); resume.wait() }
                return remoteRoot
            }, archive: { _ in })
            let store = PromptStore(directory: dir, defaults: defaults(), bundledDocument: examples, cloudStorage: transport, monitorsChanges: false)
            store.loadPrompts()
            check(entered.wait(timeout: .now() + 3) == .success, "entered I/O")
            store.allPrompts[0].name = "Binding edit before onChange"
            resume.signal(); settle(store)
            check(store.allPrompts.count == 2, "remote addition retained")
            check(store.allPrompts.first { $0.id == "custom" }?.name == "Binding edit before onChange", "binding edit retained")
            check(try SyncData.decode(Data(contentsOf: remoteRoot.appendingPathComponent("Documents/settings.json"))).prompts == store.allPrompts, "both changes persisted remotely")
        }
        try test("local write failures retry automatically without overwriting cloud") { dir in
            let disk = PromptPersistence(directory: dir)
            try disk.save(LocalPromptState(document: original, cloudBaseline: original))
            let remoteRoot = dir.appendingPathComponent("cloud")
            let remoteURL = remoteRoot.appendingPathComponent("Documents/settings.json")
            try write(original, remoteURL)
            let store = PromptStore(directory: dir, defaults: defaults(), bundledDocument: examples, cloudStorage: cloud(remoteRoot), monitorsChanges: false)
            try FileManager.default.createDirectory(at: disk.backupURL, withIntermediateDirectories: false)
            store.allPrompts[0].name = "Offline edit"
            check(!store.savePrompts() && store.needsLocalRetry, "failed local write queued")
            check(try SyncData.decode(Data(contentsOf: remoteURL)) == original, "no unsafe cloud write")
            try FileManager.default.removeItem(at: disk.backupURL)
            store.loadPrompts(); settle(store)
            check(!store.needsLocalRetry, "local save retried")
            check(try disk.readState(at: disk.stateURL).document.prompts[0].name == "Offline edit", "local edit recovered")
            check(try SyncData.decode(Data(contentsOf: remoteURL)).prompts[0].name == "Offline edit", "sync resumed")
        }
        try test("partial writes are retried before automatic repair") { dir in
            let url = dir.appendingPathComponent("Documents/settings.json")
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let partial = Data("{\"prompts\":".utf8)
            try partial.write(to: url)
            let transport = PromptCloudStorage(container: { dir }, archive: { _ in })
            rejects { _ = try transport.synchronize(LocalPromptState(document: original), cancellation: PromptSyncCancellation()) }
            check(try Data(contentsOf: url) == partial, "active writer untouched")
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-10)], ofItemAtPath: url.path)
            let received = try transport.synchronize(LocalPromptState(document: original), cancellation: PromptSyncCancellation())
            check(received.document == original, "stale corruption repaired")
        }
        try test("corrupted baseline and invalid in-memory edits cannot crash reconciliation") { dir in
            let disk = PromptPersistence(directory: dir)
            try disk.save(LocalPromptState(document: original))
            let bad = LocalPromptState(document: original, cloudBaseline: SyncData(prompts: original.prompts + original.prompts))
            try JSONEncoder().encode(bad).write(to: disk.stateURL)
            check(disk.load().recovered, "invalid baseline recovers backup")
            let store = PromptStore(directory: dir, defaults: defaults(), bundledDocument: examples, cloudStorage: cloud(dir.appendingPathComponent("cloud")), monitorsChanges: false)
            store.allPrompts += original.prompts
            check(!store.savePrompts() && store.allPrompts == original.prompts, "invalid duplicate edit rejected")
        }
        print("\(passed) storage regression tests passed")
    }
}
