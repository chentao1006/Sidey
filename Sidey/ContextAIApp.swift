import SwiftUI
import AppKit
import ServiceManagement
import Carbon
import Aptabase
import Combine

// Fixed wire names only: accepting a closed enum prevents accidental transmission
// of user strings, selected text, URLs, app identifiers, or error descriptions.
enum AnalyticsEvent: String, CaseIterable {
    case accessibilityPermissionRequested = "accessibility_permission_requested"
    case addAssistant = "add_assistant"
    case addAssistantBulk = "add_assistant_bulk"
    case alwaysOnTopDisabled = "always_on_top_disabled"
    case alwaysOnTopEnabled = "always_on_top_enabled"
    case analyticsEnabled = "analytics_enabled"
    case apiFormatChanged = "api_format_changed"
    case appReopened = "app_reopened"
    case assistantAppMappingChanged = "assistant_app_mapping_changed"
    case assistantCursorOpened = "assistant_cursor_opened"
    case assistantCycled = "assistant_cycled"
    case assistantDeleted = "assistant_deleted"
    case assistantEditOpened = "assistant_edit_opened"
    case assistantHotkeyOpened = "assistant_hotkey_opened"
    case assistantMenubarClosed = "assistant_menubar_closed"
    case assistantMenubarOpened = "assistant_menubar_opened"
    case assistantPopoverOpened = "assistant_popover_opened"
    case assistantRegularOpened = "assistant_regular_opened"
    case assistantReordered = "assistant_reordered"
    case assistantSaveFailed = "assistant_save_failed"
    case autoCreateGenerationFailed = "auto_create_generation_failed"
    case autoCreateGenerationStarted = "auto_create_generation_started"
    case autoCreateGenerationSucceeded = "auto_create_generation_succeeded"
    case autoCreateOpened = "auto_create_opened"
    case backgroundResponseCompleted = "background_response_completed"
    case backupExportNotCompleted = "backup_export_not_completed"
    case backupExportStarted = "backup_export_started"
    case backupExportSucceeded = "backup_export_succeeded"
    case backupImportNotCompleted = "backup_import_not_completed"
    case backupImportStarted = "backup_import_started"
    case backupImportSucceeded = "backup_import_succeeded"
    case checkForUpdates = "check_for_updates"
    case connectionTestFailed = "connection_test_failed"
    case connectionTestStarted = "connection_test_started"
    case connectionTestSucceeded = "connection_test_succeeded"
    case contextLimitChanged = "context_limit_changed"
    case customServiceSelected = "custom_service_selected"
    case debugLogsCleared = "debug_logs_cleared"
    case directAssistantSelected = "direct_assistant_selected"
    case dockingPositionChanged = "docking_position_changed"
    case globalShortcutChanged = "global_shortcut_changed"
    case historyCleared = "history_cleared"
    case historyDeleteFailed = "history_delete_failed"
    case historyItemDeleted = "history_item_deleted"
    case historyItemOpened = "history_item_opened"
    case historyOpened = "history_opened"
    case icloudSyncDisabled = "icloud_sync_disabled"
    case icloudSyncEnabled = "icloud_sync_enabled"
    case inputCleared = "input_cleared"
    case languageChanged = "language_changed"
    case launchAtLoginDisabled = "launch_at_login_disabled"
    case launchAtLoginEnabled = "launch_at_login_enabled"
    case launchAtLoginFailed = "launch_at_login_failed"
    case menubarContextMenuOpened = "menubar_context_menu_opened"
    case menubarDirectAssistant = "menubar_direct_assistant"
    case menubarIconChanged = "menubar_icon_changed"
    case notificationEnqueueFailed = "notification_enqueue_failed"
    case notificationEnqueued = "notification_enqueued"
    case notificationOpened = "notification_opened"
    case notificationPermissionBlocked = "notification_permission_blocked"
    case notificationPermissionDeclined = "notification_permission_declined"
    case notificationPermissionFailed = "notification_permission_failed"
    case notificationPermissionGranted = "notification_permission_granted"
    case popclipInstallFailed = "popclip_install_failed"
    case popclipInstallHandoffSucceeded = "popclip_install_handoff_succeeded"
    case popclipInstallRequested = "popclip_install_requested"
    case popclipTipDismissed = "popclip_tip_dismissed"
    case providerPresetChanged = "provider_preset_changed"
    case publicServiceSelected = "public_service_selected"
    case quickAssistantCleared = "quick_assistant_cleared"
    case quickAssistantSent = "quick_assistant_sent"
    case quickClipboardUsed = "quick_clipboard_used"
    case quickInputUsed = "quick_input_used"
    case quit = "quit"
    case regularAssistantSent = "regular_assistant_sent"
    case requestCancelled = "request_cancelled"
    case requestCustomService = "request_custom_service"
    case requestEmptyResponse = "request_empty_response"
    case requestFailedAuthorization = "request_failed_authorization"
    case requestFailedClient = "request_failed_client"
    case requestFailedEncoding = "request_failed_encoding"
    case requestFailedHttp = "request_failed_http"
    case requestFailedInvalidUrl = "request_failed_invalid_url"
    case requestFailedMissingKey = "request_failed_missing_key"
    case requestFailedNetwork = "request_failed_network"
    case requestFailedParse = "request_failed_parse"
    case requestFailedRateLimit = "request_failed_rate_limit"
    case requestFailedServer = "request_failed_server"
    case requestFailedTimeout = "request_failed_timeout"
    case requestFormatAnthropic = "request_format_anthropic"
    case requestFormatGemini = "request_format_gemini"
    case requestFormatOllama = "request_format_ollama"
    case requestFormatOpenai = "request_format_openai"
    case requestNetworkRetry = "request_network_retry"
    case requestPublicService = "request_public_service"
    case requestSucceeded = "request_succeeded"
    case responseCopied = "response_copied"
    case responseRetried = "response_retried"
    case selectionCaptureDisabled = "selection_capture_disabled"
    case selectionCaptureEnabled = "selection_capture_enabled"
    case selectionCaptureUsed = "selection_capture_used"
    case sendBehaviorChanged = "send_behavior_changed"
    case sendRequest = "send_request"
    case settingsAboutOpened = "settings_about_opened"
    case settingsAiServiceOpened = "settings_ai_service_opened"
    case settingsDataOpened = "settings_data_opened"
    case settingsGeneralOpened = "settings_general_opened"
    case settingsPromptsOpened = "settings_prompts_opened"
    case showAssistant = "show_assistant"
    case showSettings = "show_settings"
    case urlSendOpened = "url_send_opened"
    case windowCompanionDirectAssistant = "window_companion_direct_assistant"
    case windowCompanionDisabled = "window_companion_disabled"
    case windowCompanionEnabled = "window_companion_enabled"
    case windowCompanionOpened = "window_companion_opened"
    case windowDockingDisabled = "window_docking_disabled"
    case windowDockingEnabled = "window_docking_enabled"
    case windowOpacityChanged = "window_opacity_changed"
    case windowTypeChanged = "window_type_changed"
    case windowTypeMenuChanged = "window_type_menu_changed"
}

enum AppAnalytics {
    static let appKey = "A-SH-90f81c06638f080a99b619e492ed5482"

    private static var initialized = false
    private static var lastHeartbeat: Date?
    private static var pendingFeatureFlush = false

    static func initialize() {
        guard !initialized else { return }
        initialized = true
        Aptabase.shared.initialize(appKey: appKey, with: InitOptions(host: "https://appstats.ct106.cc"))
    }

    static func trackEvent(_ event: AnalyticsEvent) {
        guard UserDefaults.standard.bool(forKey: "allowAnalytics") else { return }
        // Keep the SDK on the main queue and recheck consent before recording an
        // event originating from an asynchronous request or notification callback.
        if Thread.isMainThread {
            Aptabase.shared.trackEvent(event.rawValue)
            // Multiple events for one action should use the SDK batch rather
            // than each creating a separate HTTP request. Keep the existing
            // heartbeat and 60-second fallback flush for menu bar sessions.
            if event == .quit {
                Aptabase.shared.flush()
            } else if !pendingFeatureFlush {
                pendingFeatureFlush = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    pendingFeatureFlush = false
                    Aptabase.shared.flush()
                }
            }
        } else {
            DispatchQueue.main.async { trackEvent(event) }
        }
    }

    // Menu bar apps may never become active; do not depend on the SDK's
    // foreground notification to send the existing daily active event.
    static func trackDailyHeartbeat() {
        let now = Date()
        if let lastHeartbeat, Calendar.autoupdatingCurrent.isDate(lastHeartbeat, inSameDayAs: now) {
            return
        }
        lastHeartbeat = now
        Aptabase.shared.trackEvent("daily_heartbeat")
        Aptabase.shared.flush()
    }
}

@main
struct SideyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @AppStorage("appLanguage") private var appLanguage = "system"
    @AppStorage("menuBarIcon") private var menuBarIcon = "brain"
    
    init() {
        AppAnalytics.initialize()
        _ = SyncManager.shared
        _ = NotificationManager.shared
    }
    
    var currentLocale: Locale {
        let lang = UserDefaults.standard.string(forKey: "appLanguage") ?? "system"
        return lang == "system" ? .current : Locale(identifier: lang)
    }
    
    var body: some Scene {
        Settings {
            EmptyView()
        }
        .commands {
            CommandGroup(replacing: .systemServices) {
                GlobalHotKeyListener()
            }
        }
    }
}

struct GlobalHotKeyListener: View {
    var body: some View {
        EmptyView()
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("CXAIToggleMainWindow"))) { _ in
            }
    }
}

enum PendingTextPresentation {
    case input
    case placeholder
}

extension Notification.Name {
    static let quickPanelEscape = Notification.Name("SideyQuickPanelEscape")
    static let quickPanelOpened = Notification.Name("SideyQuickPanelOpened")
}

final class QuickAssistantPanel: NSPanel {
    var hasResponse = false
    var hasDraft = false
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, let contentView {
            let point = contentView.convert(event.locationInWindow, from: nil)
            let inset = Self.contentInset
            // Reserve only the empty border for dragging. Editors and controls keep their events.
            if !contentView.bounds.insetBy(dx: inset, dy: inset).contains(point) {
                if !isKeyWindow {
                    makeKeyAndOrderFront(nil)
                    AppDelegate.shared.focusAssistantInput(in: self)
                }
                performDrag(with: event)
                fit(height: frame.height)
                return
            }
        }
        if event.type == .keyDown, event.keyCode == 53 {
            // Let the active input method consume Escape while composition is in progress.
            if let textView = firstResponder as? NSTextView, textView.hasMarkedText() {
                super.sendEvent(event)
            } else if !event.isARepeat {
                if hasResponse {
                    NotificationCenter.default.post(name: .quickPanelEscape, object: self)
                } else {
                    performClose(nil)
                }
            }
            return
        }
        super.sendEvent(event)
    }

    static let initialSize = NSSize(width: 540, height: 112)
    static let contentInset: CGFloat = 16

    static func heightLimit(for visibleHeight: CGFloat) -> CGFloat {
        floor(visibleHeight * 0.85)
    }

    private var top: CGFloat = 0
    private var lastLayoutTop: CGFloat?

    enum Placement {
        case center, hotKey, cursor, menuBar
    }

    func place(on screen: NSScreen?, placement: Placement, menuButton: NSRect?) {
        guard let bounds = screen?.visibleFrame else { return }
        let mouse = NSEvent.mouseLocation
        let left: CGFloat
        switch placement {
        case .menuBar:
            left = (menuButton?.midX ?? mouse.x) - frame.width / 2
            top = min(menuButton?.minY ?? bounds.maxY, bounds.maxY) - 6
        case .cursor:
            // Keep the input near the click, flipping above it near the bottom edge.
            left = mouse.x - 24
            let below = mouse.y - 12
            top = below - Self.initialSize.height >= bounds.minY + 16
                ? below : mouse.y + 12 + Self.initialSize.height
        case .hotKey, .center:
            left = bounds.midX - frame.width / 2
            let centerY = placement == .hotKey ? bounds.minY + bounds.height * 0.61803398875 : bounds.midY
            top = centerY + Self.initialSize.height / 2
        }
        top = min(top, bounds.maxY - 6)
        let x = max(bounds.minX + 8, min(left, bounds.maxX - frame.width - 8))
        setFrameOrigin(NSPoint(x: x, y: max(bounds.minY + 16, top - frame.height)))
        lastLayoutTop = frame.maxY
    }

    func avoidCovering(_ others: [QuickAssistantPanel], within bounds: NSRect) {
        let start = frame.origin
        let dx: CGFloat = frame.midX > bounds.midX ? -36 : 36
        let dy: CGFloat = frame.midY > bounds.midY ? -48 : 48
        for step in 0...others.count {
            let x = min(max(start.x + CGFloat(step) * dx, bounds.minX + 8), bounds.maxX - frame.width - 8)
            let y = min(max(start.y + CGFloat(step) * dy, bounds.minY + 16), bounds.maxY - frame.height - 6)
            let candidate = NSPoint(x: x, y: y)
            let edge = y + frame.height
            if others.contains(where: { abs($0.frame.minX - x) < 32 && abs($0.frame.maxY - edge) < 42 }) { continue }
            if step > 0 {
                setFrameOrigin(candidate)
                top = frame.maxY
                lastLayoutTop = top
            }
            break
        }
    }

    func fit(height: CGFloat) {
        guard height > 0, let bounds = (screen ?? NSScreen.main)?.visibleFrame else { return }
        let bottom = bounds.minY + 16
        let ceiling = bounds.maxY - 6
        // Keep the original anchor when growth pushes the panel up from the bottom.
        if frame.maxY != lastLayoutTop { top = frame.maxY }
        var rect = frame
        rect.size.height = min(ceil(height), Self.heightLimit(for: bounds.height), ceiling - bottom)
        rect.origin.y = max(bottom, min(top, ceiling) - rect.height)
        // A move or display change can require repositioning even at the height cap.
        if rect != frame { setFrame(rect, display: true) }
        lastLayoutTop = frame.maxY
    }

    func constrainAfterResize() {
        guard isVisible, let bounds = (screen ?? NSScreen.main)?.visibleFrame else { return }
        let y = max(bounds.minY + 16, min(frame.minY, bounds.maxY - frame.height - 6))
        guard y != frame.minY else { return }
        setFrameOrigin(NSPoint(x: frame.minX, y: y))
        lastLayoutTop = frame.maxY
    }

    override func performClose(_ sender: Any?) {
        AppDelegate.shared.closeQuickAssistantPanel(self, returnFocus: true)
    }
}

struct PendingAssistantText {
    let text: String
    let presentation: PendingTextPresentation
}

/// Keeps the active conversation available while Sidey changes presentation
/// (regular window or quick panel).
final class AssistantSessionCoordinator {
    static let shared = AssistantSessionCoordinator()

    private(set) var states: [String: SessionState] = [:]

    private var historyObserver: AnyCancellable?

    private init() {
        historyObserver = HistoryStore.shared.removed.sink { [weak self] ids in
            guard let self else { return }
            for key in self.states.keys {
                self.states[key]?.exchanges.removeAll { ids.contains($0.id) }
            }
        }
    }

    func state(for key: String) -> SessionState? { states[key] }

    func resetSessions(for bundleID: String) {
        states = states.filter { !$0.key.hasPrefix(bundleID + "|") }
    }

    func save(_ state: SessionState, for key: String) {
        guard !key.isEmpty else { return }
        states[key] = state
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    static var shared: AppDelegate!
    
    var hotKeyManager = HotKeyManager.shared
    var contextDetector = ContextDetector.shared
    
    private var assistantWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var launchReady = false
    private var launchedAsLoginItem = false
    
    private var statusItem: NSStatusItem?
    private var lastMenuActionTime: TimeInterval = 0
    private var statusMenu: NSMenu?
    private var quickPanels: [String: QuickAssistantPanel] = [:]
    private let updaterViewModel = UpdaterViewModel()
    private var pendingAssistantSwitch: (bundleID: String, promptID: String)?
    private var pendingSelections: [String: PendingAssistantText] = [:]
    private var dailyHeartbeatTimer: Timer?
    private var analyticsFlushTimer: Timer?
    #if !APPSTORE
    private var accessibilityCancellable: AnyCancellable?
    #endif

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleAppleEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(kCoreEventClass),
            andEventID: AEEventID(kAEOpenApplication)
        )
    }
    
    @objc func handleAppleEvent(_ event: NSAppleEventDescriptor, withReplyEvent replyEvent: NSAppleEventDescriptor) {
        if event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem {
            launchedAsLoginItem = true
        }
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        
        UserDefaults.standard.register(defaults: [
            "showDockIcon": false,
            "openAI_BaseURL": "https://api.openai.com/v1",
            "usePublicService": true,
            "assistantWindowType": "menuBarPopover"
        ])
        
        setupAssistantWindow()
        setupIconWindow()
        setupStatusItem()
        // Nonactivating panels can lose key status before the next outside click.
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            self?.hidePanelsWithoutResponse(except: nil)
        }
        NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            self?.hidePanelsWithoutResponse(except: event.window)
            return event
        }
        NotificationManager.shared.openPendingResponseIfNeeded()
        
        let showDockIcon = UserDefaults.standard.bool(forKey: "showDockIcon")
        NSApplication.shared.setActivationPolicy(showDockIcon ? .regular : .accessory)
        
        if let iconURL = Bundle.sideyModule.url(forResource: "Mac-512", withExtension: "png"),
           let icon = NSImage(contentsOf: iconURL) {
            NSApplication.shared.applicationIconImage = icon
        }
        
        #if !APPSTORE
        // Initialize selection monitoring only when already authorized.
        if PermissionManager.shared.checkAccessibilityStatus() {
            _ = FloatingButtonManager.shared
            SelectionMonitor.shared.start()
        }
        accessibilityCancellable = PermissionManager.shared.$isAccessibilityGranted
            .removeDuplicates()
            .sink { granted in
                guard granted else { return }
                _ = FloatingButtonManager.shared
                SelectionMonitor.shared.start()
            }
        #endif
        
        // Use a small delay to detect manual launch vs login launch
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            if !self.launchedAsLoginItem {
                #if APPSTORE
                if self.usesRegularAssistantWindow {
                    self.showAssistant()
                }
                #else
                if self.usesRegularAssistantWindow && PermissionManager.shared.checkAccessibilityStatus() {
                    self.showAssistant()
                }
                #endif
                
                // If API key is not set and not using public service, also show settings
                let apiKey = UserDefaults.standard.string(forKey: "openAI_APIKey") ?? ""
                let usePublicService = UserDefaults.standard.bool(forKey: "usePublicService")
                if !usePublicService && apiKey.isEmpty {
                    UserDefaults.standard.set("api", forKey: "settingsSelectedTab")
                    self.showSettings()
                }
            }
            self.launchReady = true
        }
        
        NotificationCenter.default.addObserver(forName: Notification.Name("CXAIToggleMainWindow"), object: nil, queue: .main) { _ in
            self.showAssistantWithCurrentSelection(placement: .hotKey)
        }
        
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] notification in
            guard let closingWindow = notification.object as? NSWindow,
                  closingWindow == self?.assistantWindow else { return }
            
            DispatchQueue.main.async {
                self?.updateDockIconVisibility()
                // Update docking state to reflect manual closure
                DockingManager.shared.updateAssistantState(isVisible: false)
                DebugLogger.shared.log("Assistant window closed manually, disabling adsorption for current app.")
            }
        }
        
        setupAnalyticsPrompt()
        AppAnalytics.trackDailyHeartbeat()
        scheduleDailyHeartbeat()
        // Retry queued events even if Sidey remains a nonactivating accessory.
        analyticsFlushTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            Aptabase.shared.flush()
        }
    }

    private func scheduleDailyHeartbeat() {
        dailyHeartbeatTimer?.invalidate()

        let calendar = Calendar.autoupdatingCurrent
        guard let nextMidnight = calendar.nextDate(
            after: Date(),
            matching: DateComponents(hour: 0, minute: 0, second: 0),
            matchingPolicy: .nextTime
        ) else { return }

        dailyHeartbeatTimer = Timer.scheduledTimer(
            withTimeInterval: nextMidnight.timeIntervalSinceNow,
            repeats: false
        ) { [weak self] _ in
            AppAnalytics.trackDailyHeartbeat()
            self?.scheduleDailyHeartbeat()
        }
    }
    
    private func setupAnalyticsPrompt() {
        guard !UserDefaults.standard.bool(forKey: "hasAskedAnalytics") else { return }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 600) {
            guard !UserDefaults.standard.bool(forKey: "hasAskedAnalytics") else { return }
            
            let alert = NSAlert()
            alert.messageText = L("Help Improve Sidey")
            alert.informativeText = L("Would you like to share anonymous usage data to help improve the app? You can change this later in Settings > About.")
            alert.addButton(withTitle: L("Yes, Share Anonymous Data"))
            alert.addButton(withTitle: L("No Thanks"))
            
            let showAndHandle = {
                NSApplication.shared.activate(ignoringOtherApps: true)
                let response = alert.runModal()
                UserDefaults.standard.set(true, forKey: "hasAskedAnalytics")
                if response == .alertFirstButtonReturn {
                    UserDefaults.standard.set(true, forKey: "allowAnalytics")
                    AppAnalytics.initialize()
                    AppAnalytics.trackEvent(.analyticsEnabled)
                }
            }
            
            if let window = NSApplication.shared.windows.first(where: { $0.isKeyWindow }) {
                alert.beginSheetModal(for: window) { response in
                    UserDefaults.standard.set(true, forKey: "hasAskedAnalytics")
                    if response == .alertFirstButtonReturn {
                        UserDefaults.standard.set(true, forKey: "allowAnalytics")
                        AppAnalytics.initialize()
                        AppAnalytics.trackEvent(.analyticsEnabled)
                    }
                }
            } else {
                showAndHandle()
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            handleIncomingURL(url)
        }
    }

    private func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "sidey" else { return }

        switch url.host?.lowercased() {
        case "send":
            AppAnalytics.trackEvent(.urlSendOpened)
            handleSendURL(url)
        default:
            break
        }
    }

    private func handleSendURL(_ url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let text = components.queryItems?.first(where: { $0.name == "text" })?.value,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showAssistant(placement: .cursor)
            return
        }

        queueSelectedTextForAssistant(text, presentation: .placeholder)
        showAssistant(placement: .cursor)
        notifyPendingSelectedTextIfNeeded()
    }
    
    private func setupAssistantWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 620),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.title = L("Sidey")
        window.isReleasedWhenClosed = false
        window.backgroundColor = .windowBackgroundColor
        
        if !window.setFrameUsingName("AssistantWindow") {
            if let screen = NSScreen.main {
                let targetWidth: CGFloat = 420
                let targetHeight: CGFloat = 620
                let targetX = screen.visibleFrame.maxX - targetWidth - 40
                let targetY = screen.visibleFrame.maxY - targetHeight - 60
                window.setFrame(NSRect(x: targetX, y: targetY, width: targetWidth, height: targetHeight), display: true)
            } else {
                window.center()
            }
        }
        window.setFrameAutosaveName("AssistantWindow")
        
        let assistantView = AssistantWindow()
        window.contentView = NSHostingView(rootView: assistantView)
        window.contentView = NSHostingView(rootView: assistantView)
        self.assistantWindow = window
        DockingManager.shared.assistantWindow = window
    }
    
    private func setupIconWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 120, height: 700),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.level = .normal
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        
        let iconView = AdsorptionIconView(onClick: { [weak self] in
            AppAnalytics.trackEvent(.windowCompanionOpened)
            self?.showAssistant()
        }, onClickWithAssistant: { [weak self] promptID in
            AppAnalytics.trackEvent(.windowCompanionDirectAssistant)
            let bundleID = DockingManager.shared.lastObservedBundleID ?? ContextDetector.shared.currentBundleID
            self?.showAssistant(bundleID: bundleID)
            NotificationCenter.default.post(name: Notification.Name("SideyDirectSend"), object: nil, userInfo: [
                "promptID": promptID,
                "bundleID": bundleID
            ])
        })
        
        window.contentView = NSHostingView(rootView: iconView)
        DockingManager.shared.iconWindow = window
    }
    
    func showAssistant(targetScreen: NSScreen? = nil, shouldActivate: Bool = true,
                       placement: QuickAssistantPanel.Placement = .center, bundleID: String? = nil) {
        AppAnalytics.trackEvent(.showAssistant)
        switch placement {
        case .hotKey: AppAnalytics.trackEvent(.assistantHotkeyOpened)
        case .menuBar: AppAnalytics.trackEvent(.assistantMenubarOpened)
        case .cursor: AppAnalytics.trackEvent(.assistantCursorOpened)
        case .center: break
        }
        if usesRegularAssistantWindow {
            AppAnalytics.trackEvent(.assistantRegularOpened)
            showStandardAssistant(targetScreen: targetScreen, shouldActivate: shouldActivate,
                                  positionInputAtMouse: placement == .cursor || placement == .hotKey)
        } else {
            AppAnalytics.trackEvent(.assistantPopoverOpened)
            showQuickPanel(for: bundleID ?? contextDetector.currentBundleID, on: targetScreen ?? screenForMouseCursor(), placement: placement)
        }
    }

    private func showAssistantWithCurrentSelection(placement: QuickAssistantPanel.Placement = .center) {
        let bundleID = contextDetector.currentBundleID
        showAssistant(placement: placement, bundleID: bundleID)
        #if !APPSTORE
        let target: NSWindow? = usesRegularAssistantWindow ? assistantWindow : quickPanels[bundleID]
        if let panel = target as? QuickAssistantPanel, panel.hasDraft || panel.hasResponse { return }
        captureSelectedTextForAssistantAsync { [weak self, weak target] text in
            if let text, target?.isVisible == true {
                AppAnalytics.trackEvent(.selectionCaptureUsed)
                self?.queueSelectedTextForAssistant(text, bundleID: bundleID)
                self?.notifyPendingSelectedTextIfNeeded()
            }
        }
        #endif
    }

    #if !APPSTORE
    private func captureSelectedTextForAssistantAsync(completion: @escaping (String?) -> Void) {
        guard PermissionManager.shared.checkAccessibilityStatus() else {
            completion(nil)
            return
        }
        
        if SelectionMonitor.shared.isShowingButton,
           let text = SelectionMonitor.shared.currentSelection,
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            completion(text)
            return
        }
        
        let app = selectionSourceApplication()
        let bundleID = app?.bundleIdentifier ?? ContextDetector.shared.currentBundleID
        guard !bundleID.isEmpty,
              bundleID != Bundle.main.bundleIdentifier,
              !AppBlocklist.isBlockedForSelection(bundleID) else {
            completion(nil)
            return
        }
        
        guard let app else { completion(nil); return }
        SelectionManager.shared.capture(from: app, allowClipboardFallback: true) { text, _ in
            completion(text)
        }
    }

    private func selectionSourceApplication() -> NSRunningApplication? {
        if let frontmost = NSWorkspace.shared.frontmostApplication,
           frontmost.bundleIdentifier != Bundle.main.bundleIdentifier {
            return frontmost
        }
        
        let bundleID = ContextDetector.shared.currentBundleID
        return NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleID }
    }
    #endif
    
    func queueSelectedTextForAssistant(_ selectedText: String?, presentation: PendingTextPresentation = .input, bundleID: String? = nil) {
        guard let selectedText,
              !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let key = usesRegularAssistantWindow ? "" : (bundleID ?? contextDetector.currentBundleID)
        pendingSelections[key] = PendingAssistantText(text: selectedText, presentation: presentation)
    }
    
    func consumeSelectedTextForAssistant(bundleID: String?) -> PendingAssistantText? {
        guard (bundleID == nil) == usesRegularAssistantWindow else { return nil }
        return pendingSelections.removeValue(forKey: bundleID ?? "")
    }

    private func notifyPendingSelectedTextIfNeeded() {
        guard !pendingSelections.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            NotificationCenter.default.post(name: Notification.Name("SideyPendingSelectionAvailable"), object: nil)
        }
    }
    
    private var pendingHistoryIDs: [String: UUID] = [:]

    func consumePendingHistoryID(for bundleID: String) -> UUID? {
        pendingHistoryIDs.removeValue(forKey: bundleID)
    }

    func openAssistant(bundleID: String, promptID: String, historyID: UUID?) {
        if !usesRegularAssistantWindow, let historyID,
           HistoryStore.shared.interactions.contains(where: { $0.id == historyID && $0.appBundleID == bundleID }) {
            pendingHistoryIDs[bundleID] = historyID
            showAssistant(bundleID: bundleID)
            return
        }
        let targetApp = NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleID }
        let targetScreen = targetApp.flatMap { screenForApp($0) }
        pendingAssistantSwitch = (bundleID, promptID)
        DebugLogger.shared.log("Opening assistant from notification for \(bundleID)|\(promptID).", type: .info)
        
        let showAndSwitch = {
            self.showAssistant(targetScreen: targetScreen, bundleID: bundleID)
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                DebugLogger.shared.log("Posting assistant switch for \(bundleID)|\(promptID).", type: .info)
                NotificationCenter.default.post(
                    name: Notification.Name("CXAISwitchSession"),
                    object: nil,
                    userInfo: ["bundleID": bundleID, "promptID": promptID]
                )
            }
        }
        
        if let appURL = targetApp?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { app, error in
                if let error {
                    DebugLogger.shared.log("Failed to activate notification target \(bundleID): \(error.localizedDescription)", type: .error)
                }
                if let app {
                    app.activate(options: [.activateIgnoringOtherApps, .activateAllWindows])
                } else if let targetApp {
                    targetApp.activate(options: [.activateIgnoringOtherApps, .activateAllWindows])
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: showAndSwitch)
            }
        } else {
            if let targetApp {
                targetApp.activate(options: [.activateIgnoringOtherApps, .activateAllWindows])
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: showAndSwitch)
        }
    }
    
    func consumePendingAssistantSwitch(for bundleID: String?) -> (bundleID: String, promptID: String)? {
        guard usesRegularAssistantWindow ? bundleID == nil : bundleID == pendingAssistantSwitch?.bundleID else { return nil }
        let value = pendingAssistantSwitch
        pendingAssistantSwitch = nil
        return value
    }
    
    var usesRegularAssistantWindow: Bool {
        (UserDefaults.standard.string(forKey: "assistantWindowType") ?? "menuBarPopover") == "regularWindow"
    }
    
    func applyAssistantWindowTypePreference() {
        if usesRegularAssistantWindow {
            quickPanels.values.forEach { $0.orderOut(nil) }
        } else {
            if assistantWindow?.isVisible == true {
                assistantWindow?.orderOut(nil)
            }
            DockingManager.shared.iconWindow?.orderOut(nil)
        }
        DockingManager.shared.updatePositions()
    }
    
    func toggleAssistantWindowType() {
        let nextType = usesRegularAssistantWindow ? "menuBarPopover" : "regularWindow"
        UserDefaults.standard.set(nextType, forKey: "assistantWindowType")
        AppAnalytics.trackEvent(.windowTypeMenuChanged)
        applyAssistantWindowTypePreference()
        SyncManager.shared.syncToCloud()
        
        DispatchQueue.main.async {
            self.showAssistant()
        }
    }
    
    func discardQuickSession(for bundleID: String) {
        pendingSelections[bundleID] = nil
        pendingHistoryIDs[bundleID] = nil
        if pendingAssistantSwitch?.bundleID == bundleID { pendingAssistantSwitch = nil }
        AssistantSessionCoordinator.shared.resetSessions(for: bundleID)
    }

    func closeQuickAssistantPanel(_ panel: QuickAssistantPanel, returnFocus: Bool) {
        if panel.isKeyWindow { SelectionManager.shared.cancelCapture() }
        panel.orderOut(nil)
        guard returnFocus, NSApp.isActive else { return }

        guard let bundleID = quickPanels.first(where: { $0.value === panel })?.key,
              !bundleID.isEmpty, bundleID != Bundle.main.bundleIdentifier,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
              !app.isTerminated else { return }
        app.activate(options: [.activateAllWindows])
    }
    
    private func showStandardAssistant(targetScreen: NSScreen? = nil, shouldActivate: Bool = true, positionInputAtMouse: Bool = false) {
        quickPanels.values.forEach { $0.orderOut(nil) }
        
        guard let window = assistantWindow else {
            setupAssistantWindow()
            showStandardAssistant(targetScreen: targetScreen, shouldActivate: shouldActivate, positionInputAtMouse: positionInputAtMouse)
            return
        }
        
        // Show in the desktop where the user invoked Sidey instead of switching Spaces.
        window.collectionBehavior.remove(.canJoinAllSpaces)
        window.collectionBehavior.insert(.moveToActiveSpace)
        
        // Step 2: Move to the target screen (if needed) before making it visible.
        let screen = targetScreen ?? screenForMouseCursor()
        if let screen = screen, window.screen != screen {
            moveWindow(window, toScreen: screen)
        }
        
        // Update docking state BEFORE showing to avoid flash
        DockingManager.shared.updateAssistantState(isVisible: true)
        
        // Step 3: Show the window
        if shouldActivate {
            NSApplication.shared.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        } else {
            window.orderFrontRegardless()
        }

        if positionInputAtMouse {
            let mouseLocation = NSEvent.mouseLocation
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window else { return }
                self.alignAssistantInputTopLeft(to: mouseLocation, in: window)
            }
        }
        
        NotificationCenter.default.post(name: Notification.Name("SideyRefreshContext"), object: nil, userInfo: nil)
        
        // Keep the movable window bound to the current active Space.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            window.collectionBehavior.remove(.canJoinAllSpaces)
            window.collectionBehavior.insert(.moveToActiveSpace)
            if shouldActivate {
                NSApplication.shared.activate(ignoringOtherApps: true)
                window.makeKeyAndOrderFront(nil)
            }
        }
    }

    /// Anchors against the rendered text input, so layout changes do not affect placement.
    private func alignAssistantInputTopLeft(to mouseLocation: CGPoint, in window: NSWindow) {
        guard let contentView = window.contentView,
              let inputView = firstEditableTextView(in: contentView) else { return }

        let inputFrame = window.convertToScreen(inputView.convert(inputView.bounds, to: nil))
        // The text view sits inside the input field's 8-point SwiftUI padding.
        let inputTopLeft = CGPoint(x: inputFrame.minX - 8, y: inputFrame.maxY + 8)
        let offset = CGPoint(x: mouseLocation.x - inputTopLeft.x, y: mouseLocation.y - inputTopLeft.y)
        let desiredOrigin = CGPoint(x: window.frame.origin.x + offset.x, y: window.frame.origin.y + offset.y)
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) ?? window.screen ?? NSScreen.main
        guard let visibleFrame = screen?.visibleFrame else {
            window.setFrameOrigin(desiredOrigin)
            return
        }

        let maxX = max(visibleFrame.minX, visibleFrame.maxX - window.frame.width)
        let maxY = max(visibleFrame.minY, visibleFrame.maxY - window.frame.height)
        let clampedOrigin = CGPoint(
            x: min(max(desiredOrigin.x, visibleFrame.minX), maxX),
            y: min(max(desiredOrigin.y, visibleFrame.minY), maxY)
        )
        window.setFrameOrigin(clampedOrigin)
    }

    private func firstEditableTextView(in view: NSView) -> NSTextView? {
        if let textView = view as? NSTextView, textView.isEditable {
            return textView
        }
        for subview in view.subviews {
            if let textView = firstEditableTextView(in: subview) {
                return textView
            }
        }
        return nil
    }

    func focusAssistantInput(in window: NSWindow) {
        guard let contentView = window.contentView,
              let inputView = firstEditableTextView(in: contentView) else { return }
        window.makeFirstResponder(inputView)
    }

    
    /// Returns the screen the mouse cursor is currently on. No permissions needed.
    func screenForMouseCursor() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) ?? NSScreen.main
    }
    
    /// Returns the screen that the given app's frontmost window is on.
    /// Does NOT filter to on-screen-only so windows in background Spaces are found too.
    /// CGWindowListCopyWindowInfo does not require Accessibility permissions.
    func screenForApp(_ app: NSRunningApplication) -> NSScreen? {
        let pid = app.processIdentifier
        // Omit .optionOnScreenOnly so we also find windows in background Spaces.
        guard let windowList = CGWindowListCopyWindowInfo([.excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        for info in windowList {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? Int32,
                  ownerPID == pid,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = boundsDict["X"], let y = boundsDict["Y"],
                  let w = boundsDict["Width"], let h = boundsDict["Height"],
                  w > 50, h > 50 else { continue }  // skip tiny status-bar/menu windows
            // CGWindow uses top-left origin; convert to Cocoa (bottom-left origin)
            let screenHeight = NSScreen.screens.first?.frame.height ?? 0
            let center = CGPoint(x: x + w / 2, y: screenHeight - y - h / 2)
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
                return screen
            }
        }
        return nil
    }
    
    /// Moves `window` to `screen`, preserving its size and keeping it in a
    /// similar position relative to the screen edges (right-aligned by default).
    private func moveWindow(_ window: NSWindow, toScreen screen: NSScreen) {
        let currentSize = window.frame.size
        let visibleFrame = screen.visibleFrame
        
        // Try to keep the same X/Y offset from the right and top edges, but
        // clamp so the window stays fully within the screen.
        let x = min(visibleFrame.maxX - currentSize.width - 40,
                    max(visibleFrame.minX, visibleFrame.maxX - currentSize.width - 40))
        let y = min(visibleFrame.maxY - currentSize.height - 60,
                    max(visibleFrame.minY, visibleFrame.maxY - currentSize.height - 60))
        
        window.setFrame(NSRect(x: x, y: y, width: currentSize.width, height: currentSize.height),
                        display: true, animate: false)
    }
    
    func showSettings() {
        AppAnalytics.trackEvent(.showSettings)
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 500, height: 600),
                styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                backing: .buffered, defer: false)
            window.title = "\(L("Sidey")) - \(L("Settings"))"
            window.isReleasedWhenClosed = false
            window.backgroundColor = .windowBackgroundColor
            
            if !window.setFrameUsingName("SettingsWindow") {
                window.center()
            }
            window.setFrameAutosaveName("SettingsWindow")
            
            let settingsView = SettingsView()
            window.contentView = NSHostingView(rootView: settingsView)
            self.settingsWindow = window
        }
        
        if let window = settingsWindow {
            window.collectionBehavior.insert(.moveToActiveSpace)
            NSApplication.shared.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                window.collectionBehavior.remove(.moveToActiveSpace)
            }
            updateDockIconVisibility()
        }
    }
    
    private func updateDockIconVisibility() {
        let showDockIcon = UserDefaults.standard.bool(forKey: "showDockIcon")
        if showDockIcon {
            NSApplication.shared.setActivationPolicy(.regular)
            return
        }
        
        // Only force show Dock icon when the Settings window is visible
        let isSettingsVisible = settingsWindow?.isVisible ?? false
        
        let currentPolicy = NSApplication.shared.activationPolicy()
        if isSettingsVisible {
            if currentPolicy != .regular {
                NSApplication.shared.setActivationPolicy(.regular)
            }
        } else {
            if currentPolicy != .accessory {
                NSApplication.shared.setActivationPolicy(.accessory)
            }
        }
    }
    
    func applicationDidBecomeActive(_ notification: Notification) {
        if launchReady {
            let visible = NSApplication.shared.windows.filter { $0.isVisible && $0.className != "NSMenuWindow" }
            #if APPSTORE
            if usesRegularAssistantWindow && visible.isEmpty {
                showAssistant()
            }
            #else
            if usesRegularAssistantWindow && visible.isEmpty && PermissionManager.shared.checkAccessibilityStatus() {
                showAssistant()
            }
            #endif
            updateDockIconVisibility()
        }
    }
    
    func applicationDidResignActive(_ notification: Notification) {
        updateDockIconVisibility()
    }
    
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        AppAnalytics.trackEvent(.appReopened)
        showAssistantWithCurrentSelection()
        return true
    }
    
    private func showQuickPanel(for bundleID: String, on screen: NSScreen?, placement: QuickAssistantPanel.Placement) {
        SelectionManager.shared.cancelCapture()
        assistantWindow?.orderOut(nil)

        let panel: QuickAssistantPanel
        if let existingPanel = quickPanels[bundleID] {
            panel = existingPanel
        } else {
            let newPanel = QuickAssistantPanel(
                contentRect: NSRect(origin: .zero, size: QuickAssistantPanel.initialSize),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            newPanel.isReleasedWhenClosed = false
            newPanel.isFloatingPanel = true
            newPanel.becomesKeyOnlyIfNeeded = false
            newPanel.isMovable = true
            newPanel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
            newPanel.hidesOnDeactivate = false
            newPanel.level = .floating
            newPanel.isOpaque = false
            newPanel.backgroundColor = .clear
            newPanel.hasShadow = true
            let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
            let url = app?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            let context = ContextDetector.AppContext(
                bundleID: bundleID,
                appName: app?.localizedName ?? url?.deletingPathExtension().lastPathComponent ?? bundleID,
                appIcon: app?.icon ?? url.map { NSWorkspace.shared.icon(forFile: $0.path) }
            )
            let contentView = NSHostingView(rootView: AssistantWindow(quickApp: context, panel: newPanel))
            contentView.sizingOptions = []
            contentView.wantsLayer = true
            contentView.layer?.cornerCurve = .continuous
            contentView.layer?.cornerRadius = 26
            contentView.layer?.masksToBounds = true
            newPanel.contentView = contentView
            // AppKit can resize the hosting window around its top edge after SwiftUI layout.
            NotificationCenter.default.addObserver(
                forName: NSWindow.didResizeNotification, object: newPanel, queue: .main
            ) { [weak newPanel] _ in
                DispatchQueue.main.async { newPanel?.constrainAfterResize() }
            }
            quickPanels[bundleID] = newPanel
            panel = newPanel
        }

        var menuButton: NSRect?
        if placement == .menuBar, let button = statusItem?.button, let window = button.window {
            menuButton = window.convertToScreen(button.convert(button.bounds, to: nil))
        }
        if !panel.isVisible || !panel.isOnActiveSpace || placement == .cursor {
            panel.place(on: screen, placement: placement, menuButton: menuButton)
            if let bounds = screen?.visibleFrame {
                panel.avoidCovering(quickPanels.values.filter { $0 !== panel && $0.isVisible && $0.isOnActiveSpace },
                                    within: bounds)
            }
        }
        // Take keyboard focus without waiting for the source application to deactivate.
        panel.fit(height: panel.frame.height)
        panel.makeKeyAndOrderFront(nil)
        NotificationCenter.default.post(name: .quickPanelOpened, object: panel)
        DispatchQueue.main.async { [weak self, weak panel] in
            guard let self, let panel, panel.isKeyWindow else { return }
            self.focusAssistantInput(in: panel)
        }
    }
}

struct HotKeyFormatter {
    static func currentHotkeyString() -> String {
        let keyCode = UserDefaults.standard.integer(forKey: "hotKeyKeyCode")
        let modifiers = UserDefaults.standard.integer(forKey: "hotKeyModifiers")
        if keyCode == 0 { return "" }
        
        var parts: [String] = []
        if (modifiers & 256) != 0 { parts.append("⌘") }
        if (modifiers & 2048) != 0 { parts.append("⌥") }
        if (modifiers & 4096) != 0 { parts.append("⌃") }
        if (modifiers & 512) != 0 { parts.append("⇧") }
        
        let keyStr: String
        switch keyCode {
        case 50: keyStr = "·"
        case 49: keyStr = "Space"
        case 36: keyStr = "Enter"
        case 48: keyStr = "Tab"
        case 123: keyStr = "←"
        case 124: keyStr = "→"
        case 125: keyStr = "↓"
        case 126: keyStr = "↑"
        case 0...50:
            let map: [Int: String] = [0:"A", 1:"S", 2:"D", 3:"F", 4:"H", 5:"G", 6:"Z", 7:"X", 8:"C", 9:"V", 11:"B", 12:"Q", 13:"W", 14:"E", 15:"R", 16:"Y", 17:"T", 18:"1", 19:"2", 20:"3", 21:"4", 22:"6", 23:"5", 25:"9", 26:"7", 28:"8", 29:"0", 31:"O", 32:"U", 34:"I", 35:"P", 37:"L", 38:"J", 40:"K", 45:"N", 46:"M"]
            keyStr = map[keyCode] ?? "K(\(keyCode))"
        default: keyStr = "K(\(keyCode))"
        }
        parts.append(keyStr)
        return parts.joined(separator: " + ")
    }
}

extension AppDelegate: NSMenuDelegate {
    
    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        let menu = NSMenu()
        menu.delegate = self
        statusMenu = menu
        
        if let button = statusItem?.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            updateStatusItemIcon()
        }
        
        NotificationCenter.default.addObserver(self, selector: #selector(userDefaultsDidChange), name: UserDefaults.didChangeNotification, object: nil)
    }
    
    @objc private func userDefaultsDidChange() {
        updateStatusItemIcon()
        applyAssistantWindowTypePreference()
    }
    
    private func updateStatusItemIcon() {
        let iconName = UserDefaults.standard.string(forKey: "menuBarIcon") ?? "brain"
        if iconName == "none" {
            statusItem?.isVisible = false
        } else {
            statusItem?.isVisible = true
            let symbolName = iconName.isEmpty ? "brain" : iconName
            let localizedAppName = L("Sidey")
            if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: localizedAppName) {
                let config = NSImage.SymbolConfiguration(scale: .medium)
                statusItem?.button?.image = image.withSymbolConfiguration(config)
            } else if let fallback = NSImage(systemSymbolName: "brain", accessibilityDescription: localizedAppName) {
                let config = NSImage.SymbolConfiguration(scale: .medium)
                statusItem?.button?.image = fallback.withSymbolConfiguration(config)
            }
        }
    }
    

    private func hidePanelsWithoutResponse(except target: NSWindow?) {
        // The status button toggles its own panel on mouse-up.
        let statusClick = target != nil && target === statusItem?.button?.window
        var owner = statusClick ? quickPanels[contextDetector.currentBundleID] : target
        while let window = owner, !(window is QuickAssistantPanel) {
            owner = window.sheetParent ?? window.parent
        }
        for panel in quickPanels.values where panel.isVisible && !panel.hasResponse && panel !== owner {
            panel.orderOut(nil)
        }
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApplication.shared.currentEvent
        let isRightClick = event?.type == .rightMouseUp || (event?.modifierFlags.contains(.control) == true)
        
        // Ignore clicks queued before the previous menu action finished.
        if !isRightClick, let event, event.type == .leftMouseUp {
            guard event.timestamp > lastMenuActionTime else { return }
        }
        defer { lastMenuActionTime = ProcessInfo.processInfo.systemUptime }

        if isRightClick {
            if let panel = quickPanels[contextDetector.currentBundleID], !panel.hasResponse { panel.orderOut(nil) }
            AppAnalytics.trackEvent(.menubarContextMenuOpened)
            if let menu = statusMenu {
                statusItem?.popUpMenu(menu)
            }
        } else if !usesRegularAssistantWindow, let panel = quickPanels[contextDetector.currentBundleID],
                  panel.isVisible, panel.isKeyWindow {
            AppAnalytics.trackEvent(.assistantMenubarClosed)
            closeQuickAssistantPanel(panel, returnFocus: true)
        } else {
            showAssistantWithCurrentSelection(placement: .menuBar)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        
        let bundleID = ContextDetector.shared.currentBundleID
        let appName = ContextDetector.shared.currentAppName
        let prompts = PromptStore.shared.getPrompts(for: bundleID)

        let hotKeyString = HotKeyFormatter.currentHotkeyString()
        let showItem = NSMenuItem(title: "\(L("Show Assistant")) (\(hotKeyString))", action: #selector(showAssistantAction), keyEquivalent: "")
        showItem.target = self
        menu.addItem(showItem)
        menu.addItem(NSMenuItem.separator())
        
        if !prompts.isEmpty {
            let headerItem = NSMenuItem(title: String(format: L("Assistants for %@:"), appName), action: nil, keyEquivalent: "")
            headerItem.isEnabled = false
            menu.addItem(headerItem)
            
            for prompt in prompts {
                let item = NSMenuItem(title: "  " + prompt.name, action: #selector(directSendAction(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = ["bundleID": bundleID, "promptID": prompt.id]
                menu.addItem(item)
            }
            menu.addItem(NSMenuItem.separator())
        }
        
        let settingsItem = NSMenuItem(title: L("Settings..."), action: #selector(showSettingsAction), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(settingsItem)
        
        #if !APPSTORE
        let updateItem = NSMenuItem(title: L("Check for Updates..."), action: #selector(checkForUpdatesAction), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)
        #endif
        
        menu.addItem(NSMenuItem.separator())
        
        let quitItem = NSMenuItem(title: L("Quit Sidey"), action: #selector(quitAction), keyEquivalent: "")
        quitItem.target = self
        menu.addItem(quitItem)
    }
    
    func menuDidClose(_ menu: NSMenu) {
        // No-op
    }
    
    @objc private func directSendAction(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? [String: String],
              let bundleID = info["bundleID"],
              let promptID = info["promptID"] else { return }
        
        AppAnalytics.trackEvent(.menubarDirectAssistant)
        showAssistantWithCurrentSelection(placement: .menuBar)
        NotificationCenter.default.post(name: Notification.Name("SideyDirectSend"), object: nil, userInfo: ["bundleID": bundleID, "promptID": promptID])
    }
    
    @objc private func showAssistantAction() {
        showAssistantWithCurrentSelection(placement: .menuBar)
    }
    
    @objc private func showSettingsAction() {
        showSettings()
    }
    
    @objc private func toggleAssistantWindowTypeAction() {
        toggleAssistantWindowType()
    }
    
    #if !APPSTORE
    @objc private func checkForUpdatesAction() {
        AppAnalytics.trackEvent(.checkForUpdates)
        updaterViewModel.checkForUpdates()
    }
    #endif
    
    @objc private func quitAction() {
        AppAnalytics.trackEvent(.quit)
        NSApplication.shared.terminate(nil)
    }
}
