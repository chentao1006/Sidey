import Foundation
import Combine

public struct Interaction: Codable, Identifiable {
    public var id: UUID
    public var timestamp: Date
    public var appBundleID: String
    public var appName: String
    public var promptID: String?
    public var promptName: String
    public var systemPrompt: String
    public var userMessage: String
    public var aiResponse: String
    
    public init(id: UUID = UUID(), timestamp: Date = Date(), appBundleID: String, appName: String, promptID: String? = nil, promptName: String, systemPrompt: String, userMessage: String, aiResponse: String) {
        self.id = id
        self.timestamp = timestamp
        self.appBundleID = appBundleID
        self.appName = appName
        self.promptID = promptID
        self.promptName = promptName
        self.systemPrompt = systemPrompt
        self.userMessage = userMessage
        self.aiResponse = aiResponse
    }
}

public class HistoryStore: ObservableObject {
    public static let shared = HistoryStore()
    
    @Published public private(set) var interactions: [Interaction] = []
    
    private let fileURL: URL
    
    let removed = PassthroughSubject<Set<UUID>, Never>()

    init(fileURL: URL) {
        self.fileURL = fileURL
        loadHistory()
    }

    private convenience init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appDir = appSupport.appendingPathComponent("Sidey", isDirectory: true)
        
        if !FileManager.default.fileExists(atPath: appDir.path) {
            try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true, attributes: nil)
        }
        
        self.init(fileURL: appDir.appendingPathComponent("history.json"))
    }
    
    public func addInteraction(_ interaction: Interaction) {
        DispatchQueue.main.async {
            self.interactions.insert(interaction, at: 0)
            
            // Retain up to 2000 records to prevent infinite file size growth
            if self.interactions.count > 2000 {
                self.interactions.removeLast(self.interactions.count - 2000)
            }
            
            self.saveHistory()
        }
    }
    
    private func loadHistory() {
        if !FileManager.default.fileExists(atPath: fileURL.path) { return }
        
        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try JSONDecoder().decode([Interaction].self, from: data)
            // Notification taps during launch need the saved response immediately.
            interactions = decoded
        } catch {
            print("Failed to load interaction history: \(error)")
        }
    }
    
    private func write(_ items: [Interaction]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        try encoder.encode(items).write(to: fileURL, options: .atomic)
    }

    private func saveHistory() {
        do { try write(interactions) }
        catch { print("Failed to save interaction history: \(error)") }
    }

    func history(for bundleID: String) -> [Interaction] {
        interactions.filter { $0.appBundleID == bundleID }
    }

    func deleteInteraction(id: UUID, for bundleID: String) throws {
        guard interactions.contains(where: { $0.id == id && $0.appBundleID == bundleID }) else { return }
        try remove(ids: [id])
    }

    func clearHistory(for bundleID: String) throws {
        try remove(ids: Set(history(for: bundleID).map(\.id)))
    }

    private func remove(ids: Set<UUID>) throws {
        let remaining = interactions.filter { !ids.contains($0.id) }
        guard remaining.count != interactions.count else { return }
        try write(remaining)
        interactions = remaining
        removed.send(ids)
    }
}
