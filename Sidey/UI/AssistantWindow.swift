import SwiftUI
import AppKit

struct MessageExchange: Equatable, Identifiable, Codable {
    let id: UUID
    var userMessage: String
    var aiResponse: String
    var isExpanded: Bool = false
}

struct SessionState: Equatable, Codable {
    var exchanges: [MessageExchange]
    var lastScrollID: String?
    var attachments: [Attachment]?
}

enum AttachmentType: String, Codable {
    case clipboard
    case selection
    
    var icon: String {
        switch self {
        case .clipboard: return "doc.on.clipboard"
        case .selection: return "selection.pin.in.out"
        }
    }
    
    var labelKey: String {
        switch self {
        case .clipboard: return "Clipboard"
        case .selection: return "Selection"
        }
    }
}


struct Attachment: Identifiable, Equatable, Codable {
    var id: UUID = UUID()
    let type: AttachmentType
    var content: String
    var isSelected: Bool = true
    var isLoading: Bool = false
    
    static func == (lhs: Attachment, rhs: Attachment) -> Bool {
        lhs.id == rhs.id && lhs.content == rhs.content && lhs.isSelected == rhs.isSelected && lhs.isLoading == rhs.isLoading
    }
}

struct AssistantWindow: View {
    private let quickApp: ContextDetector.AppContext?
    private var quickPanel: Bool { quickApp != nil }
    
    @ObservedObject private var contextDetector = ContextDetector.shared
    @ObservedObject private var promptStore = PromptStore.shared
    @ObservedObject private var historyStore = HistoryStore.shared
    @ObservedObject private var dockingManager = DockingManager.shared
    #if !APPSTORE
    @ObservedObject private var permissionManager = PermissionManager.shared
    #endif
    @StateObject private var llmClient = LLMClient()
    @Environment(\.openWindow) private var openWindow
    
    @AppStorage("alwaysOnTop") private var alwaysOnTop = true
    @AppStorage("settingsSelectedTab") private var settingsSelectedTab = "prompts"
    @AppStorage("windowOpacity") private var windowOpacity: Double = 1.0
    @AppStorage("sendBehavior") private var sendBehavior = "return"
    @AppStorage("appLanguage") private var appLanguage = "system"
    @AppStorage("assistantWindowType") private var assistantWindowType = "menuBarPopover"
    @AppStorage("hasDismissedPopClipTip") private var hasDismissedPopClipTip = false
    #if !APPSTORE
    @AppStorage("hasDismissedAccessibilityTip") private var hasDismissedAccessibilityTip = false
    #endif
    @AppStorage("hasDismissedTabSwitchTip") private var hasDismissedTabSwitchTip = false
    @AppStorage("inputAreaHeight") private var inputAreaHeight: Double = 60
    
    @State private var dragStartHeight: Double? = nil
    @State private var liveInputAreaHeight: Double? = nil
    @State private var regularWindow: NSWindow?
    private weak var panel: QuickAssistantPanel?
    private var window: NSWindow? { panel ?? regularWindow }
    @State private var isPopClipInstalled = PopClipIntegration.isPopClipInstalled
    @State private var isPopClipExtensionInstalled = PopClipIntegration.isExtensionInstalled
    
    @State private var selectedPrompt: Prompt?
    @State private var userInput: String = ""
    @State private var currentExchanges: [MessageExchange] = []
    @State private var copied: Bool = false
    @State private var promptStates: [String: SessionState] = [:] // key -> SessionState
    @State private var lastPromptIDPerApp: [String: String] = [:] // bundleID -> promptID
    @State private var currentSessionKey: String = ""
    @State private var unreadSessions: Set<String> = []
    @State private var textToInsert: String? = nil
    @State private var attachments: [Attachment] = []
    @State private var inputWasFilledFromSelection = false
    @State private var lastFinishedExchangeID: UUID? = nil
    @State private var lastSentMessage: String = ""
    
    // Auto Creator
    @State private var appsToAutoCreate: [(bundleID: String, name: String)] = []
    
    struct AutoCreateContext: Identifiable {
        let id = UUID()
        let apps: [(bundleID: String, name: String)]
    }
    @State private var autoCreateContext: AutoCreateContext?
    @State private var previewedAttachment: Attachment?
    @State private var showTabSwitchTooltip = false
    
    init(quickApp: ContextDetector.AppContext? = nil, panel: QuickAssistantPanel? = nil) {
        self.quickApp = quickApp
        self.panel = panel
    }

    @State private var highlightedID: String?

    private var displayedApp: ContextDetector.AppContext {
        if let quickApp { return quickApp }
        return liveApp
    }

    private var liveApp: ContextDetector.AppContext {
        ContextDetector.AppContext(bundleID: contextDetector.currentBundleID,
                                   appName: contextDetector.currentAppName,
                                   appIcon: contextDetector.currentAppIcon)
    }

    private func stepHighlight(_ delta: Int) {
        let prompts = promptStore.getPrompts(for: displayedApp.bundleID)
        guard !prompts.isEmpty else { return }
        let index = prompts.firstIndex { $0.id == highlightedID } ?? 0
        highlightedID = prompts[(index + delta + prompts.count) % prompts.count].id
    }

    @State private var historyPreview: Interaction?
    @State private var dismissedAnswers: [String: UUID] = [:]

    private var quickResponse: MessageExchange? {
        if let item = historyPreview {
            return MessageExchange(id: item.id, userMessage: item.userMessage, aiResponse: item.aiResponse, isExpanded: expandedPreviewID == item.id)
        }
        guard let last = currentExchanges.last, dismissedAnswers[currentSessionKey] != last.id else { return nil }
        return last
    }

    private func handleQuickEscape() {
        if let exchange = currentExchanges.last, llmClient.loadingStates[currentSessionKey] == true {
            stopQuickResponse(exchange)
        } else if quickResponse != nil {
            historyPreview = nil
            dismissedAnswers[currentSessionKey] = currentExchanges.last?.id
            (window as? QuickAssistantPanel)?.hasResponse = false
            if let window { AppDelegate.shared.focusAssistantInput(in: window) }
        } else {
            if let panel = window as? QuickAssistantPanel { panel.performClose(nil) }
        }
    }

    private func historyPrompt(for item: Interaction) -> Prompt? {
        let prompts = promptStore.getPrompts(for: item.appBundleID)
        if let id = item.promptID, let match = prompts.first(where: { $0.id == id }) {
            return match
        }
        // Older history records only stored the assistant name and system text.
        let matches = prompts.filter { $0.name == item.promptName }
        return matches.first { item.systemPrompt == $0.system || item.systemPrompt.hasPrefix($0.system + "\n\n") } ?? matches.first
    }

    private func previewHistory(_ item: Interaction) {
        historyPreview = item
        highlightedID = historyPrompt(for: item)?.id ?? selectedPrompt?.id ?? promptStore.getPrompts(for: item.appBundleID).first?.id
        unreadSessions = unreadSessions.filter { promptStates[$0]?.exchanges.last?.id != item.id }
    }

    private func openPendingHistory() {
        guard let quickApp, let id = AppDelegate.shared.consumePendingHistoryID(for: quickApp.bundleID),
              let item = historyStore.interactions.first(where: { $0.id == id && $0.appBundleID == quickApp.bundleID }) else { return }
        previewHistory(item)
    }

    @State private var showingHistory = false

    private var historyMenu: some View {
        Button {
            showingHistory.toggle()
            if showingHistory { AppAnalytics.trackEvent(.historyOpened) }
        } label: {
            Image(systemName: "clock.arrow.circlepath")
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
                .accessibilityLabel(L("Recent History"))
        }
        .buttonStyle(.plain)
        .help(L("Recent History"))
        .overlay(alignment: .topTrailing) {
            if quickPanel && !unreadSessions.isEmpty {
                Circle().fill(Color.green).frame(width: 7, height: 7).allowsHitTesting(false)
            }
        }
        .popover(isPresented: $showingHistory, arrowEdge: .bottom) {
            ResponseHistoryList(app: displayedApp) { item in
                AppAnalytics.trackEvent(.historyItemOpened)
                showingHistory = false
                if quickPanel {
                    previewHistory(item)
                } else {
                    if let prompt = historyPrompt(for: item) {
                        switchTo(bundleID: item.appBundleID, prompt: prompt)
                    }
                    let exchange = MessageExchange(id: item.id, userMessage: item.userMessage, aiResponse: item.aiResponse)
                    currentExchanges = [exchange]
                    promptStates[currentSessionKey] = SessionState(exchanges: [exchange])
                    userInput = ""
                    inputWasFilledFromSelection = false
                }
            }
        }
    }

    private func removeHistory(_ ids: Set<UUID>) {
        if let preview = historyPreview, ids.contains(preview.id) { historyPreview = nil }
        currentExchanges.removeAll { ids.contains($0.id) }
        for key in promptStates.keys {
            if let last = promptStates[key]?.exchanges.last, ids.contains(last.id) {
                unreadSessions.remove(key)
            }
            promptStates[key]?.exchanges.removeAll { ids.contains($0.id) }
        }
        dismissedAnswers = dismissedAnswers.filter { !ids.contains($0.value) }
    }

    @State private var availableHeight: CGFloat = NSScreen.main?.visibleFrame.height ?? 800

    @State private var clipboardPreview: String?
    @State private var previewChangeCount: Int?
    @State private var clearedClipboardVersion: Int?

    private func refreshClipboardPreview() {
        let board = NSPasteboard.general
        guard previewChangeCount != board.changeCount else { return }
        previewChangeCount = board.changeCount
        clipboardPreview = nil
        guard clearedClipboardVersion != board.changeCount else { return }
        guard userInput.isEmpty,
              board.availableType(from: [NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"),
                                         NSPasteboard.PasteboardType("org.nspasteboard.TransientType")]) == nil,
              let text = board.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        clipboardPreview = text
    }

    private var quickContent: some View {
        let prompts = promptStore.getPrompts(for: displayedApp.bundleID)
        let hasPreview = quickResponse == nil && userInput.isEmpty && clipboardPreview != nil
        let clearTitle = hasPreview ? L("Clear Clipboard Preview") : L("Clear Input")
        let highlighted = prompts.first { $0.id == highlightedID } ?? prompts.first
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                ZStack(alignment: .leading) {
                    MacTextEditor(text: $userInput, textToInsert: $textToInsert, sendBehavior: "return",
                                  onSend: { if let highlighted { quickSend(highlighted) } },
                                  onTab: { stepHighlight(1) }, onBacktab: { stepHighlight(-1) },
                                  maximumLines: 5)
                        .frame(maxWidth: .infinity)
                        .padding(.trailing, userInput.isEmpty && !hasPreview ? 0 : 26)
                    if hasPreview, let clipboardPreview {
                        Label {
                            Text(verbatim: String(clipboardPreview.prefix(160)).replacingOccurrences(of: "\n", with: " "))
                                .lineLimit(1)
                        } icon: {
                            Image(systemName: "doc.on.clipboard").accessibilityLabel(L("Clipboard"))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.leading, 5)
                        .padding(.trailing, 26)
                        .allowsHitTesting(false)
                    } else if userInput.isEmpty {
                        Text(L(quickResponse == nil ? "Enter text" : "Ask a follow-up"))
                            .lineLimit(1)
                            .foregroundStyle(.tertiary)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if !userInput.isEmpty || hasPreview {
                        Button {
                            SelectionManager.shared.cancelCapture()
                            clipboardPreview = nil
                            previewChangeCount = NSPasteboard.general.changeCount
                            if let window {
                                AppDelegate.shared.focusAssistantInput(in: window)
                                (window.firstResponder as? NSTextView)?.unmarkText()
                            }
                            userInput = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .frame(width: 20, height: 20)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(clearTitle)
                        .help(clearTitle)
                    }
                }
                .padding(8)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.22)))

                historyMenu
                    .frame(height: 36)
            }

            HStack(spacing: 8) {
                Menu {
                    appSwitchItems
                } label: {
                    HStack(spacing: 5) {
                        if let icon = displayedApp.appIcon {
                            Image(nsImage: icon).resizable().scaledToFit().frame(width: 18, height: 18)
                        } else {
                            Image(systemName: "app.fill")
                        }
                        Text(displayedApp.appName.isEmpty ? L("No App") : displayedApp.appName)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Image(systemName: "chevron.down").font(.caption2).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(maxWidth: 128, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
                .help(displayedApp.appName.isEmpty ? L("Recent Apps") : displayedApp.appName)
                Divider().frame(height: 18)
                if prompts.isEmpty {
                    Text(L("No prompts available for this app. Please check prompts.json or select an app with configured prompts."))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Array(prompts.enumerated()), id: \.element.id) { index, prompt in
                                    quickButton(prompt, index: index).id(prompt.id)
                                }
                            }
                        }
                        .frame(height: 32)
                        .onAppear { if let highlightedID { proxy.scrollTo(highlightedID) } }
                        .onChangeCompatible(of: highlightedID) { id in
                            if let id { proxy.scrollTo(id) }
                        }
                    }
                }
            }

            if let exchange = quickResponse {
                if let item = historyPreview {
                    HStack {
                        Text(verbatim: "\(item.appName) · \(item.promptName)")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        Button { historyPreview = nil; highlightedID = selectedPrompt?.id } label: {
                            Label(L("Close History Preview"), systemImage: "xmark")
                        }
                        .labelStyle(.iconOnly).buttonStyle(.borderless)
                        .help(L("Close History Preview"))
                    }
                }
                responseTranscript
                    .layoutPriority(-1)

                responseActions(exchange)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 6)
                    .frame(height: 24)
            }
        }
        .padding(QuickAssistantPanel.contentInset)
        .frame(width: QuickAssistantPanel.initialSize.width)
        .frame(maxHeight: QuickAssistantPanel.heightLimit(for: availableHeight))
        .fixedSize(horizontal: false, vertical: true)
        .background(GeometryReader { geometry in
            Color.clear.preference(key: PanelHeight.self, value: geometry.size.height)
        })
        .onPreferenceChange(PanelHeight.self) { height in
            DispatchQueue.main.async { (window as? QuickAssistantPanel)?.fit(height: height) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeScreenNotification)) { event in
            guard let panel = event.object as? QuickAssistantPanel, panel === window else { return }
            fitQuickPanelToScreen(panel)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            guard let panel = window as? QuickAssistantPanel, panel.isVisible else { return }
            fitQuickPanelToScreen(panel)
        }
        .onReceive(NotificationCenter.default.publisher(for: .quickPanelEscape)) { event in
            guard let panel = event.object as? QuickAssistantPanel, panel === window else { return }
            handleQuickEscape()
        }
        .onChangeCompatible(of: quickResponse?.id) { id in
            (window as? QuickAssistantPanel)?.hasResponse = id != nil
        }
        .onChangeCompatible(of: contextDetector.lastPasteboardChangeCount) { _ in
            if window?.isKeyWindow == true { refreshClipboardPreview() }
        }
        .onChangeCompatible(of: userInput) { value in
            (window as? QuickAssistantPanel)?.hasDraft = !value.isEmpty
            if !value.isEmpty {
                clipboardPreview = nil
                if window?.isKeyWindow == true { SelectionManager.shared.cancelCapture() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .quickPanelOpened)) { event in
            guard let panel = event.object as? QuickAssistantPanel, panel === window else { return }
            if let screen = panel.screen {
                availableHeight = screen.visibleFrame.height
            }
            let bundle = displayedApp.bundleID
            let prompt = bestPrompt(for: bundle)
            if currentSessionKey != "\(bundle)|\(prompt?.id ?? "")" {
                switchTo(bundleID: bundle, prompt: prompt)
            }
            highlightedID = historyPreview.flatMap { historyPrompt(for: $0)?.id }
                ?? (currentExchanges.isEmpty ? promptStore.getPrompts(for: bundle).first?.id : prompt?.id)
            openPendingHistory()
            if historyPreview == nil { unreadSessions.remove(currentSessionKey) }
            consumePendingSelectedTextIfNeeded()
            previewChangeCount = nil
            refreshClipboardPreview()
        }
    }

    private func fitQuickPanelToScreen(_ panel: QuickAssistantPanel) {
        guard let screen = panel.screen else { return }
        availableHeight = screen.visibleFrame.height
        panel.fit(height: panel.frame.height)
    }

    private struct PanelHeight: PreferenceKey {
        static let defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
    }

    @ViewBuilder
    private func quickButton(_ prompt: Prompt, index: Int) -> some View {
        let active = highlightedID == prompt.id
        let digit = index < 10 ? String((index + 1) % 10) : nil
        let button = Button { quickSend(prompt) } label: {
            HStack(spacing: 7) {
                Text(prompt.name).lineLimit(1).frame(maxWidth: 160)
                if let digit {
                    Text(verbatim: "⌘" + digit).font(.caption2).opacity(0.78)
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 30)
            .foregroundColor(active ? .white : .primary)
            .background(active ? Color.accentColor : Color.secondary.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(prompt.system)
        .accessibilityAddTraits(active ? .isSelected : [])
        if let digit {
            button.keyboardShortcut(KeyEquivalent(Character(digit)), modifiers: .command)
        } else {
            button
        }
    }

    private func quickSend(_ prompt: Prompt) {
        let source = userInput.isEmpty && quickResponse == nil ? (clipboardPreview ?? "") : userInput
        let message = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else {
            highlightedID = prompt.id
            if let panel { AppDelegate.shared.focusAssistantInput(in: panel) }
            return
        }
        let bundle = displayedApp.bundleID
        guard llmClient.loadingStates["\(bundle)|\(prompt.id)"] != true else { return }
        AppAnalytics.trackEvent(.quickAssistantSent)
        AppAnalytics.trackEvent(userInput.isEmpty ? .quickClipboardUsed : .quickInputUsed)
        SelectionManager.shared.cancelCapture()
        if userInput.isEmpty { userInput = source }
        if selectedPrompt?.id != prompt.id { switchTo(bundleID: bundle, prompt: prompt) }
        highlightedID = prompt.id
        if let preview = historyPreview {
            if let index = currentExchanges.firstIndex(where: { $0.id == preview.id }) {
                currentExchanges = Array(currentExchanges.prefix(through: index))
            } else {
                currentExchanges = [MessageExchange(id: preview.id, userMessage: preview.userMessage, aiResponse: preview.aiResponse)]
            }
        } else if dismissedAnswers[currentSessionKey] != nil {
            currentExchanges.removeAll()
        }
        dismissedAnswers[currentSessionKey] = nil
        clipboardPreview = nil
        performSend(messageToSend: message, prompt: prompt, submittedInput: source)
    }

    private var regularContent: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 10) {
                if isPopClipInstalled && !isPopClipExtensionInstalled && !hasDismissedPopClipTip {
                    popClipTip
                }
                #if !APPSTORE
                if !isPopClipInstalled && !permissionManager.isAccessibilityGranted && !hasDismissedAccessibilityTip {
                    discoveryTip
                }
                #endif
                appContextHeader
                promptList
                    .popover(isPresented: $showTabSwitchTooltip, attachmentAnchor: .point(.leading), arrowEdge: .leading) {
                        tabSwitchTooltip
                            .onDisappear {
                                hasDismissedTabSwitchTip = true
                            }
                    }
                inputArea
                
                Capsule()
                    .fill(Color.secondary.opacity(0.3))
                    .frame(width: 20, height: 2)
                    .padding(.vertical, 2)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle()) // Make the whole width hoverable
                    .onHover { isHovering in
                        if isHovering {
                            NSCursor.resizeUpDown.push()
                        } else {
                            NSCursor.pop()
                        }
                    }
                    .gesture(
                        DragGesture(coordinateSpace: .global)
                            .onChanged { value in
                                if dragStartHeight == nil {
                                    dragStartHeight = inputAreaHeight
                                }
                                if let start = dragStartHeight {
                                    let maxH = max(100.0, (window?.frame.height ?? 520.0) - 200.0)
                                    liveInputAreaHeight = max(30, min(start + value.translation.height, maxH))
                                }
                            }
                            .onEnded { _ in
                                if let live = liveInputAreaHeight {
                                    inputAreaHeight = live
                                }
                                liveInputAreaHeight = nil
                                dragStartHeight = nil
                            }
                    )
                
                responseArea
            }
            .padding()

        }
        .frame(minWidth: 300, idealWidth: 300, minHeight: 520, idealHeight: 520)
    }

    var body: some View {
        let currentLocale = appLanguage == "system" ? Locale.current : Locale(identifier: appLanguage)
        Group {
            if quickPanel { quickContent } else { regularContent }
        }
        .environment(\.locale, currentLocale)
        .id(appLanguage)
        .background(Color(NSColor.windowBackgroundColor))
        .background {
            if !quickPanel { WindowAccessor(window: $regularWindow) }
        }

        .onReceive(historyStore.removed, perform: removeHistory)
        .onChangeCompatible(of: alwaysOnTop) { newValue in
            window?.level = quickPanel || newValue ? .floating : .normal
        }
        .onChangeCompatible(of: windowOpacity) { newValue in
            window?.alphaValue = CGFloat(newValue)
        }
        .onChangeCompatible(of: window) { newWindow in
            if let w = newWindow {
                w.level = quickPanel || alwaysOnTop ? .floating : .normal
                w.alphaValue = CGFloat(windowOpacity)
            }
        }
        // Automatically select the first available prompt on context change
        .onChangeCompatible(of: contextDetector.currentBundleID) { newValue in
            guard !quickPanel else { return }
            let targetPrompt = bestPrompt(for: newValue)
            switchTo(bundleID: newValue, prompt: targetPrompt)
        }
        .onChangeCompatible(of: promptStore.allPrompts) { _ in
            syncSelectedPromptWithStore()
            if quickPanel { highlightedID = historyPreview.flatMap { historyPrompt(for: $0)?.id } ?? selectedPrompt?.id }
        }
        .onAppear {
            panel?.alphaValue = CGFloat(windowOpacity)
            panel?.hasDraft = !userInput.isEmpty
            contextDetector.refresh()
            let bundle = displayedApp.bundleID
            switchTo(bundleID: bundle, prompt: bestPrompt(for: bundle))
            refreshContext()
            
            DispatchQueue.main.async {
                if quickPanel && window?.isVisible == true { refreshClipboardPreview() }
                openPendingHistory()
                consumePendingAssistantSwitchIfNeeded(source: "onAppear")
                consumePendingSelectedTextIfNeeded()
            }
            
            if !quickPanel && !hasDismissedTabSwitchTip {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                        showTabSwitchTooltip = true
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isPopClipInstalled = PopClipIntegration.isPopClipInstalled
            isPopClipExtensionInstalled = PopClipIntegration.isExtensionInstalled
            contextDetector.refresh()
            
            guard !quickPanel else { return }
            let availablePrompts = promptStore.getPrompts(for: contextDetector.currentBundleID)
            if selectedPrompt == nil || !availablePrompts.contains(where: { $0.id == selectedPrompt?.id }) {
                let targetPrompt = bestPrompt(for: contextDetector.currentBundleID)
                switchTo(bundleID: contextDetector.currentBundleID, prompt: targetPrompt)
            }
            
            refreshContext()
            DispatchQueue.main.async {
                consumePendingSelectedTextIfNeeded()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: PopClipIntegration.installStateDidChangeNotification)) { _ in
            isPopClipInstalled = PopClipIntegration.isPopClipInstalled
            isPopClipExtensionInstalled = PopClipIntegration.isExtensionInstalled
        }
        #if !APPSTORE
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("SideySendSelectionToAssistant"))) { notification in
            guard !quickPanel else { return }
            if let selection = notification.object as? String {
                AppDelegate.shared.queueSelectedTextForAssistant(selection)
                AppDelegate.shared.showAssistant(placement: .cursor)
                DispatchQueue.main.async {
                    consumePendingSelectedTextIfNeeded()
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    NotificationCenter.default.post(name: Notification.Name("SideyPendingSelectionAvailable"), object: nil)
                }
            }
        }
        #endif
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("SideyPendingSelectionAvailable"))) { _ in
            consumePendingSelectedTextIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("CXAISwitchSession"))) { notification in
            if let userInfo = notification.userInfo,
               let targetBundleID = userInfo["bundleID"] as? String,
               let targetPromptID = userInfo["promptID"] as? String,
               acceptsSession(for: targetBundleID) {
                handleAssistantSwitch(bundleID: targetBundleID, promptID: targetPromptID, source: "notification")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("SideyRefreshContext"))) { _ in
            refreshContext()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("SideyDirectSend"))) { notification in
            if let userInfo = notification.userInfo,
               let targetBundleID = userInfo["bundleID"] as? String,
               let targetPromptID = userInfo["promptID"] as? String,
               acceptsSession(for: targetBundleID) {
                
                let availablePrompts = promptStore.getPrompts(for: targetBundleID)
                if let prompt = availablePrompts.first(where: { $0.id == targetPromptID }) {
                    AppAnalytics.trackEvent(.directAssistantSelected)
                    if quickPanel {
                        switchTo(bundleID: targetBundleID, prompt: prompt)
                        return
                    }
                    contextDetector.currentBundleID = targetBundleID
                    if let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == targetBundleID }) {
                        contextDetector.currentAppName = app.localizedName ?? targetBundleID
                        if let url = app.bundleURL {
                            contextDetector.currentAppIcon = NSWorkspace.shared.icon(forFile: url.path)
                        } else {
                            contextDetector.currentAppIcon = nil
                        }
                    }
                    
                    switchTo(bundleID: targetBundleID, prompt: prompt)
                    
                    // Refresh context but don't auto-send
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        refreshContext(force: true)
                    }
                }
            }
        }
        .sheet(item: $autoCreateContext) { context in
            AutoCreatePromptsSheet(initialApps: context.apps) { newPrompts in
                for prompt in newPrompts {
                    promptStore.allPrompts.append(prompt)
                }
                if promptStore.savePrompts() { AppAnalytics.trackEvent(.addAssistantBulk) }
                else { AppAnalytics.trackEvent(.assistantSaveFailed) }

                // Switch to the first newly added prompt
                if let first = newPrompts.first {
                    switchTo(bundleID: contextDetector.currentBundleID, prompt: first)
                }
            }
        }
    }
    
    @ViewBuilder
    private var popClipTip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                popClipIcon
                    .padding(.top, 2)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Install PopClip Extension"))
                        .font(.subheadline)
                        .fontWeight(.bold)
                    Text(L("Install the plugin to send selected text from PopClip to Sidey and open the assistant instantly."))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            
            HStack {
                Spacer()
                Button(L("Not Now")) {
                    AppAnalytics.trackEvent(.popclipTipDismissed)
                    withAnimation {
                        hasDismissedPopClipTip = true
                    }
                }
                .controlSize(.small)
                Button(L("Install Plugin")) {
                    PopClipIntegration.installExtension()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(.blue)
            }
        }
        .padding(10)
        .background(Color.blue.opacity(0.1))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.blue.opacity(0.2), lineWidth: 1)
        )
        .padding(.horizontal, 2)
    }
    
    @ViewBuilder
    private var popClipIcon: some View {
        if let icon = PopClipIntegration.applicationIcon {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 20, height: 20)
        } else {
            Image(systemName: "wand.and.stars")
                .foregroundColor(.blue)
                .font(.system(size: 16))
        }
    }
    
    #if !APPSTORE
    @ViewBuilder
    private var discoveryTip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "cursorarrow.and.square.on.square.dashed")
                    .foregroundColor(.green)
                    .font(.system(size: 16))
                    .padding(.top, 2)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Enable Selection Support"))
                        .font(.subheadline)
                        .fontWeight(.bold)
                    Text(L("Get AI context by selecting text in any app."))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                
                Spacer()
                
                Button(action: {
                    withAnimation {
                        hasDismissedAccessibilityTip = true
                    }
                }) {
                    Image(systemName: "xmark")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            
            HStack {
                Spacer()
                Button(L("Enable Now")) {
                    AppAnalytics.trackEvent(.accessibilityPermissionRequested)
                    permissionManager.checkAccessibility(prompt: true)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(.green)
            }

        }
        .padding(10)
        .background(Color.green.opacity(0.1))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.green.opacity(0.2), lineWidth: 1)
        )
        .padding(.horizontal, 2)

    }
    #endif
    
    @ViewBuilder
    private var tabSwitchTooltip: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "arrow.left.arrow.right.square")
                    .foregroundColor(.accentColor)
                    .font(.system(size: 14))
                Text(L("Quick Switch Assistant"))
                    .font(.subheadline)
                    .fontWeight(.bold)
                Spacer()
                Button(action: {
                    showTabSwitchTooltip = false
                    hasDismissedTabSwitchTip = true
                }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            
            Text(L("You can use Tab or Shift+Tab to quickly switch between available assistants."))
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            
            HStack {
                Spacer()
                Button(L("Got it")) {
                    showTabSwitchTooltip = false
                    hasDismissedTabSwitchTip = true
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundColor(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.accentColor)
                .cornerRadius(4)
            }
        }
        .padding(12)
        .frame(width: 240)
    }
    
    // MARK: - Subviews
    
    @ViewBuilder
    private var appSwitchItems: some View {
        Text(L("Recent Apps"))
        let recent = filteredRecentApps
        if recent.isEmpty {
            Text(L("No Recent Apps"))
        } else {
            ForEach(recent) { appCtx in
                Button {
                    activateOrOpenApp(bundleID: appCtx.bundleID)
                } label: {
                    let suffix = hasUnreadFor(bundleID: appCtx.bundleID) ? L(" (New Answer)") : (hasLoadingFor(bundleID: appCtx.bundleID) ? L(" (Thinking...)") : "")
                    Text(appCtx.appName + suffix)
                }
            }
        }

        Divider()
        Text(L("Running Apps"))
        let running = filteredRunningApps
        if running.isEmpty {
            Text(L("No Running Apps"))
        } else {
            ForEach(running, id: \.bundleIdentifier) { app in
                Button {
                    if let bundleID = app.bundleIdentifier {
                        activateOrOpenApp(bundleID: bundleID)
                    }
                } label: {
                    let suffix = hasUnreadFor(bundleID: app.bundleIdentifier) ? L(" (New Answer)") : (hasLoadingFor(bundleID: app.bundleIdentifier) ? L(" (Thinking...)") : "")
                    let name = app.localizedName ?? (app.bundleIdentifier ?? "Unknown")
                    Text(name + suffix)
                }
            }
        }
    }

    @ViewBuilder
    private var appContextHeader: some View {
        HStack(spacing: 8) {
            Button(action: {
                if !contextDetector.currentBundleID.isEmpty {
                    activateOrOpenApp(bundleID: contextDetector.currentBundleID)
                }
            }) {
                HStack(spacing: 8) {
                    if let icon = contextDetector.currentAppIcon {
                        Image(nsImage: icon)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 24, height: 24)
                    } else {
                        Image(systemName: "app.fill")
                            .resizable()
                            .frame(width: 24, height: 24)
                            .foregroundColor(.secondary)
                    }
                    
                    VStack(alignment: .leading, spacing: 0) {
                        Text(contextDetector.currentAppName.isEmpty ? L("No App") : contextDetector.currentAppName)
                            .font(.headline)
                            .fontWeight(.medium)
                    }
                }
            }
            .buttonStyle(.plain)
            .help(contextDetector.currentAppName.isEmpty ? "" : L("Back to App"))
            
            Button {
                dockingManager.isAdsorptionEnabled.toggle()
            } label: {
                Image(systemName: "dock.arrow.down.rectangle")
                    .rotationEffect(.degrees(90))
                    .foregroundColor(dockingManager.isAdsorptionEnabled ? .accentColor : .secondary)
                    .font(.system(size: 14, weight: .bold))
            }
            .buttonStyle(.plain)
            .help(dockingManager.isAdsorptionEnabled ? L("Disable Docking") : L("Enable Docking"))
            
            Spacer()
            
            ZStack(alignment: .topTrailing) {
                Menu {
                    appSwitchItems
                } label: {
                    Image(systemName: "arrow.right.arrow.left")
                }
                .menuStyle(BorderlessButtonMenuStyle())
                .menuIndicator(.hidden)
                .fixedSize()
                .help(L("Recent Apps"))
                
                if hasAnyOtherUnread || hasAnyOtherLoading {
                    Circle()
                        .fill(hasAnyOtherUnread ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                        .offset(x: 2, y: -2)
                        .allowsHitTesting(false)
                }
            }
            
            Button {
                alwaysOnTop.toggle()
            } label: {
                Image(systemName: alwaysOnTop ? "pin.fill" : "pin.slash")
                    .foregroundColor(alwaysOnTop ? .accentColor : .primary)
            }
            .buttonStyle(.plain)
            .help(alwaysOnTop ? L("Unpin Window") : L("Pin Window"))
            
            Button {
                AppDelegate.shared.toggleAssistantWindowType()
            } label: {
                Image(systemName: assistantWindowType == "regularWindow" ? "menubar.rectangle" : "macwindow")
            }
            .buttonStyle(.plain)
            .help(assistantWindowType == "regularWindow" ? L("Switch to Temporary Popover") : L("Switch to Regular Window"))
            
            Button {
                AppDelegate.shared.showSettings()
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.plain)
            .help(L("Settings"))
        }
    }
    
    @ViewBuilder
    private var promptList: some View {
        let availablePrompts = promptStore.getPrompts(for: contextDetector.currentBundleID)
        let unassignedPrompts = promptStore.allPrompts.filter { prompt in
            !prompt.apps.contains("*") && !availablePrompts.contains(where: { $0.id == prompt.id })
        }
        
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if availablePrompts.isEmpty {
                    Text(L("No prompts available for this app. Please check prompts.json or select an app with configured prompts."))
                        .foregroundColor(.secondary)
                        .italic()
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ScrollViewReader { promptProxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(availablePrompts) { prompt in
                                    Button(action: {
                                        self.switchTo(bundleID: contextDetector.currentBundleID, prompt: prompt)
                                    }) {
                                        let sessionKey = "\(contextDetector.currentBundleID)|\(prompt.id)"
                                        
                                        HStack(spacing: 4) {
                                            Text(prompt.name)
                                                .font(.body)
                                            if llmClient.loadingStates[sessionKey] == true {
                                                ProgressView()
                                                    .controlSize(.small)
                                                    .scaleEffect(0.6)
                                            }
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(selectedPrompt?.id == prompt.id ? Color.accentColor : Color.secondary.opacity(0.15))
                                        .foregroundColor(selectedPrompt?.id == prompt.id ? .white : .primary)
                                        .cornerRadius(6)
                                        .overlay(
                                            Circle()
                                                .fill(Color.green)
                                                .frame(width: 8, height: 8)
                                                .offset(x: -4, y: 4)
                                                .opacity(unreadSessions.contains(sessionKey) ? 1 : 0),
                                            alignment: .topTrailing
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .help(prompt.system)
                                    .id(prompt.id)
                                }
                            }
                        }
                        .onChangeCompatible(of: selectedPrompt) { newValue in
                            if let id = newValue?.id {
                                withAnimation(.spring()) {
                                    promptProxy.scrollTo(id, anchor: .center)
                                }
                            }
                        }
                    }
                }
                
                Menu {
                    if !unassignedPrompts.isEmpty {
                        Text(L("Assign Existing Prompt:"))
                        ForEach(unassignedPrompts) { prompt in
                            Button(prompt.name) {
                                if let idx = promptStore.allPrompts.firstIndex(where: { $0.id == prompt.id }) {
                                    var updatedPrompt = promptStore.allPrompts[idx]
                                    if !contextDetector.currentBundleID.isEmpty {
                                        updatedPrompt.apps.append(contextDetector.currentBundleID)
                                        promptStore.allPrompts[idx] = updatedPrompt
                                        if promptStore.savePrompts() { AppAnalytics.trackEvent(.assistantAppMappingChanged) }

                                        // Notify to re-render using selectedPrompt if needed
                                        if selectedPrompt == nil {
                                            switchTo(bundleID: contextDetector.currentBundleID, prompt: updatedPrompt)
                                        }
                                    }
                                }
                            }
                        }
                        Divider()
                    }
                    
                    Button(action: {
                        let newPrompt = Prompt(id: UUID().uuidString, name: L("New Prompt"), system: L("You are a helpful assistant."), apps: contextDetector.currentBundleID.isEmpty ? [] : [contextDetector.currentBundleID])
                        promptStore.allPrompts.append(newPrompt)
                        promptStore.editingPromptID = newPrompt.id
                        if promptStore.savePrompts() { AppAnalytics.trackEvent(.addAssistant) }
                        else { AppAnalytics.trackEvent(.assistantSaveFailed) }

                        // Ensure window is shown
                        settingsSelectedTab = "prompts"
                        AppDelegate.shared.showSettings()
                    }) {
                        Text(L("Create New..."))
                    }
                    
                    Button(action: {
                        contextDetector.refresh()
                        if !contextDetector.currentBundleID.isEmpty {
                            AppAnalytics.trackEvent(.autoCreateOpened)
                            autoCreateContext = AutoCreateContext(apps: [(bundleID: contextDetector.currentBundleID, name: contextDetector.currentAppName)])
                        }
                    }) {
                        Label(L("Auto Create..."), systemImage: "sparkles")
                    }
                    .disabled(contextDetector.currentBundleID.isEmpty || contextDetector.currentBundleID == "*")
                } label: {
                    Image(systemName: "plus")
                        .foregroundColor(.secondary)
                        .padding(6)
                        .background(Color.secondary.opacity(0.1))
                        .clipShape(Circle())
                }
                .menuStyle(BorderlessButtonMenuStyle())
                .menuIndicator(.hidden)
                .fixedSize()
                .help(L("Add Prompt"))
            }
            
            if let selected = selectedPrompt {
                HStack(spacing: 4) {
                    Text(selected.system.replacingOccurrences(of: "\n", with: " "))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer()
                    
                    Button(action: {
                        AppAnalytics.trackEvent(.assistantEditOpened)
                        settingsSelectedTab = "prompts"
                        promptStore.editingPromptID = selected.id
                        AppDelegate.shared.showSettings()
                    }) {
                        Image(systemName: "pencil")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(L("Edit Prompt"))
                }
                .padding(.top, 4)
            }
        }
    }
    
    @ViewBuilder
    private var inputArea: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topLeading) {
                MacTextEditor(text: $userInput, textToInsert: $textToInsert, sendBehavior: sendBehavior, onSend: sendMessage, onTab: {
                    cyclePrompt(forward: true)
                }, onBacktab: {
                    cyclePrompt(forward: false)
                })
                
                if !inputPlaceholder.isEmpty {
                    Text(inputPlaceholder.replacingOccurrences(of: "\n", with: " "))
                        .font(.system(size: NSFont.systemFontSize))
                        .foregroundColor(Color(NSColor.placeholderTextColor))
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .padding(.horizontal, 4)
                        .allowsHitTesting(false)
                }
            }
            .frame(height: max(30, min(liveInputAreaHeight ?? inputAreaHeight, max(100.0, (window?.frame.height ?? 520.0) - 200.0))))
                .padding(8)
                .background(Color(NSColor.textBackgroundColor))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                )
            
            HStack(spacing: 8) {
                if !userInput.isEmpty || !currentExchanges.isEmpty {
                    Button(action: {
                        AppAnalytics.trackEvent(.inputCleared)
                        self.userInput = ""
                        self.inputWasFilledFromSelection = false
                        self.currentExchanges = []
                        if !currentSessionKey.isEmpty {
                            promptStates[currentSessionKey] = SessionState(exchanges: [])
                        }
                    }) {
                        Image(systemName: "eraser")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(L("Clear Input"))
                }
                
                historyMenu
                
                Spacer()
                
                // Attachments now share the same row for maximum space efficiency
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach($attachments) { $attachment in
                            AttachmentItemView(attachment: $attachment, previewedAttachment: $previewedAttachment)
                        }
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: 160, alignment: .trailing) // Prevent it from taking over the whole row and align to right
                
                if llmClient.loadingStates[currentSessionKey] == true {
                    Button(action: {
                        AppAnalytics.trackEvent(.requestCancelled)
                        llmClient.stopRequest(sessionKey: currentSessionKey)
                        if userInput.isEmpty { userInput = lastSentMessage }
                        if let index = currentExchanges.lastIndex(where: { $0.aiResponse == L("Thinking...") }) {
                            currentExchanges[index].aiResponse = ""
                        }
                    }) {
                        HStack {
                            Image(systemName: "stop.fill")
                            Text(L("Stop"))
                                .fontWeight(.bold)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(white: 0.35))
                    .foregroundColor(.white)
                    .help(L("Stop"))
                } else {
                    Button(action: sendMessage) {
                        HStack {
                            Text("\(L("Send")) (\(sendBehavior == "cmdReturn" ? "⌘↵" : "↵"))")
                                .fontWeight(.bold)
                        }
                    }
                    .keyboardShortcut(.return, modifiers: sendBehavior == "cmdReturn" ? [.command] : [])
                    .disabled((userInput.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty && attachments.filter { $0.isSelected && !$0.content.isEmpty }.isEmpty) || selectedPrompt == nil)
                    .help(L("Send"))
                }
            }
            .padding(.top, 2)
            .overlay(alignment: .top) {
                if let preview = previewedAttachment {
                    Text(preview.content.replacingOccurrences(of: "\n", with: " "))
                        .font(.system(size: 11))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial)
                        .cornerRadius(8)
                        .shadow(color: Color.black.opacity(0.1), radius: 3, x: 0, y: 2)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.1), lineWidth: 0.5))
                        .offset(y: -40)
                        .allowsHitTesting(false)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
        }
    }
    
    private var inputPlaceholder: String {
        guard userInput.isEmpty,
              let attachment = attachments.first(where: { $0.type == .selection && $0.isSelected && !$0.content.isEmpty })
                ?? attachments.first(where: { $0.type == .clipboard && $0.isSelected && !$0.content.isEmpty }) else {
            return ""
        }
        return attachment.content
    }
    
    @State private var transcriptHeight: CGFloat = 100
    @State private var expandedPreviewID: UUID?

    private func toggleQuestion(_ id: UUID) {
        if historyPreview != nil {
            expandedPreviewID = expandedPreviewID == id ? nil : id
        } else if let index = currentExchanges.firstIndex(where: { $0.id == id }) {
            currentExchanges[index].isExpanded.toggle()
        }
    }

    private var responseTranscript: some View {
        let exchanges = historyPreview == nil ? currentExchanges : [quickResponse].compactMap { $0 }
        let viewportHeight = quickPanel ? min(transcriptHeight, floor(availableHeight * 0.6)) : nil
        return ZStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(exchanges) { exchange in
                            VStack(alignment: .leading, spacing: 12) {
                                HStack(alignment: .bottom, spacing: 6) {
                                    Text(exchange.isExpanded ? exchange.userMessage : cleanPreview(exchange.userMessage))
                                        .font(.subheadline)
                                        .lineLimit(exchange.isExpanded ? nil : 3)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .onTapGesture {
                                            withAnimation { toggleQuestion(exchange.id) }
                                        }

                                    if exchange.userMessage.count > 100 || exchange.userMessage.contains("\n") {
                                        let title = L(exchange.isExpanded ? "Collapse question" : "Expand question")
                                        Button {
                                            withAnimation { toggleQuestion(exchange.id) }
                                        } label: {
                                            Label(title, systemImage: exchange.isExpanded ? "chevron.up" : "chevron.down")
                                                .labelStyle(.iconOnly)
                                                .font(.caption.weight(.semibold))
                                                .frame(width: 20, height: 20)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .foregroundStyle(.secondary)
                                        .help(title)
                                    }
                                }
                                .padding(10)
                                .background(Color.accentColor.opacity(0.1))
                                .cornerRadius(8)
                                .padding(.horizontal)
                                .padding(.top, 12)

                                VStack(alignment: .leading, spacing: 0) {
                                    Color.clear.frame(height: 0).id(exchange.id.uuidString + "_top")
                                    AssistantResponseContent(response: exchange.aiResponse)
                                }
                            }
                        }

                        if exchanges.isEmpty {
                            Text(L("Output will appear here..."))
                                .padding()
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Color.clear
                            .frame(height: 1)
                            .id("bottom_anchor")
                    }
                    .onGeometryChange(for: CGFloat.self) { geometry in
                        ceil(geometry.size.height)
                    } action: { height in
                        if quickPanel, height > 0 { transcriptHeight = height }
                    }
                }
                .onChangeCompatible(of: exchanges) { newValue in
                    if let last = newValue.last, last.aiResponse == "Thinking..." {
                        proxy.scrollTo("bottom_anchor", anchor: .bottom)
                    }
                }
                .onChangeCompatible(of: currentSessionKey) { _ in
                    // When switching sessions/prompts, scroll to the top of the last exchange (answer)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { // Increase delay to ensure render
                        if let lastID = exchanges.last?.id {
                            withAnimation(.easeInOut(duration: 0.6)) {
                                proxy.scrollTo(lastID.uuidString + "_top", anchor: .top)
                            }
                        } else {
                            proxy.scrollTo("bottom_anchor", anchor: .bottom)
                        }
                    }
                }
                .onChangeCompatible(of: lastFinishedExchangeID) { lastID in
                    if let lastID, exchanges.last?.id == lastID {
                        // Finished an answer, scroll to its top
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            withAnimation(.easeInOut(duration: 0.6)) {
                                proxy.scrollTo(lastID.uuidString + "_top", anchor: .top)
                            }
                            // Reset after scroll
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                                if lastFinishedExchangeID == lastID { lastFinishedExchangeID = nil }
                            }
                        }
                    }
                }
            }
        }
        .frame(minHeight: quickPanel ? 0 : nil, idealHeight: viewportHeight, maxHeight: viewportHeight)
    }

    private var responseArea: some View {
        VStack(alignment: .leading, spacing: 8) {
            responseTranscript
                .background(Color(NSColor.textBackgroundColor))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                )

            // Action Buttons
            if let lastExchange = currentExchanges.last, lastExchange.aiResponse != "Thinking..." {
                responseActions(lastExchange)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
    }

    private func responseActions(_ exchange: MessageExchange) -> some View {
        let loading = llmClient.loadingStates[currentSessionKey] == true
        let hasContent = exchange.aiResponse != "Thinking..." && !exchange.aiResponse.isEmpty
        return HStack(spacing: quickPanel ? 14 : 8) {
            if !quickPanel || hasContent {
                Button {
                    NSPasteboard.general.clearContents()
                    if NSPasteboard.general.setString(exchange.aiResponse, forType: .string) {
                        AppAnalytics.trackEvent(.responseCopied)
                    }
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
                } label: {
                    Label(copied ? L("Copied!") : L("Copy"), systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .help(copied ? L("Copied!") : L("Copy"))
            }

            if historyPreview == nil && quickPanel && loading {
                Button {
                    stopQuickResponse(exchange)
                } label: {
                    Label(L("Stop"), systemImage: "stop.circle")
                }
                .help(L("Stop"))
            } else if historyPreview == nil {
                Button {
                    retryLastExchange()
                } label: {
                    Label(L("Retry"), systemImage: "arrow.clockwise")
                }
                .help(L("Retry"))
            }

            if !quickPanel && !contextDetector.currentBundleID.isEmpty {
                let name = contextDetector.currentAppName.isEmpty ? L("App") : contextDetector.currentAppName
                let title = String(format: L("Back to %@"), name)
                Button {
                    let bundle = contextDetector.currentBundleID
                    NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first?
                        .activate(options: .activateIgnoringOtherApps)
                } label: {
                    Label(title, systemImage: "arrow.uturn.backward")
                }
                .help(title)
            }
            Spacer()
            if quickPanel {
                Button(action: clearAndCloseQuickPanel) {
                    Label(L("Close Window"), systemImage: "xmark.circle")
                        .font(.system(size: 18))
                        .frame(width: 24, height: 24, alignment: .bottomTrailing)
                        .contentShape(Rectangle())
                }
                .help(L("Close Window"))
            }
        }
    }

    private func clearAndCloseQuickPanel() {
        guard let panel, let quickApp else { return }
        AppAnalytics.trackEvent(.quickAssistantCleared)
        for key in promptStates.keys {
            llmClient.stopRequest(sessionKey: key)
        }
        AppDelegate.shared.discardQuickSession(for: quickApp.bundleID)
        (panel.firstResponder as? NSTextView)?.unmarkText()
        userInput = ""
        textToInsert = nil
        clipboardPreview = nil
        clearedClipboardVersion = NSPasteboard.general.changeCount
        historyPreview = nil
        currentExchanges.removeAll()
        promptStates.removeAll()
        dismissedAnswers.removeAll()
        unreadSessions.removeAll()
        lastPromptIDPerApp.removeAll()
        lastFinishedExchangeID = nil
        copied = false
        panel.hasDraft = false
        panel.hasResponse = false
        AppDelegate.shared.closeQuickAssistantPanel(panel, returnFocus: false)
    }

    private func stopQuickResponse(_ exchange: MessageExchange) {
        AppAnalytics.trackEvent(.requestCancelled)
        llmClient.stopRequest(sessionKey: currentSessionKey)
        if exchange.aiResponse == "Thinking..." || exchange.aiResponse.isEmpty {
            currentExchanges.removeLast()
        }
        let state = SessionState(exchanges: currentExchanges)
        promptStates[currentSessionKey] = state
        AssistantSessionCoordinator.shared.save(state, for: currentSessionKey)
    }

    private func retryLastExchange(style: ResponseStyle? = nil) {
        guard let prompt = selectedPrompt, !currentExchanges.isEmpty else { return }
        
        let lastUserMessage = currentExchanges.last?.userMessage ?? ""
        if lastUserMessage.isEmpty { return }
        AppAnalytics.trackEvent(.responseRetried)
        
        // Remove the last exchange to "retry" it
        currentExchanges.removeLast()
        
        performSend(messageToSend: lastUserMessage, prompt: prompt, style: style)
    }
    
    private func sendMessage() {
        guard let prompt = selectedPrompt else { return }
        
        var messageParts: [String] = []
        let trimmedInput = userInput.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
        if !trimmedInput.isEmpty {
            messageParts.append(trimmedInput)
        }
        
        for attachment in attachments where attachment.isSelected && !attachment.content.isEmpty {
            messageParts.append("\n---\n\(attachment.content)")
        }
        
        if messageParts.isEmpty { return }
        AppAnalytics.trackEvent(.regularAssistantSent)
        let messageToSend = messageParts.joined(separator: "\n")
        
        performSend(messageToSend: messageToSend, prompt: prompt)
        
        // Clear non-persistent attachments or just deselect them
        for i in 0..<attachments.count {
            attachments[i].isSelected = false
        }
    }
    
    private func performSend(messageToSend: String, prompt: Prompt, style: ResponseStyle? = nil, submittedInput: String? = nil) {
        let newExchangeID = UUID()
        let newExchange = MessageExchange(id: newExchangeID, userMessage: messageToSend, aiResponse: "Thinking...")
        self.currentExchanges.append(newExchange)
        if quickPanel {
            (window as? QuickAssistantPanel)?.hasResponse = true
            copied = false
            historyPreview = nil
        } else {
            lastSentMessage = userInput
            userInput = ""
            inputWasFilledFromSelection = false
        }
        
        let currentBundleID = displayedApp.bundleID
        let currentAppName = displayedApp.appName
        let promptName = prompt.name
        var systemPrompt = prompt.system
        
        // Apply personality constraints
        systemPrompt += "\n\nCore Constraints: You are a practical, text-based AI assistant. Focus on content output. Be simple, clear, and direct. Avoid flamboyant small talk. Do not claim to be 'omnipotent' or 'omniscient'."
        
        let promptID = prompt.id
        
        let sessionKey = self.currentSessionKey
        let state = SessionState(exchanges: currentExchanges)
        promptStates[sessionKey] = state
        AssistantSessionCoordinator.shared.save(state, for: sessionKey)
        
        // Include only the requested number of prior exchanges; -1 means unlimited.
        let priorExchanges = currentExchanges.dropLast()
        let contextExchanges: ArraySlice<MessageExchange>
        let contextMessageCount = prompt.contextMessageCount ?? 5
        if contextMessageCount < 0 {
            contextExchanges = priorExchanges
        } else {
            contextExchanges = priorExchanges.suffix(min(max(contextMessageCount, 0), 10))
        }
        
        let historyMessages = contextExchanges.flatMap { exchange -> [ChatMessage] in
            let compressedUser = exchange.userMessage.count > 2000 ? (String(exchange.userMessage.prefix(2000)) + "... [History Truncated]") : exchange.userMessage
            let compressedAI = exchange.aiResponse.count > 3000 ? (String(exchange.aiResponse.prefix(3000)) + "... [History Truncated]") : exchange.aiResponse
            
            return [
                ChatMessage(role: "user", content: compressedUser),
                ChatMessage(role: "assistant", content: compressedAI)
            ]
        }
        var allMessages = historyMessages
        allMessages.append(ChatMessage(role: "user", content: messageToSend))
        
        llmClient.sendRequest(systemPrompt: systemPrompt, messages: allMessages, sessionKey: sessionKey, onUpdate: { response in
            // If this is still the active session, update UI state
            if self.currentSessionKey == sessionKey {
                if let index = self.currentExchanges.firstIndex(where: { $0.id == newExchangeID }) {
                    // Only update if we have content, to keep "Thinking..." visible until then
                    if !response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        self.currentExchanges[index].aiResponse = response
                    }
                }
            }
        }) { response in
            // A completion already queued before Close must not recreate the discarded session.
            if self.quickPanel && self.promptStates[sessionKey]?.exchanges.contains(where: { $0.id == newExchangeID }) != true {
                return
            }
            // Update the stored state first (persistence)
            if var state = self.promptStates[sessionKey] {
                if let index = state.exchanges.firstIndex(where: { $0.id == newExchangeID }) {
                    state.exchanges[index].aiResponse = response
                    self.promptStates[sessionKey] = state
                    AssistantSessionCoordinator.shared.save(state, for: sessionKey)
                }
            }
            
            let isBackgroundCompletion = !self.isViewingResponse(sessionKey: sessionKey, exchangeID: newExchangeID,
                                                                  sourceBundle: currentBundleID)
            
            // If this is still the active session, update UI state
            if self.currentSessionKey == sessionKey {
                if let index = self.currentExchanges.firstIndex(where: { $0.id == newExchangeID }) {
                    self.currentExchanges[index].aiResponse = response
                    if self.quickPanel, let submittedInput, self.userInput == submittedInput {
                        self.userInput = ""
                        self.inputWasFilledFromSelection = false
                    }
                    self.lastFinishedExchangeID = newExchangeID
                }
            }
            // Log interaction
            let interaction = Interaction(
                id: newExchangeID,
                appBundleID: currentBundleID,
                appName: currentAppName.isEmpty ? "Unknown" : currentAppName,
                promptID: promptID,
                promptName: promptName,
                systemPrompt: systemPrompt,
                userMessage: messageToSend,
                aiResponse: response
            )
            HistoryStore.shared.addInteraction(interaction)
            if isBackgroundCompletion {
                AppAnalytics.trackEvent(.backgroundResponseCompleted)
                // Background session completed
                self.unreadSessions.insert(sessionKey)
                DebugLogger.shared.log("Background task completed, sending notification for \(currentBundleID)|\(promptID).", type: .info)
                NotificationManager.shared.sendNotification(
                    title: String(format: L("Assistant Response Completed Format"), promptName),
                    body: response,
                    bundleID: currentBundleID,
                    promptID: promptID,
                    historyID: newExchangeID
                )
            }
        }
    }
    
    private func isViewingResponse(sessionKey: String, exchangeID: UUID, sourceBundle: String) -> Bool {
        guard currentSessionKey == sessionKey, currentExchanges.last?.id == exchangeID,
              let window, window.isVisible, window.isKeyWindow, window.occlusionState.contains(.visible)
        else { return false }
        if !quickPanel { return NSApp.isActive }
        // A nonactivating panel can keep key status while the source app changes.
        guard historyPreview == nil, quickResponse?.id == exchangeID else { return false }
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        return front == sourceBundle || front == Bundle.main.bundleIdentifier
    }

    private func acceptsSession(for bundleID: String) -> Bool {
        AppDelegate.shared.usesRegularAssistantWindow ? !quickPanel : quickApp?.bundleID == bundleID
    }

    private func consumePendingAssistantSwitchIfNeeded(source: String) {
        guard let target = AppDelegate.shared.consumePendingAssistantSwitch(for: quickApp?.bundleID) else { return }
        handleAssistantSwitch(bundleID: target.bundleID, promptID: target.promptID, source: source)
    }
    
    private func handleAssistantSwitch(bundleID: String, promptID: String, source: String) {
        let availablePrompts = promptStore.getPrompts(for: bundleID)
        guard let prompt = availablePrompts.first(where: { $0.id == promptID }) else {
            DebugLogger.shared.log("Assistant switch ignored: prompt \(promptID) not found for \(bundleID) from \(source).", type: .error)
            return
        }
        
        DebugLogger.shared.log("Switching assistant from \(source) to \(bundleID)|\(promptID).", type: .info)
        
        lastPromptIDPerApp[bundleID] = promptID
        if !quickPanel {
            contextDetector.currentBundleID = bundleID
            updateDisplayedAppContext(bundleID: bundleID)
        }
        switchTo(bundleID: bundleID, prompt: prompt)
        if quickPanel {
            historyPreview = nil
            dismissedAnswers[currentSessionKey] = nil
        }
    }
    
    private func updateDisplayedAppContext(bundleID: String) {
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleID }) {
            contextDetector.currentAppName = app.localizedName ?? bundleID
            if let url = app.bundleURL {
                contextDetector.currentAppIcon = NSWorkspace.shared.icon(forFile: url.path)
            } else {
                contextDetector.currentAppIcon = nil
            }
        } else if bundleID == "com.apple.finder" {
            contextDetector.currentAppName = "Finder"
            contextDetector.currentAppIcon = NSWorkspace.shared.icon(forFile: "/System/Library/CoreServices/Finder.app")
        } else if bundleID == "*" {
            contextDetector.currentAppName = L("All Apps (*)")
            contextDetector.currentAppIcon = nil
        } else {
            contextDetector.currentAppName = bundleID
            contextDetector.currentAppIcon = nil
        }
    }
    
    private func consumePendingSelectedTextIfNeeded() {
        guard window?.isVisible == true,
              let pendingText = AppDelegate.shared.consumeSelectedTextForAssistant(bundleID: quickApp?.bundleID),
              !pendingText.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        if quickPanel {
            historyPreview = nil
            userInput = pendingText.text
            return
        }
        switch pendingText.presentation {
        case .input:
            applySelectionToInput(pendingText.text)
        case .placeholder:
            applySelectionAsPlaceholder(pendingText.text)
        }
    }
    
    private func applySelectionToInput(_ selection: String) {
        userInput = selection
        inputWasFilledFromSelection = true
        
        for index in attachments.indices where attachments[index].type == .clipboard {
            attachments[index].isSelected = false
        }
        
        if let existingIndex = attachments.firstIndex(where: { $0.type == .selection && $0.content == selection }) {
            attachments[existingIndex].isSelected = true
        } else {
            let newAttachment = Attachment(type: .selection, content: selection)
            attachments.append(newAttachment)
        }
    }

    private func applySelectionAsPlaceholder(_ selection: String) {
        userInput = ""
        inputWasFilledFromSelection = false

        for index in attachments.indices where attachments[index].type == .clipboard {
            attachments[index].isSelected = false
        }

        if let existingIndex = attachments.firstIndex(where: { $0.type == .selection && $0.content == selection }) {
            attachments[existingIndex].isSelected = true
        } else {
            attachments.append(Attachment(type: .selection, content: selection))
        }
    }
    
    private func switchTo(bundleID: String, prompt: Prompt?) {
        let oldSessionKey = self.currentSessionKey
        let oldBundleID = oldSessionKey.split(separator: "|").first.map(String.init)
        
        if !oldSessionKey.isEmpty && !quickPanel {
            let state = SessionState(
                exchanges: currentExchanges,
                lastScrollID: nil, // Reverting for now for stability
                attachments: attachments
            )
            promptStates[oldSessionKey] = state
            if AppDelegate.shared.usesRegularAssistantWindow {
                AssistantSessionCoordinator.shared.save(state, for: oldSessionKey)
            }
        }
        
        if quickPanel { highlightedID = historyPreview.flatMap { historyPrompt(for: $0)?.id } ?? prompt?.id }
        self.selectedPrompt = prompt
        if let p = prompt {
            lastPromptIDPerApp[bundleID] = p.id
        }
        
        let newKey = "\(bundleID)|\(prompt?.id ?? "")"
        self.currentSessionKey = newKey
        if window?.isKeyWindow == true && historyPreview == nil {
            unreadSessions.remove(newKey)
        }
        
        let state = AssistantSessionCoordinator.shared.state(for: newKey) ?? promptStates[newKey]
        self.currentExchanges = state?.exchanges ?? []
        
        // Carry over attachments if switching assistants (prompts) for the same application.
        // This ensures context like clipboard stays available when changing the AI personality.
        if quickPanel {
            (window as? QuickAssistantPanel)?.hasResponse = quickResponse != nil
            return
        }
        if !oldSessionKey.isEmpty && bundleID == oldBundleID {
            // Keep current memory-resident attachments if we're in the same app context
            if self.attachments.isEmpty {
                self.attachments = state?.attachments ?? []
            }
        } else {
            self.attachments = state?.attachments ?? []
        }
    }
    
    private func syncSelectedPromptWithStore() {
        let bundleID = displayedApp.bundleID
        let availablePrompts = promptStore.getPrompts(for: bundleID)
        
        guard let selected = selectedPrompt else {
            if !availablePrompts.isEmpty {
                switchTo(bundleID: bundleID, prompt: bestPrompt(for: bundleID))
            }
            return
        }
        
        if let refreshed = availablePrompts.first(where: { $0.id == selected.id }) {
            if refreshed != selected {
                selectedPrompt = refreshed
                lastPromptIDPerApp[bundleID] = refreshed.id
            }
        } else {
            switchTo(bundleID: bundleID, prompt: bestPrompt(for: bundleID))
        }
    }
    
    @State private var lastRefreshTime: Date = Date.distantPast
    
    private func refreshContext(force: Bool = false, completion: (() -> Void)? = nil) {
        if quickPanel {
            if window?.isKeyWindow == true { refreshClipboardPreview() }
            completion?()
            return
        }
        // Prevent redundant refreshes (debounce)
        if !force && Date().timeIntervalSince(lastRefreshTime) < 1.0 {
            completion?()
            return
        }
        lastRefreshTime = Date()
        
        self.attachments = []
        let group = DispatchGroup()
        
        // 1. Clipboard
        if let clip = NSPasteboard.general.string(forType: .string), !clip.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty {
            self.attachments.append(Attachment(type: .clipboard, content: clip, isSelected: !inputWasFilledFromSelection))
        }
        
        if let completion = completion {
            group.notify(queue: .main) {
                completion()
            }
        }
    }
    
    private func bestPrompt(for bundleID: String) -> Prompt? {
        let available = promptStore.getPrompts(for: bundleID)
        if let lastID = lastPromptIDPerApp[bundleID], let last = available.first(where: { $0.id == lastID }) {
            return last
        }
        return available.first
    }
    
    private func cyclePrompt(forward: Bool = true) {
        let availablePrompts = promptStore.getPrompts(for: contextDetector.currentBundleID)
        guard !availablePrompts.isEmpty else { return }
        AppAnalytics.trackEvent(.assistantCycled)

        if let current = selectedPrompt, let currentIndex = availablePrompts.firstIndex(where: { $0.id == current.id }) {
            var nextIndex = forward ? (currentIndex + 1) : (currentIndex - 1)
            if nextIndex >= availablePrompts.count {
                nextIndex = 0
            } else if nextIndex < 0 {
                nextIndex = availablePrompts.count - 1
            }
            switchTo(bundleID: contextDetector.currentBundleID, prompt: availablePrompts[nextIndex])
        } else {
            if let first = availablePrompts.first {
                switchTo(bundleID: contextDetector.currentBundleID, prompt: first)
            }
        }
    }
    
    private func activateOrOpenApp(bundleID: String) {
        let runningApp = NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleID }
        let targetScreen = runningApp.flatMap { AppDelegate.shared.screenForApp($0) }
        
        if let runningApp = runningApp, targetScreen != nil {
            activateAppAndSwitchSpace(bundleID: bundleID, app: runningApp)
            focusAppThenReshowAssistant(bundleID: bundleID, app: runningApp, targetScreen: targetScreen, delay: 0.7)
            return
        }
        
        if let appURL = runningApp?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { app, _ in
                focusAppThenReshowAssistant(bundleID: bundleID, app: app, targetScreen: targetScreen, delay: 0.7)
            }
            return
        }
        
        if let runningApp = runningApp {
            activateAppAndSwitchSpace(bundleID: bundleID, app: runningApp)
        }
        focusAppThenReshowAssistant(bundleID: bundleID, app: runningApp, targetScreen: targetScreen)
    }
    
    private func activateAppAndSwitchSpace(bundleID: String, app: NSRunningApplication) {
        if let appURL = app.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
        }
        app.activate(options: [.activateIgnoringOtherApps, .activateAllWindows])
    }
    
    private func focusAppThenReshowAssistant(bundleID: String, app: NSRunningApplication? = nil, targetScreen: NSScreen?, delay: TimeInterval = 0.5) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            let focusedApp = app ?? NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleID }
            let screen = focusedApp.flatMap { AppDelegate.shared.screenForApp($0) } ?? targetScreen
            if let focusedApp {
                activateAppAndSwitchSpace(bundleID: bundleID, app: focusedApp)
            }
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                AppDelegate.shared.showAssistant(targetScreen: screen, bundleID: bundleID)
            }
        }
    }

    private var hasAnyOtherUnread: Bool {
        // Show dot if there are any unread sessions NOT currently being viewed
        unreadSessions.contains { $0 != currentSessionKey }
    }

    private var hasAnyOtherLoading: Bool {
        llmClient.loadingStates.contains { key, isLoading in
            isLoading && key != currentSessionKey
        }
    }

    private func hasUnreadFor(bundleID: String?) -> Bool {
        guard let bundleID = bundleID else { return false }
        return unreadSessions.contains { $0.hasPrefix("\(bundleID)|") }
    }

    private func hasLoadingFor(bundleID: String?) -> Bool {
        guard let bundleID = bundleID else { return false }
        return llmClient.loadingStates.contains { key, isLoading in
            isLoading && key.hasPrefix("\(bundleID)|")
        }
    }

    private var filteredRecentApps: [ContextDetector.AppContext] {
        contextDetector.recentApps.filter { $0.bundleID != displayedApp.bundleID }
    }

    private var filteredRunningApps: [NSRunningApplication] {
        let recentIDs = Set(filteredRecentApps.map { $0.bundleID })
        return NSWorkspace.shared.runningApplications.filter { app in
            guard let bundleID = app.bundleIdentifier else { return false }
            return app.activationPolicy == .regular &&
            bundleID != displayedApp.bundleID &&
            !recentIDs.contains(bundleID)
        }
        .sorted { (app1, app2) -> Bool in
            let name1 = app1.localizedName ?? ""
            let name2 = app2.localizedName ?? ""
            return name1.localizedCompare(name2) == .orderedAscending
        }
    }


    private func cleanPreview(_ text: String) -> String {
        return text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}

struct AttachmentItemView: View {
    @Binding var attachment: Attachment
    @Binding var previewedAttachment: Attachment?
    @State private var isHovered = false
    
    var body: some View {
        HStack(spacing: 4) {
            Toggle("", isOn: $attachment.isSelected)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .controlSize(.small)
            
            HStack(spacing: 4) {
                if attachment.isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.5)
                        .frame(width: 12, height: 12)
                } else {
                    Image(systemName: attachment.type.icon)
                        .font(.system(size: 10))
                }
                
                Text(L(attachment.type.labelKey))
                    .font(.caption)
                    .lineLimit(1)
            }
            .foregroundColor(attachment.isSelected ? .primary : .secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.secondary.opacity(isHovered ? 0.15 : 0.1))
        .cornerRadius(6)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .highPriorityGesture(TapGesture().onEnded {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                attachment.isSelected.toggle()
            }
        })
        .onChangeCompatible(of: isHovered) { newValue in
            if newValue {
                if !attachment.content.isEmpty && !attachment.isLoading {
                    // Small delay to make it feel like a tooltip and avoid jitter
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        if isHovered {
                            withAnimation(.easeOut(duration: 0.2)) {
                                previewedAttachment = attachment
                            }
                        }
                    }
                }
            } else {
                // Clear the shared preview state when mouse leaves
                if previewedAttachment?.id == attachment.id {
                    withAnimation(.easeIn(duration: 0.15)) {
                        previewedAttachment = nil
                    }
                }
            }
        }

    }
}

private struct ResponseHistoryList: View {
    let app: ContextDetector.AppContext
    let select: (Interaction) -> Void
    @ObservedObject private var store = HistoryStore.shared
    @State private var confirmingClear = false
    @State private var failed = false

    var body: some View {
        let entries = store.history(for: app.bundleID)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("Recent History")).font(.headline)
                Spacer()
                Text(verbatim: app.appName).lineLimit(1).foregroundStyle(.secondary)
            }
            if entries.isEmpty {
                Text(L("No History")).foregroundStyle(.secondary).padding(.vertical, 8)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(entries) { item in
                            HStack(spacing: 8) {
                                Button { select(item) } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(verbatim: item.promptName)
                                            .font(.caption).foregroundStyle(.secondary)
                                        Text(verbatim: String(item.userMessage.prefix(120)))
                                    }
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Button(role: .destructive) {
                                    do {
                                        try store.deleteInteraction(id: item.id, for: app.bundleID)
                                        failed = false
                                        AppAnalytics.trackEvent(.historyItemDeleted)
                                    } catch {
                                        failed = true
                                        AppAnalytics.trackEvent(.historyDeleteFailed)
                                    }
                                } label: {
                                    Label(L("Delete"), systemImage: "trash")
                                        .labelStyle(.iconOnly)
                                        .frame(width: 26, height: 26)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.borderless)
                                .help(L("Delete"))
                            }
                            .frame(height: 48)
                            Divider()
                        }
                    }
                }
                .frame(height: CGFloat(min(entries.count, 6)) * 49)
            }

            if failed { Text(L("History Delete Failed")).foregroundStyle(.red) }
            if !entries.isEmpty {
                if confirmingClear {
                    Text(String(format: L("Clear App History Confirmation"), app.appName))
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    if confirmingClear {
                        Button(L("Cancel")) { confirmingClear = false }
                    }
                    Spacer()
                    Button(role: .destructive) {
                        guard confirmingClear else { confirmingClear = true; return }
                        do {
                            try store.clearHistory(for: app.bundleID)
                            failed = false
                            AppAnalytics.trackEvent(.historyCleared)
                        } catch {
                            failed = true
                            AppAnalytics.trackEvent(.historyDeleteFailed)
                        }
                        confirmingClear = false
                    } label: {
                        Text(L("Clear App History"))
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 360)
        .id(app.bundleID)
        .onChangeCompatible(of: app.bundleID) { _ in
            confirmingClear = false
            failed = false
        }
    }
}

private struct AssistantResponseContent: View {
    let response: String

    var body: some View {
        if response == "Thinking..." {
            HStack {
                ProgressView()
                    .controlSize(.small)
                    .padding(.trailing, 4)
                Text(L("Thinking..."))
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            SelectableMarkdownText(markdown: response)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
        }
    }
}

/// A single native text surface lets selections cross paragraphs, lists, and code blocks.
/// Unlike one SwiftUI view per line, it also receives the standard Cmd+A and Copy commands.
struct SelectableMarkdownText: NSViewRepresentable {
    let markdown: String

    func makeNSView(context: Context) -> IntrinsicTextView {
        let textView = IntrinsicTextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.isRichText = true
        textView.allowsUndo = false
        textView.font = NSFont.preferredFont(forTextStyle: .body)
        textView.textColor = .labelColor
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.setContentCompressionResistancePriority(.required, for: .vertical)
        return textView
    }

    func updateNSView(_ textView: IntrinsicTextView, context: Context) {
        textView.textStorage?.setAttributedString(Self.renderedLines(from: markdown))
        textView.invalidateIntrinsicContentSize()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: IntrinsicTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0,
              let container = nsView.textContainer else { return nil }
        if container.containerSize.width != width {
            container.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        }
        return CGSize(width: width, height: nsView.intrinsicContentSize.height)
    }

    /// Render every source line into one attributed string. This deliberately avoids
    /// Markdown's soft-break rule (a single newline becomes a space), while keeping
    /// the native text view as one continuous selection surface.
    private static func renderedLines(from source: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let lines = source.components(separatedBy: .newlines)
        var insideFence = false
        var index = 0

        while index < lines.count {
            let line = lines[index]

            // GFM tables need their header, divider, and rows considered together.
            if !insideFence,
               index + 1 < lines.count,
               isTableRow(line),
               isTableDivider(lines[index + 1]) {
                var rows = [tableCells(from: line)]
                index += 2 // Skip the Markdown divider row.
                while index < lines.count, isTableRow(lines[index]) {
                    rows.append(tableCells(from: lines[index]))
                    index += 1
                }
                appendTable(rows, to: result)
                if index < lines.count {
                    result.append(NSAttributedString(string: "\n"))
                }
                continue
            }

            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let isFence = trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~")

            if isFence {
                insideFence.toggle()
            } else if insideFence {
                result.append(NSAttributedString(
                    string: line,
                    attributes: [.font: NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)]
                ))
            } else {
                let parsed = (try? AttributedString(
                    markdown: line,
                    options: .init(interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)
                )) ?? AttributedString(line)
                result.append(NSAttributedString(parsed))
            }

            if index < lines.count - 1 {
                result.append(NSAttributedString(string: "\n"))
            }
            index += 1
        }

        let fullRange = NSRange(location: 0, length: result.length)
        result.enumerateAttribute(.font, in: fullRange, options: .longestEffectiveRangeNotRequired) { value, range, _ in
            let font = (value as? NSFont).map { NSFontManager.shared.convert($0, toSize: 14) } ?? NSFont.systemFont(ofSize: 14)
            result.addAttribute(.font, value: font, range: range)
        }

        // `AttributedString(markdown:)` supplies a concrete default foreground
        // color. That bypasses NSTextView.textColor, leaving response text black
        // when the app switches to a dark appearance. Use the dynamic label color
        // for all rendered Markdown so it follows the active system appearance.
        result.addAttribute(
            .foregroundColor,
            value: NSColor.labelColor,
            range: fullRange
        )
        return result
    }

    private static func isTableRow(_ line: String) -> Bool {
        line.contains("|") && tableCells(from: line).count >= 2
    }

    private static func isTableDivider(_ line: String) -> Bool {
        let cells = tableCells(from: line)
        guard cells.count >= 2 else { return false }
        return cells.allSatisfy { cell in
            let allowed = CharacterSet(charactersIn: "-: ")
            return cell.contains("-") && cell.unicodeScalars.allSatisfy(allowed.contains)
        }
    }

    private static func tableCells(from line: String) -> [String] {
        var value = line.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("|") { value.removeFirst() }
        if value.hasSuffix("|") { value.removeLast() }
        return value.split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func appendTable(_ rows: [[String]], to result: NSMutableAttributedString) {
        let columnCount = rows.map(\.count).max() ?? 0
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byWordWrapping
        paragraphStyle.tabStops = (1..<columnCount).map {
            NSTextTab(textAlignment: .left, location: CGFloat($0) * 120, options: [:])
        }

        for (rowIndex, row) in rows.enumerated() {
            for columnIndex in 0..<columnCount {
                let cell = columnIndex < row.count ? row[columnIndex] : ""
                let parsed = (try? AttributedString(
                    markdown: cell,
                    options: .init(interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)
                )) ?? AttributedString(cell)
                let attributed = NSMutableAttributedString(attributedString: NSAttributedString(parsed))
                attributed.addAttribute(.paragraphStyle, value: paragraphStyle, range: NSRange(location: 0, length: attributed.length))
                if rowIndex == 0 {
                    attributed.addAttribute(.font, value: NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold), range: NSRange(location: 0, length: attributed.length))
                }
                result.append(attributed)
                if columnIndex < columnCount - 1 {
                    result.append(NSAttributedString(string: "\t", attributes: [.paragraphStyle: paragraphStyle]))
                }
            }
            if rowIndex < rows.count - 1 {
                result.append(NSAttributedString(string: "\n", attributes: [.paragraphStyle: paragraphStyle]))
            }
        }
    }
}

final class IntrinsicTextView: NSTextView {
    override var intrinsicContentSize: NSSize {
        guard let layoutManager, let textContainer else { return super.intrinsicContentSize }
        layoutManager.ensureLayout(for: textContainer)
        let height = ceil(layoutManager.usedRect(for: textContainer).height)
        return NSSize(width: NSView.noIntrinsicMetric, height: max(height, 1))
    }
}

// macOS 13+ compatibility wrapper for onChange
extension View {
    @ViewBuilder func onChangeCompatible<V: Equatable>(of value: V, perform action: @escaping (V) -> Void) -> some View {
        if #available(macOS 14.0, *) {
            self.onChange(of: value) { _, newValue in
                action(newValue)
            }
        } else {
            self.onChange(of: value, perform: action)
        }
    }
}

struct WindowAccessor: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            self.window = view.window
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

struct MacTextEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var textToInsert: String?
    var sendBehavior: String
    var onSend: () -> Void
    var onTab: (() -> Void)? = nil
    var onBacktab: (() -> Void)? = nil
    var maximumLines: Int? = nil

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        guard let maximumLines, let width = proposal.width, width.isFinite, width > 0,
              let editor = nsView.documentView as? NSTextView,
              let font = editor.font, let layout = editor.layoutManager,
              let container = editor.textContainer else { return nil }

        let limit = ceil(layout.defaultLineHeight(for: font) * CGFloat(maximumLines))
        let inset = editor.textContainerInset.height * 2
        // Only lay out the visible portion of long pastes. A trailing newline has its own empty line.
        layout.ensureLayout(forBoundingRect: CGRect(x: 0, y: 0, width: width, height: limit), in: container)
        let bottom = max(layout.usedRect(for: container).maxY, layout.extraLineFragmentRect.maxY)
        let height = text.isEmpty ? 20 : max(20, min(limit, ceil(bottom)) + inset)
        return CGSize(width: width, height: height)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        
        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }
        textView.delegate = context.coordinator
        textView.font = .systemFont(ofSize: NSFont.systemFontSize)
        textView.isRichText = false
        textView.drawsBackground = false
        textView.allowsUndo = true
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        context.coordinator.parent = self
        
        if let toInsert = textToInsert {
            textView.insertText(toInsert, replacementRange: textView.selectedRange())
            let newText = textView.string
            DispatchQueue.main.async {
                self.text = newText
                self.textToInsert = nil
            }
            return
        }
        
        if textView.string != text {
            if !textView.hasMarkedText() {
                textView.string = text
            }
        }
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MacTextEditor
        
        init(_ parent: MacTextEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            self.parent.text = textView.string
        }
        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertTab(_:)) {
                if let onTab = parent.onTab {
                    onTab()
                    return true
                }
            } else if commandSelector == #selector(NSResponder.insertBacktab(_:)) {
                if let onBacktab = parent.onBacktab {
                    onBacktab()
                    return true
                }
            }
            
            if parent.sendBehavior == "return" {
                if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                    if textView.hasMarkedText() {
                        return false
                    }
                    if NSEvent.modifierFlags.contains(.shift) {
                        textView.insertText("\n", replacementRange: textView.selectedRange())
                        return true
                    } else {
                        parent.onSend()
                        return true
                    }
                }
            }
            return false
        }
    }
}
