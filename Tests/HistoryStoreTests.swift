import Foundation

@main
struct HistoryStoreTests {
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("history.json")

        func item(_ app: String, _ assistant: String) -> Interaction {
            Interaction(appBundleID: app, appName: "Same name", promptName: assistant,
                        systemPrompt: "", userMessage: "Same question", aiResponse: "OK")
        }

        let first = item("app.a", "One")
        let second = item("app.a", "Two")
        let other = item("app.b", "One")
        try JSONEncoder().encode([first, other, second]).write(to: file)
        let store = HistoryStore(fileURL: file)
        var removed: [Set<UUID>] = []
        let subscription = store.removed.sink { removed.append($0) }
        defer { subscription.cancel() }
        precondition(store.history(for: "app.a").map(\.id) == [first.id, second.id])
        try store.deleteInteraction(id: other.id, for: "app.a")
        precondition(store.interactions.count == 3 && removed.isEmpty)
        try store.deleteInteraction(id: first.id, for: "app.a")
        precondition(HistoryStore(fileURL: file).interactions.map(\.id) == [other.id, second.id])
        try store.clearHistory(for: "app.a")
        precondition(HistoryStore(fileURL: file).interactions.map(\.id) == [other.id])
        precondition(removed == [[first.id], [second.id]])
        print("History isolation and persistence passed")
    }
}
