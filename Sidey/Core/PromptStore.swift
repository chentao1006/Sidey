import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum ResponseStyle: String, CaseIterable, Identifiable {
    case serious, lively
    var id: String { self.rawValue }
    
    var localizedName: String {
        switch self {
        case .serious: return L("Serious")
        case .lively: return L("Lively")
        }
    }
    
    var instruction: String {
        switch self {
        case .serious: return "\n\nStyle Instruction: [CRITICAL: USE SERIOUS STYLE] Be strictly formal, academic, and professional. Use cold, efficient language. No exclamation marks. Focus purely on technical/practical facts."
        case .lively: return "\n\nStyle Instruction: [STYLE: LIVELY] Be enthusiastic, friendly, and energetic. Use active verbs and a helpful, warm persona. You can be more expressive while still being concise and practical."
        }
    }
    
    var generationHint: String {
        switch self {
        case .serious: return "Persona: Cold, efficient, and professional. Naming: Use rigid, academic terms (e.g., '逻辑审计', '语法检查', '数据核验'). Tone: Zero emotion, factual output only."
        case .lively: return "Persona: Energetic, creative, and proactive. Naming: Use inspiring or active terms (e.g., '灵感推手', '效率飞升', '文笔大咖'). Tone: Enthusiastic and warm but still practical."
        }
    }
}

class PromptStore: ObservableObject {
    static let shared = PromptStore()

    @Published var allPrompts: [Prompt] = [] {
        didSet { if !applyingDocument && oldValue != allPrompts { generation += 1 } }
    }
    @Published var editingPromptID: String?
    private(set) var needsLocalRetry = false
    private(set) var cloudRetryPending = false
    @Published private(set) var isSyncing = false
    @Published private(set) var hasLoadedData = false
    @Published var isiCloudSyncEnabled: Bool {
        didSet {
            guard oldValue != isiCloudSyncEnabled else { return }
            defaults.set(isiCloudSyncEnabled, forKey: "isiCloudSyncEnabled")
            configureSync()
        }
    }
    @AppStorage("lastUsedResponseStyle") var lastUsedResponseStyle = ResponseStyle.serious.rawValue

    private let persistence: PromptPersistence
    private let defaults: UserDefaults
    private let cloudStorage: PromptCloudStorage
    private let cloudQueue = DispatchQueue(label: "com.sidey.prompt-sync", qos: .utility)
    private var state: LocalPromptState?
    private var generation = 0
    private var syncEpoch = 0
    private var cancellation = PromptSyncCancellation()
    private var retryTimer: Timer?
    private var fileWatcher: DispatchSourceFileSystemObject?
    private var observedDirectory: URL?
    private var observers: [NSObjectProtocol] = []
    private var syncAgain = false
    private var applyingDocument = false
    private let monitorsChanges: Bool

    static var localDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sidey", isDirectory: true)
    }

    init(directory: URL = PromptStore.localDirectory,
         defaults: UserDefaults = .standard,
         bundledDocument: SyncData? = nil,
         cloudStorage: PromptCloudStorage? = nil,
         monitorsChanges: Bool = true) {
        self.persistence = PromptPersistence(directory: directory)
        self.defaults = defaults
        self.monitorsChanges = monitorsChanges
        self.isiCloudSyncEnabled = defaults.bool(forKey: "isiCloudSyncEnabled")
        self.cloudStorage = cloudStorage ?? PromptCloudStorage(
            container: { FileManager.default.url(forUbiquityContainerIdentifier: nil) },
            archive: { try PromptPersistence(directory: directory).archive($0) }
        )
        let loaded = persistence.load()
        if let saved = loaded.state {
            state = saved
            display(saved.document)
            if loaded.recovered {
                needsLocalRetry = false
                persistState()
            }
        } else {
            let bundled = bundledDocument ?? Bundle.sideyModule.url(forResource: "prompts", withExtension: "json")
                .flatMap { try? Data(contentsOf: $0) }.flatMap { try? SyncData.decode($0) }
                ?? SyncData(prompts: [Prompt(id: "general", name: L("General"), system: "You are a helpful assistant.", apps: ["*"])])
            if (try? bundled.validate()) != nil {
                let provisional = loaded.hadFiles || isiCloudSyncEnabled
                state = LocalPromptState(document: bundled, isProvisional: provisional)
                display(bundled)
                if !provisional { persistState() }
            }
            if loaded.hadFiles {
                DebugLogger.shared.log("Assistant storage: retaining originals while automatic recovery continues.", type: .error)
            }
        }
        if monitorsChanges {
            let center = NotificationCenter.default
            observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.loadPrompts()
            })
            observers.append(center.addObserver(forName: .NSUbiquityIdentityDidChange, object: nil, queue: .main) { [weak self] _ in
                // Never reuse an upload baseline across iCloud accounts.
                self?.state?.cloudBaseline = nil
                self?.persistState()
                self?.configureSync()
            })
            configureSync()
        }
    }

    deinit {
        cancellation.cancel()
        retryTimer?.invalidate()
        fileWatcher?.cancel()
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    private let settingsKeys = ["usePublicService", "openAI_Provider", "openAI_APIFormat", "openAI_APIKey", "openAI_BaseURL", "openAI_Model", "alwaysOnTop", "showDockIcon", "windowOpacity", "sendBehavior", "appLanguage", "hotKeyKeyCode", "hotKeyModifiers", "menuBarIcon", "assistantWindowType"]

    private func currentSettings() -> [String: String] {
        var settings: [String: String] = [:]
        for key in settingsKeys {
            if let value = defaults.object(forKey: key) { settings[key] = "\(value)" }
        }
        return settings
    }

    private func display(_ document: SyncData) {
        applyingDocument = true
        defer { applyingDocument = false }
        if let settings = document.settings { applySettings(settings) }
        if allPrompts != document.prompts { allPrompts = document.prompts }
        hasLoadedData = true
    }

    private func applySettings(_ settings: [String: String]) {
        var hotKeyChanged = false
        // Backups/sync files are data, not arbitrary UserDefaults instructions.
        for key in settingsKeys {
            guard let value = settings[key], "\(defaults.object(forKey: key) ?? "")" != value else { continue }
            switch key {
            case "alwaysOnTop", "showDockIcon", "usePublicService":
                defaults.set(value == "1" || value.lowercased() == "true", forKey: key)
            case "windowOpacity": defaults.set(Double(value) ?? 1, forKey: key)
            case "hotKeyKeyCode", "hotKeyModifiers":
                defaults.set(Int(value) ?? 0, forKey: key)
                hotKeyChanged = true
            default: defaults.set(value, forKey: key)
            }
        }
        if hotKeyChanged && monitorsChanges { HotKeyManager.shared.registerHotkey() }
    }

    @discardableResult
    private func persistState() -> Bool {
        guard let state = state else { return false }
        do {
            try persistence.save(state)
            needsLocalRetry = false
            return true
        } catch {
            needsLocalRetry = true
            logFailure("local save", error)
            return false
        }
    }

    /// Runs on the main thread. Local data is ready before any cloud work begins.
    func loadPrompts() {
        if (!hasLoadedData || state?.isProvisional == true), let loaded = persistence.load().state {
            state = loaded
            display(loaded.document)
            needsLocalRetry = false
        }
        if needsLocalRetry {
            guard persistState() else { return }
        }
        requestCloudSync()
    }

    func recoverLegacyCloudCopy(_ data: Data?) {
        guard isiCloudSyncEnabled, state == nil || state?.isProvisional == true,
              let data = data, let document = try? SyncData.decode(data), !document.prompts.isEmpty else { return }
        let recovered = LocalPromptState(document: document)
        do {
            try persistence.save(recovered)
            state = recovered
            generation += 1
            display(document)
            needsLocalRetry = false
        } catch { logFailure("legacy recovery", error) }
    }

    /// Only explicit deletion/import may turn a known collection into an empty one.
    @discardableResult
    func savePrompts(allowEmpty: Bool = false) -> Bool {
        guard !applyingDocument, hasLoadedData, var next = state else { return false }
        if allPrompts.isEmpty && !allowEmpty && next.document.allowsEmptyPrompts != true {
            allPrompts = next.document.prompts
            DebugLogger.shared.log("Assistant storage: blocked unexpected empty save.", type: .error)
            return false
        }
        next.document = SyncData(prompts: allPrompts, settings: currentSettings(),
                                 allowsEmptyPrompts: allPrompts.isEmpty ? true : nil)
        do { try next.document.validate() }
        catch {
            allPrompts = state?.document.prompts ?? []
            logFailure("invalid edit", error)
            return false
        }
        if next.document == state?.document && !next.isProvisional { return persistState() }
        next.pendingCloudUpload = true
        next.isProvisional = false
        state = next
        generation += 1
        guard persistState() else { return false }
        requestCloudSync()
        return true
    }

    private func configureSync() {
        syncEpoch += 1
        cancellation.cancel()
        cancellation = PromptSyncCancellation()
        isSyncing = false
        syncAgain = false
        retryTimer?.invalidate()
        fileWatcher?.cancel()
        fileWatcher = nil
        observedDirectory = nil
        cloudRetryPending = false
        if monitorsChanges {
            retryTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
                self?.loadPrompts()
            }
        }
        requestCloudSync()
    }

    func requestCloudSync() {
        guard isiCloudSyncEnabled, let snapshot = state else { return }
        guard !isSyncing else { syncAgain = true; return }
        // Never upload a memory-only edit if the local safety copy failed.
        if snapshot.pendingCloudUpload && !persistState() { return }
        isSyncing = true
        let epoch = syncEpoch
        let version = generation
        let cancellation = self.cancellation
        let cloudStorage = self.cloudStorage
        cloudQueue.async { [weak self] in
            let result = Result { try cloudStorage.synchronize(snapshot, cancellation: cancellation) }
            DispatchQueue.main.async { [weak self] in
                guard let self = self, epoch == self.syncEpoch, self.isiCloudSyncEnabled else { return }
                // SwiftUI bindings can change before their onChange save callback.
                if self.allPrompts != self.state?.document.prompts {
                    _ = self.savePrompts()
                }
                switch result {
                case .success(let received):
                    self.watchCloudDirectory(received.directory)
                    if version != self.generation {
                        // Rebase edits made during I/O onto the received copy. Merely
                        // updating the baseline here would discard remote additions
                        // on the next upload.
                        if var current = self.state {
                            current.cloudBaseline = snapshot.document
                            current.pendingCloudUpload = true
                            let merged = PromptReconciler.merge(local: current, remote: received.document)
                            let next = LocalPromptState(document: merged, pendingCloudUpload: merged != received.document,
                                                        cloudBaseline: received.document)
                            do {
                                try self.persistence.save(next)
                                self.state = next
                                self.display(merged)
                                self.syncAgain = next.pendingCloudUpload
                            } catch {
                                self.needsLocalRetry = true
                                self.logFailure("rebase save", error)
                            }
                        }
                    } else {
                        let next = LocalPromptState(document: received.document, cloudBaseline: received.document)
                        do {
                            // Commit locally BEFORE publishing remote data to the UI.
                            try self.persistence.save(next)
                            self.state = next
                            self.display(next.document)
                            self.needsLocalRetry = false
                            self.cloudRetryPending = false
                        } catch {
                            self.needsLocalRetry = true
                            self.logFailure("cloud cache", error)
                        }
                    }
                case .failure(let error):
                    self.handleCloudFailure(error)
                }
                self.isSyncing = false
                if self.syncAgain {
                    self.syncAgain = false
                    self.requestCloudSync()
                }
            }
        }
    }

    private func handleCloudFailure(_ error: Error) {
        if monitorsChanges {
            recoverLegacyCloudCopy(NSUbiquitousKeyValueStore.default.data(forKey: "allPrompts_Sync"))
        }
        if case PromptStorageError.cancelled = error { return }
        if !cloudRetryPending { logFailure("cloud load", error) }
        cloudRetryPending = true
    }

    private func watchCloudDirectory(_ directory: URL) {
        guard monitorsChanges, observedDirectory != directory else { return }
        fileWatcher?.cancel()
        let descriptor = open(directory.path, O_EVTONLY)
        guard descriptor != -1 else { return }
        observedDirectory = directory
        let watcher = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .rename, .delete], queue: .main)
        watcher.setEventHandler { [weak self] in self?.requestCloudSync() }
        watcher.setCancelHandler { close(descriptor) }
        fileWatcher = watcher
        watcher.resume()
    }

    private func logFailure(_ operation: String, _ error: Error) {
        let nsError = error as NSError
        // Do not log JSON, prompts, API keys, or error descriptions containing data.
        DebugLogger.shared.log("Assistant storage: \(operation) failed (\(nsError.domain), \(nsError.code)).", type: .error)
    }

    func exportBackup() -> URL? {
        guard hasLoadedData else { return nil }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Sidey_Backup_\(Int(Date().timeIntervalSince1970)).json"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            let document = SyncData(prompts: allPrompts, settings: currentSettings(), allowsEmptyPrompts: allPrompts.isEmpty ? true : nil)
            try JSONEncoder().encode(document).write(to: url, options: .atomic)
            return url
        } catch {
            logFailure("export", error)
            return nil
        }
    }

    func importBackup() -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        do {
            let document = try SyncData.decode(Data(contentsOf: url))
            let next = LocalPromptState(document: document, pendingCloudUpload: true, cloudBaseline: state?.cloudBaseline)
            try persistence.save(next)
            state = next
            generation += 1
            display(document)
            needsLocalRetry = false
            requestCloudSync()
            return true
        } catch {
            logFailure("import", error)
            return false
        }
    }

    func getPrompts(for bundleID: String) -> [Prompt] {
        let matching = allPrompts.filter { $0.apps.contains("*") || $0.apps.contains(bundleID) }
        return matching.filter { !$0.apps.contains("*") } + matching.filter { $0.apps.contains("*") }
    }
}
