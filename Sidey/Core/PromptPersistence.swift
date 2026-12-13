import Foundation
import CryptoKit

struct Prompt: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var system: String
    var apps: [String]
    var contextMessageCount: Int? = nil
}

struct SyncData: Codable, Equatable {
    var prompts: [Prompt]
    var settings: [String: String]?
    // Only an explicit user deletion/import may publish an empty collection.
    var allowsEmptyPrompts: Bool? = nil

    static func decode(_ data: Data) throws -> SyncData {
        let decoder = JSONDecoder()
        let document: SyncData
        if let legacy = try? decoder.decode([Prompt].self, from: data) {
            document = SyncData(prompts: legacy)
        } else {
            document = try decoder.decode(SyncData.self, from: data)
        }
        try document.validate()
        return document
    }

    func validate() throws {
        guard !prompts.isEmpty || allowsEmptyPrompts == true else {
            throw PromptStorageError.unconfirmedEmpty
        }
        guard Set(prompts.map(\.id)).count == prompts.count,
              prompts.allSatisfy({ !$0.id.isEmpty }) else {
            throw PromptStorageError.invalidIdentifiers
        }
    }
}

enum PromptStorageError: Error {
    case unconfirmedEmpty, invalidIdentifiers, unavailable, cancelled
}

struct LocalPromptState: Codable, Equatable {
    var document: SyncData
    var pendingCloudUpload = false
    var cloudBaseline: SyncData? = nil
    // Bundled examples must never become an automatic replacement for cloud data.
    var isProvisional = false
}

/// Local state and its sync baseline commit together. All files are private and atomic.
/// This type is used on the main thread; cloud I/O never writes the local state file.
struct PromptPersistence {
    let directory: URL
    var stateURL: URL { directory.appendingPathComponent("assistant-state.json") }
    var backupURL: URL { directory.appendingPathComponent("assistant-state.previous.json") }
    var nonemptyBackupURL: URL { directory.appendingPathComponent("assistant-state.nonempty.json") }

    func readState(at url: URL) throws -> LocalPromptState {
        let state = try JSONDecoder().decode(LocalPromptState.self, from: Data(contentsOf: url))
        try state.document.validate()
        try state.cloudBaseline?.validate()
        return state
    }

    func load() -> (state: LocalPromptState?, recovered: Bool, hadFiles: Bool) {
        let manager = FileManager.default
        let candidates = [stateURL, backupURL, nonemptyBackupURL]
        var hadFiles = false
        for (index, url) in candidates.enumerated() {
            guard manager.fileExists(atPath: url.path) else { continue }
            hadFiles = true
            if var state = try? readState(at: url) {
                if index > 0 { state.pendingCloudUpload = true }
                return (state, index > 0, true)
            }
        }
        // Decode old formats before copying. Never move/rename an unreadable source,
        // and never recurse on a migration that failed.
        for name in ["settings.json", "sidey_sync.json", "prompts.json"] {
            let url = directory.appendingPathComponent(name)
            guard manager.fileExists(atPath: url.path) else { continue }
            hadFiles = true
            if let data = try? Data(contentsOf: url), let document = try? SyncData.decode(data) {
                return (LocalPromptState(document: document), true, true)
            }
        }
        return (nil, false, hadFiles)
    }

    func save(_ state: LocalPromptState) throws {
        try state.document.validate()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let previous = try? readState(at: stateURL) {
            if previous == state { return }
            // A sync acknowledgement only changes metadata. It must not rotate
            // away the actual pre-edit/pre-deletion recovery copy.
            if previous.document != state.document {
                try write(JSONEncoder().encode(previous), to: backupURL)
                if !previous.document.prompts.isEmpty {
                    try write(JSONEncoder().encode(previous), to: nonemptyBackupURL)
                }
            }
        } else if FileManager.default.fileExists(atPath: stateURL.path) {
            // Preserve the damaged bytes for recovery/diagnosis before replacing them.
            let damaged = try Data(contentsOf: stateURL)
            try archive(damaged)
        }
        if !state.document.prompts.isEmpty && !FileManager.default.fileExists(atPath: nonemptyBackupURL.path) {
            try write(JSONEncoder().encode(state), to: nonemptyBackupURL)
        }
        try write(JSONEncoder().encode(state), to: stateURL)
    }

    func archive(_ data: Data) throws {
        let folder = directory.appendingPathComponent("Assistant Recovery", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        try write(data, to: folder.appendingPathComponent("\(UUID().uuidString).json"))
    }

    private func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

/// Three-way merge: independent edits combine, unchanged sides follow changes,
/// and edit/delete conflicts keep the edited content. Divergent edits to the same
/// field retain both assistants with stable IDs, so retries do not add duplicates.
struct PromptReconciler {
    static func merge(local: LocalPromptState, remote: SyncData) -> SyncData {
        guard local.pendingCloudUpload else { return remote }
        if local.document == remote { return remote }
        if local.cloudBaseline == remote { return local.document }
        let localPrompts = Dictionary(uniqueKeysWithValues: local.document.prompts.map { ($0.id, $0) })
        let remotePrompts = Dictionary(uniqueKeysWithValues: remote.prompts.map { ($0.id, $0) })
        let basePrompts = Dictionary(uniqueKeysWithValues: (local.cloudBaseline?.prompts ?? []).map { ($0.id, $0) })
        var merged: [Prompt] = []
        var visited: Set<String> = []
        for id in (local.document.prompts + remote.prompts).map(\.id) where visited.insert(id).inserted {
            let lhs = localPrompts[id], rhs = remotePrompts[id], base = basePrompts[id]
            if lhs == rhs { if let lhs = lhs { merged.append(lhs) }; continue }
            if lhs == base { if let rhs = rhs { merged.append(rhs) }; continue }
            if rhs == base { if let lhs = lhs { merged.append(lhs) }; continue }
            guard let left = lhs, let right = rhs else {
                if let edited = lhs ?? rhs { merged.append(edited) }
                continue
            }
            if let base = base, let combined = combine(left, right, base: base) {
                merged.append(combined)
            } else {
                // Stable ordering and suffix independent of which device merges first.
                let ordered = [left, right].sorted { fingerprint($0) < fingerprint($1) }
                merged.append(ordered[0])
                var alternate = ordered[1]
                alternate.id = id + "-" + fingerprint(alternate).prefix(16)
                alternate.name += " (2)"
                if localPrompts[alternate.id] == nil && remotePrompts[alternate.id] == nil {
                    merged.append(alternate)
                }
            }
        }
        let localSettings = local.document.settings ?? [:]
        let remoteSettings = remote.settings ?? [:]
        let baseSettings = local.cloudBaseline?.settings ?? [:]
        var settings = remoteSettings
        for key in Set(localSettings.keys).union(baseSettings.keys) {
            if localSettings[key] != baseSettings[key] { settings[key] = localSettings[key] }
        }
        return SyncData(prompts: merged, settings: settings.isEmpty ? nil : settings,
                        allowsEmptyPrompts: merged.isEmpty ? true : nil)
    }

    private static func combine(_ local: Prompt, _ remote: Prompt, base: Prompt) -> Prompt? {
        var conflict = false
        func value<T: Equatable>(_ lhs: T, _ rhs: T, _ original: T) -> T {
            if lhs == rhs || rhs == original { return lhs }
            if lhs == original { return rhs }
            conflict = true
            return lhs
        }
        var result = local
        result.name = value(local.name, remote.name, base.name)
        result.system = value(local.system, remote.system, base.system)
        result.contextMessageCount = value(local.contextMessageCount, remote.contextMessageCount, base.contextMessageCount)
        let allApps = local.apps + remote.apps
        var visited: Set<String> = []
        result.apps = allApps.filter { app in
            guard visited.insert(app).inserted else { return false }
            return value(local.apps.contains(app), remote.apps.contains(app), base.apps.contains(app))
        }
        return conflict ? nil : result
    }

    private static func fingerprint(_ prompt: Prompt) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        // Prompt contains only JSON-encodable primitive values.
        let data = (try? encoder.encode(prompt)) ?? Data(prompt.id.utf8)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// Cancels an in-flight sync when the account or sync preference changes.
final class PromptSyncCancellation {
    private let lock = NSLock()
    private var cancelled = false
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
    func check() throws {
        lock.lock()
        defer { lock.unlock() }
        if cancelled { throw PromptStorageError.cancelled }
    }
}

struct PromptCloudResult {
    let document: SyncData
    let uploaded: Bool
    let directory: URL
}

/// Runs off the main thread. Coordinate the read/compare/write as one operation
/// so another process cannot change the file between comparison and replacement.
struct PromptCloudStorage {
    let container: () -> URL?
    let archive: (Data) throws -> Void
    // Query completion, rather than fileExists alone, distinguishes an empty
    // cloud container from metadata that has not arrived yet. Injectable in tests.
    var confirmMissing: (URL) -> Bool = PromptCloudStorage.confirmMissingFile
    var minimumRepairAge: TimeInterval = 2

    func synchronize(_ local: LocalPromptState,
                     cancellation: PromptSyncCancellation) throws -> PromptCloudResult {
        try cancellation.check()
        guard let root = container() else { throw PromptStorageError.unavailable }
        let directory = root.appendingPathComponent("Documents", isDirectory: true)
        let manager = FileManager.default
        let candidates = ["settings.json", "sidey_sync.json", "prompts.json"].map { directory.appendingPathComponent($0) }
        let url = candidates.first { candidate in
            manager.fileExists(atPath: candidate.path) ||
            manager.fileExists(atPath: directory.appendingPathComponent("." + candidate.lastPathComponent + ".icloud").path)
        } ?? candidates[0]
        if let values = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
           values.isUbiquitousItem == true,
           values.ubiquitousItemDownloadingStatus != .current {
            try manager.startDownloadingUbiquitousItem(at: url)
            throw PromptStorageError.unavailable
        }
        var confirmedMissing = false
        if !manager.fileExists(atPath: url.path) {
            // Never upload bundled fallback examples over an unavailable cloud file.
            guard !local.isProvisional, confirmMissing(directory) else {
                try? manager.startDownloadingUbiquitousItem(at: url)
                throw PromptStorageError.unavailable
            }
            confirmedMissing = true
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinationError: NSError?
        var result: Result<PromptCloudResult, Error>?
        coordinator.coordinate(writingItemAt: url, options: .forMerging, error: &coordinationError) { coordinatedURL in
            result = Result {
                try cancellation.check()
                let remoteBytes: Data
                do {
                    remoteBytes = try Data(contentsOf: coordinatedURL)
                } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
                    guard !local.isProvisional, confirmedMissing else { throw PromptStorageError.unavailable }
                    try local.document.validate()
                    try cancellation.check()
                    try JSONEncoder().encode(local.document).write(to: coordinatedURL, options: .atomic)
                    return PromptCloudResult(document: local.document, uploaded: true, directory: directory)
                }
                let remote: SyncData
                do { remote = try SyncData.decode(remoteBytes) }
                catch {
                    // Automatically repair from verified local data, but preserve
                    // every original byte first. Failure to back up blocks repair.
                    guard !local.isProvisional else { throw error }
                    // Older app versions did not write atomically. Give an active
                    // writer time to finish instead of repairing a partial read.
                    let attributes = try manager.attributesOfItem(atPath: coordinatedURL.path)
                    guard let modified = attributes[.modificationDate] as? Date,
                          Date().timeIntervalSince(modified) >= minimumRepairAge else {
                        throw PromptStorageError.unavailable
                    }
                    try archive(remoteBytes)
                    try local.document.validate()
                    try cancellation.check()
                    try JSONEncoder().encode(local.document).write(to: coordinatedURL, options: .atomic)
                    return PromptCloudResult(document: local.document, uploaded: true, directory: directory)
                }
                let merged = PromptReconciler.merge(local: local, remote: remote)
                try merged.validate()
                if merged != remote {
                    // Preserve the remote pre-merge copy as well as local snapshots.
                    try archive(remoteBytes)
                    try cancellation.check()
                    try JSONEncoder().encode(merged).write(to: coordinatedURL, options: .atomic)
                }
                return PromptCloudResult(document: merged, uploaded: merged != remote, directory: directory)
            }
        }
        if let error = coordinationError { throw error }
        guard let result = result else { throw PromptStorageError.unavailable }
        return try result.get()
    }

    private static func confirmMissingFile(in directory: URL) -> Bool {
        guard FileManager.default.ubiquityIdentityToken != nil else { return false }
        // NSMetadataQuery lives on the main run loop. Only this background I/O
        // queue waits; never block the UI waiting for cloud metadata.
        let probe = PromptCloudInventory(directory: directory)
        DispatchQueue.main.async { probe.start() }
        let completed = probe.finished.wait(timeout: .now() + 5) == .success
        DispatchQueue.main.async { probe.stop() }
        return completed && probe.isMissing
    }
}

private final class PromptCloudInventory {
    let finished = DispatchSemaphore(value: 0)
    private(set) var isMissing = false
    private let directory: URL
    private let query = NSMetadataQuery()
    private var observer: NSObjectProtocol?

    init(directory: URL) { self.directory = directory }

    func start() {
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K IN %@", NSMetadataItemFSNameKey,
                                      ["settings.json", "sidey_sync.json", "prompts.json"])
        observer = NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidFinishGathering,
                                                          object: query, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            self.query.disableUpdates()
            let files = self.query.results.compactMap { ($0 as? NSMetadataItem)?.value(forAttribute: NSMetadataItemURLKey) as? URL }
                .filter { $0.deletingLastPathComponent().standardizedFileURL == self.directory.standardizedFileURL }
            self.isMissing = files.isEmpty
            for url in files { try? FileManager.default.startDownloadingUbiquitousItem(at: url) }
            self.stop()
            self.finished.signal()
        }
        if !query.start() { stop(); finished.signal() }
    }

    func stop() {
        query.stop()
        if let observer = observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }
}
