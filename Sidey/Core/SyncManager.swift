import Foundation
import SwiftUI

class SyncManager: ObservableObject {
    static let shared = SyncManager()
    
    @AppStorage("isiCloudSyncEnabled") var isiCloudSyncEnabled = false
    @Published var lastSyncTime: Date?
    @Published var lastSyncStatus: String = ""
    
    private let kvs = NSUbiquitousKeyValueStore.default
    private let keysToSync = ["usePublicService", "openAI_Provider", "openAI_APIFormat", "openAI_APIKey", "openAI_BaseURL", "openAI_Model", "alwaysOnTop", "showDockIcon", "windowOpacity", "sendBehavior", "appLanguage", "hotKeyKeyCode", "hotKeyModifiers", "menuBarIcon", "assistantWindowType"]
    
    init() {
        NotificationCenter.default.addObserver(self, selector: #selector(externalChange), name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs)
        kvs.synchronize()
    }
    
    @objc private func externalChange(notification: Notification) {
        // KVS is a legacy recovery source, not a second writer of the assistant file.
        // In particular, an empty/stale KVS notification must never clear assistants.
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.isiCloudSyncEnabled else { return }
            let changedKeys = notification.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? []
            for key in changedKeys where self.keysToSync.contains(key) {
                if let value = self.kvs.object(forKey: key) {
                    UserDefaults.standard.set(value, forKey: key)
                }
            }
            if changedKeys.contains("allPrompts_Sync") {
                PromptStore.shared.recoverLegacyCloudCopy(self.kvs.data(forKey: "allPrompts_Sync"))
            }
            PromptStore.shared.loadPrompts()
            if changedKeys.contains("hotKeyKeyCode") || changedKeys.contains("hotKeyModifiers") {
                HotKeyManager.shared.registerHotkey()
            }
        }
    }

    func syncToCloud() {
        // Persist settings locally even while cloud sync is disabled/offline.
        PromptStore.shared.savePrompts()
        guard isiCloudSyncEnabled else { return }
        
        for key in keysToSync {
            if let val = UserDefaults.standard.object(forKey: key) {
                kvs.set(val, forKey: key)
            }
        }
        kvs.synchronize()
        
        DispatchQueue.main.async {
            self.lastSyncTime = Date()
            self.lastSyncStatus = "Local -> Cloud"
        }
    }
    
}
