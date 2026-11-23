import AppKit

/// Click-to-record shortcut field.
final class ShortcutRecorderView: NSView {
    var shortcut: Shortcut? {
        didSet { needsDisplay = true }
    }

    var onChange: ((Shortcut?) -> Void)?

    private var isRecording = false
    private var pendingModifiers: NSEvent.ModifierFlags = []

    init(shortcut: Shortcut?) {
        self.shortcut = shortcut
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 170, height: 26)
    }

    override var acceptsFirstResponder: Bool { true }

    override func becomeFirstResponder() -> Bool { true }

    override func resignFirstResponder() -> Bool {
        if isRecording {
            isRecording = false
            pendingModifiers = []
            needsDisplay = true
        }
        return true
    }

    override func mouseDown(with event: NSEvent) {
        if isRecording {
            isRecording = false
            needsDisplay = true
        } else {
            beginRecording()
        }
    }

    private func beginRecording() {
        isRecording = true
        pendingModifiers = []
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }
        handleKey(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording else { return false }
        handleKey(event)
        return true
    }

    override func flagsChanged(with event: NSEvent) {
        guard isRecording else { return }
        pendingModifiers = event.modifierFlags.intersection([.control, .option, .shift, .command])
        needsDisplay = true
    }

    private func handleKey(_ event: NSEvent) {
        if event.keyCode == 53 { // Escape
            cancelRecording()
            return
        }
        if event.keyCode == 51 || event.keyCode == 117 { // Delete / forward delete
            finish(with: nil)
            return
        }
        let flags = event.modifierFlags.intersection([.control, .option, .shift, .command])
        let candidate = Shortcut(keyCode: event.keyCode, flags: flags, keyLabel: KeyLabel.label(for: event))
        let allowed = candidate.hasRequiredModifier
            || candidate.isFunctionKey
            || ConfigStore.shared.config.allowAnyShortcut
        guard allowed else {
            NSSound.beep()
            return
        }
        finish(with: candidate)
    }

    private func cancelRecording() {
        isRecording = false
        pendingModifiers = []
        needsDisplay = true
    }

    private func finish(with shortcut: Shortcut?) {
        isRecording = false
        pendingModifiers = []
        self.shortcut = shortcut
        onChange?(shortcut)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1),
                                xRadius: 6,
                                yRadius: 6)
        if isRecording {
            NSColor.controlAccentColor.withAlphaComponent(0.14).setFill()
        } else {
            NSColor.controlBackgroundColor.setFill()
        }
        path.fill()
        if isRecording {
            NSColor.controlAccentColor.setStroke()
            path.lineWidth = 2
        } else {
            NSColor.separatorColor.setStroke()
            path.lineWidth = 1
        }
        path.stroke()

        let text: String
        if isRecording {
            if pendingModifiers.isEmpty {
                text = "Type shortcut…"
            } else {
                text = Shortcut(keyCode: 0, flags: pendingModifiers, keyLabel: "…").displayString
            }
        } else if let shortcut {
            text = shortcut.displayString
        } else {
            text = "Not set"
        }

        let color: NSColor = isRecording ? .controlAccentColor : (shortcut == nil ? Theme.Color.textSecondary : .labelColor)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]
        let string = NSAttributedString(string: text, attributes: attributes)
        let height = string.size().height
        string.draw(in: NSRect(x: 8,
                               y: (bounds.height - height) / 2,
                               width: bounds.width - 16,
                               height: height))
    }
}

// MARK: - Snap area preview / editor

final class SnapAreaPreviewView: NSView {
    var areas: [SnapArea] = [] { didSet { needsDisplay = true } }
    var selectedID: UUID? { didSet { needsDisplay = true } }

    var onCreate: ((CGRect) -> Void)?
    var onSelect: ((UUID?) -> Void)?

    private var dragStart: NSPoint?
    private var dragCurrent: NSPoint?

    private var canvas: CGRect {
        bounds.insetBy(dx: 18, dy: 18)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()

        let screenRect = canvas
        let rounding: CGFloat = 10
        let screenPath = NSBezierPath(roundedRect: screenRect, xRadius: rounding, yRadius: rounding)
        NSColor.underPageBackgroundColor.setFill()
        screenPath.fill()
        Theme.Color.textSecondary.withAlphaComponent(0.35).setStroke()
        screenPath.lineWidth = 1
        screenPath.stroke()

        // Menu bar hint.
        let menuBar = CGRect(x: screenRect.minX, y: screenRect.maxY - 14,
                             width: screenRect.width, height: 14)
        Theme.Color.textSecondary.withAlphaComponent(0.12).setFill()
        menuBar.fill()

        // Areas.
        for area in areas {
            let rect = rectFor(area)
            let path = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
            let selected = area.id == selectedID
            NSColor.controlAccentColor.withAlphaComponent(selected ? 0.45 : 0.22).setFill()
            path.fill()
            (selected ? NSColor.controlAccentColor : NSColor.controlAccentColor.withAlphaComponent(0.7)).setStroke()
            path.lineWidth = selected ? 2 : 1
            path.stroke()

            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10, weight: .medium),
                .foregroundColor: NSColor.labelColor
            ]
            let name = area.name as NSString
            let size = name.size(withAttributes: attributes)
            if size.width < rect.width - 6 && size.height < rect.height - 4 {
                name.draw(at: CGPoint(x: rect.minX + 4, y: rect.midY - size.height / 2),
                          withAttributes: attributes)
            }
        }

        // In-progress rectangle.
        if let start = dragStart, let current = dragCurrent {
            let rect = NSRect(x: min(start.x, current.x), y: min(start.y, current.y),
                              width: abs(current.x - start.x), height: abs(current.y - start.y))
            let clipped = rect.intersection(screenRect)
            NSColor.controlAccentColor.withAlphaComponent(0.3).setFill()
            clipped.fill()
            NSColor.controlAccentColor.setStroke()
            NSBezierPath(rect: clipped).stroke()
        }

        let hint = "Drag on the display to add a snap area. Click an area to select it."
        let hintAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10),
            .foregroundColor: Theme.Color.textSecondary
        ]
        (hint as NSString).draw(at: CGPoint(x: 18, y: 2), withAttributes: hintAttributes)
    }

    private func rectFor(_ area: SnapArea) -> CGRect {
        let canvas = self.canvas
        return CGRect(x: canvas.minX + canvas.width * area.x,
                      y: canvas.minY + canvas.height * area.y,
                      width: canvas.width * area.width,
                      height: canvas.height * area.height)
    }

    private func normalized(_ point: NSPoint) -> CGPoint {
        let canvas = self.canvas
        return CGPoint(x: min(max((point.x - canvas.minX) / canvas.width, 0), 1),
                       y: min(max((point.y - canvas.minY) / canvas.height, 0), 1))
    }

    override func mouseDown(with event: NSEvent) {
        dragStart = convert(event.locationInWindow, from: nil)
        dragCurrent = dragStart
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        dragCurrent = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            dragStart = nil
            dragCurrent = nil
            needsDisplay = true
        }
        guard let start = dragStart else { return }
        let end = convert(event.locationInWindow, from: nil)
        let distance = hypot(end.x - start.x, end.y - start.y)

        if distance < 6 {
            let point = end
            let hit = areas.reversed().first { rectFor($0).insetBy(dx: -2, dy: -2).contains(point) }
            onSelect?(hit?.id)
            return
        }

        let clipped = NSRect(x: min(start.x, end.x), y: min(start.y, end.y),
                             width: abs(end.x - start.x), height: abs(end.y - start.y))
            .intersection(canvas)
        guard clipped.width > 6, clipped.height > 6 else { return }
        let p1 = normalized(CGPoint(x: clipped.minX, y: clipped.minY))
        let p2 = normalized(CGPoint(x: clipped.maxX, y: clipped.maxY))
        let normalizedRect = CGRect(x: p1.x, y: p1.y,
                                    width: p2.x - p1.x, height: p2.y - p1.y)
        onCreate?(normalizedRect)
    }
}

// MARK: - Settings window

final class SettingsWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {

    private let store = ConfigStore.shared
    private var recorders: [(WindowAction, ShortcutRecorderView)] = []
    private var accessibilityStatus: NSTextField?
    private var gapField: NSTextField?
    private var edgeGapFields: [String: NSTextField] = [:]
    private var uniformGapCheckbox: NSButton?
    private var notchField: NSTextField?

    private let previewView = SnapAreaPreviewView()
    private var areaPopup: NSPopUpButton?
    private var areaNameField: NSTextField?
    private var displayPopup: NSPopUpButton?
    private var orientationPopup: NSPopUpButton?
    private var coordFields: [String: NSTextField] = [:]
    private var selectedAreaID: UUID?

    // Workspace Profiles
    private var workspacePopup: NSPopUpButton?
    private var workspaceSummary: NSTextField?
    private var workspaceEmptyLabel: NSTextField?
    private var workspaceButtons: [NSButton] = []
    private var workspaceLaunchCheckbox: NSButton?
    private var selectedWorkspaceID: UUID?

    // Magnetic Snap
    private var magneticEdgeField: NSTextField?
    private var magneticWindowField: NSTextField?
    private var magneticStrengthSlider: NSSlider?
    private var magneticStrengthLabel: NSTextField?
    private var magneticExcludedLabel: NSTextField?
    private var magneticShowIndicatorCheckbox: NSButton?
    private var magneticEnableCheckbox: NSButton?
    private var magneticAnimateCheckbox: NSButton?
    private var magneticCentersCheckbox: NSButton?
    private var magneticFixedCheckbox: NSButton?

    // Intelligence
    private var intelligenceCooldownField: NSTextField?
    private var intelligenceMinimumConfidenceField: NSTextField?
    private var intelligenceHistoryStack: NSStackView?
    private var intelligenceContextLabel: NSTextField?
    private var intelligenceRulesStack: NSStackView?
    private var intelligenceToggle: NSButton?
    private var intelligenceAutomaticToggle: NSButton?
    private var intelligenceContextToggle: NSButton?

    // Controls that only make sense while their feature is on.
    private var reticleDependentControls: [NSControl] = []
    private var throwDependentControls: [NSControl] = []
    private var mouseDependentControls: [NSControl] = []
    private var animationDependentControls: [NSControl] = []
    private var todoDependentControls: [NSControl] = []
    private var menuBarDependentControls: [NSControl] = []

    // MARK: Sidebar shell

    /// The real settings panes, in sidebar order. Groups mirror the information
    /// architecture: what the app does, where it works, how you drive it.
    enum SettingsPane: Int, CaseIterable {
        case general, appearance, snapAreas, magneticSnap, workspace, intelligence, shortcuts, extras

        var title: String {
            switch self {
            case .general: return "General"
            case .appearance: return "Appearance"
            case .snapAreas: return "Snap Areas"
            case .magneticSnap: return "Magnetic Snap"
            case .workspace: return "Workspace Profiles"
            case .intelligence: return "Intelligence"
            case .shortcuts: return "Keyboard Shortcuts"
            case .extras: return "Extras"
            }
        }

        var group: String {
            switch self {
            case .general, .appearance: return "General"
            case .snapAreas, .magneticSnap: return "Window"
            case .workspace, .intelligence: return "Workspace"
            case .shortcuts: return "Interaction"
            case .extras: return "Advanced"
            }
        }
    }

    private enum SidebarRow {
        case group(String)
        case pane(SettingsPane)
    }

    private var sidebarRows: [SidebarRow] = []
    private var paneViews: [SettingsPane: NSView] = [:]
    private var sidebarTable: NSTableView?
    private let contentContainer = NSView()

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered,
                              defer: false)
        window.title = "Ngotak Settings"
        window.minSize = NSSize(width: 990, height: 600)
        window.isReleasedWhenClosed = false // controller retains the window
        window.setFrameAutosaveName("NgotakSettingsWindow")
        if window.frame.origin == .zero { window.center() }
        super.init(window: window)

        // Build every pane once, as before, so the existing refresh methods
        // keep working; only the visible one is shown.
        paneViews = [
            .general: buildGeneralPane(),
            .appearance: buildAppearancePane(),
            .snapAreas: buildSnapAreasPane(),
            .magneticSnap: buildMagneticSnapPane(),
            .workspace: buildWorkspacePane(),
            .intelligence: buildIntelligencePane(),
            .shortcuts: buildShortcutsPane(),
            .extras: buildExtrasPane()
        ]
        buildShell()
        if let index = CommandLine.arguments.firstIndex(of: "--settings-tab"),
           index + 1 < CommandLine.arguments.count,
           let tab = Int(CommandLine.arguments[index + 1]),
           let pane = SettingsPane(rawValue: tab) {
            select(pane)
        }
        WorkspaceManager.shared.onChange = { [weak self] in
            self?.refreshWorkspaceProfiles()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        refreshAccessibilityStatus()
        refreshRecorders()
        refreshSnapAreas()
        refreshIgnoredAppsLabel()
        refreshAppRules()
        refreshWorkspaceProfiles()
        refreshMagneticSnap()
        refreshIntelligence()
        updateDependentControls()
    }

    /// Enables only the controls that apply to the current feature state.
    private func updateDependentControls() {
        let config = store.config
        reticleDependentControls.forEach { $0.isEnabled = config.reticleEnabled }
        throwDependentControls.forEach { $0.isEnabled = config.throwEnabled }
        mouseDependentControls.forEach { $0.isEnabled = config.mouseTriggersEnabled }
        animationDependentControls.forEach { $0.isEnabled = config.moveAnimationsEnabled }
        todoDependentControls.forEach { $0.isEnabled = config.todoModeEnabled }
        menuBarDependentControls.forEach { $0.isEnabled = !config.hideMenuBarIcon }
    }

    /// Sidebar + content container. Replaces the seven flat top tabs.
    ///
    /// The shell root is frame-based on purpose: the panes' internal Auto Layout
    /// fixes their fitting size, and a window whose content view implies a
    /// fitting size is resized to it by AppKit. Frames keep the user's window
    /// size authoritative; each pane still uses Auto Layout inside its bounds.
    private func buildShell() {
        guard let window, let content = window.contentView else { return }
        content.wantsLayer = true
        content.layer?.backgroundColor = Theme.Color.background.cgColor

        let sidebarWidth = Theme.Spacing.sidebarWidth
        let size = content.bounds.size

        contentContainer.frame = NSRect(x: sidebarWidth + 1, y: 0,
                                        width: max(0, size.width - sidebarWidth - 1),
                                        height: size.height)
        contentContainer.autoresizingMask = [.width, .height]
        content.addSubview(contentContainer)

        for pane in SettingsPane.allCases {
            guard let view = paneViews[pane] else { continue }
            view.translatesAutoresizingMaskIntoConstraints = true
            view.frame = contentContainer.bounds
            view.autoresizingMask = [.width, .height]
            view.isHidden = true
            contentContainer.addSubview(view)
        }

        let table = NSTableView()
        table.headerView = nil
        table.style = .sourceList
        table.rowHeight = 26
        table.intercellSpacing = NSSize(width: 0, height: 1)
        table.backgroundColor = .clear
        table.focusRingType = .none
        table.allowsEmptySelection = false
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("pane"))
        column.width = sidebarWidth
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.dataSource = self
        table.delegate = self

        sidebarRows = []
        var lastGroup = ""
        for pane in SettingsPane.allCases {
            if pane.group != lastGroup {
                sidebarRows.append(.group(pane.group))
                lastGroup = pane.group
            }
            sidebarRows.append(.pane(pane))
        }

        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: sidebarWidth, height: size.height))
        scroll.autoresizingMask = [.height]
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.scrollerStyle = .overlay
        sidebarTable = table
        content.addSubview(scroll)

        let divider = NSBox(frame: NSRect(x: sidebarWidth, y: 0, width: 1, height: size.height))
        divider.autoresizingMask = [.height]
        divider.boxType = .separator
        content.addSubview(divider)

        select(.general)
    }

    private func select(_ pane: SettingsPane) {
        for (candidate, view) in paneViews {
            view.isHidden = candidate != pane
        }
        if let row = sidebarRows.firstIndex(where: {
            if case .pane(let value) = $0 { return value == pane }
            return false
        }) {
            sidebarTable?.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
        updateSidebarSelectionAppearance()
    }

    /// Selects a pane by index. Used by `--snapshot-ui` and `--settings-tab`.
    func selectPaneForSnapshot(_ pane: SettingsPane) {
        select(pane)
    }

    private func updateSidebarSelectionAppearance() {
        guard let table = sidebarTable else { return }
        for row in 0..<sidebarRows.count {
            guard case .pane = sidebarRows[row],
                  let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? NSTableCellView,
                  let label = cell.textField else { continue }
            let selected = table.selectedRow == row
            label.font = selected ? Theme.Font.sidebarSelected : Theme.Font.sidebar
            label.textColor = selected ? .alternateSelectedControlTextColor : Theme.Color.textPrimary
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        sidebarRows.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = NSTableCellView()
        let label = NSTextField(labelWithString: "")
        label.translatesAutoresizingMaskIntoConstraints = false
        label.lineBreakMode = .byTruncatingTail
        cell.addSubview(label)
        cell.textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: Theme.Spacing.s),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -Theme.Spacing.s),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])

        switch sidebarRows[row] {
        case .group(let name):
            label.stringValue = name.uppercased()
            label.font = Theme.Font.groupLabel
            label.textColor = Theme.Color.textTertiary
        case .pane(let pane):
            label.stringValue = pane.title
            label.font = Theme.Font.sidebar
            label.textColor = Theme.Color.textPrimary
        }
        return cell
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        if case .group = sidebarRows[row] { return false }
        return true
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let table = sidebarTable, table.selectedRow >= 0,
              case .pane(let pane) = sidebarRows[table.selectedRow] else { return }
        for (candidate, view) in paneViews {
            view.isHidden = candidate != pane
        }
        updateSidebarSelectionAppearance()
    }

    // MARK: General

    private func buildGeneralPane() -> NSView {
        let container = NSView()

        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        container.addSubview(scrollView)

        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = document

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)

        NSLayoutConstraint.activate([
            document.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: document.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -24)
        ])

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: container.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        stack.addArrangedSubview(extrasHeader("Permissions"))

        let accessibilityRow = NSStackView()
        accessibilityRow.orientation = .horizontal
        accessibilityRow.spacing = 12
        let status = NSTextField(labelWithString: "Accessibility: checking…")
        status.textColor = Theme.Color.textSecondary
        accessibilityStatus = status
        let grantButton = NSButton(title: "Open Accessibility Settings…",
                                   target: self,
                                   action: #selector(openAccessibilitySettings))
        accessibilityRow.addArrangedSubview(status)
        accessibilityRow.addArrangedSubview(grantButton)
        stack.addArrangedSubview(accessibilityRow)

        let note = NSTextField(wrappingLabelWithString:
            "Ngotak needs Accessibility access to move and resize windows of other apps. Grant access in System Settings → Privacy & Security → Accessibility, then relaunch Ngotak if snapping does not work.")
        note.textColor = Theme.Color.textSecondary
        note.preferredMaxLayoutWidth = 600
        stack.addArrangedSubview(note)

        stack.addArrangedSubview(separator())

        stack.addArrangedSubview(extrasHeader("Dragging"))

        let dragCheckbox = NSButton(checkboxWithTitle: "Snap windows by dragging",
                                    target: self,
                                    action: #selector(toggleDragSnap(_:)))
        dragCheckbox.state = store.config.dragToSnapEnabled ? .on : .off
        stack.addArrangedSubview(dragCheckbox)

        let noModifierCheckbox = NSButton(checkboxWithTitle: "Use custom snap areas with no modifier",
                                          target: self,
                                          action: #selector(toggleNoModifierDrag(_:)))
        noModifierCheckbox.state = store.config.dragWithoutModifier ? .on : .off
        stack.addArrangedSubview(noModifierCheckbox)

        let edgeCheckbox = NSButton(checkboxWithTitle: "Snap to screen edges and corners while holding ⌃⌥",
                                    target: self,
                                    action: #selector(toggleEdgeSnap(_:)))
        edgeCheckbox.state = store.config.dragModifiers != 0 ? .on : .off
        stack.addArrangedSubview(edgeCheckbox)

        let dragHint = NSTextField(wrappingLabelWithString:
            "Custom snap areas are configured in the Snap Areas tab. Edge snapping requires the modifier keys.")
        dragHint.textColor = Theme.Color.textSecondary
        dragHint.preferredMaxLayoutWidth = 600
        stack.addArrangedSubview(dragHint)

        let cycleCheckbox = NSButton(checkboxWithTitle: "Cycle sizes when repeating half actions (½ → ⅔ → ⅓)",
                                     target: self,
                                     action: #selector(toggleCycle(_:)))
        cycleCheckbox.state = store.config.cycleHalfSizes ? .on : .off
        stack.addArrangedSubview(cycleCheckbox)

        let cursorCheckbox = NSButton(checkboxWithTitle: "Move the cursor with windows across displays",
                                      target: self,
                                      action: #selector(toggleMoveCursor(_:)))
        cursorCheckbox.state = store.config.moveCursorWithWindow ? .on : .off
        stack.addArrangedSubview(cursorCheckbox)

        let anyShortcutCheckbox = NSButton(checkboxWithTitle: "Allow any shortcut, including keys without modifiers",
                                           target: self,
                                           action: #selector(toggleAllowAnyShortcut(_:)))
        anyShortcutCheckbox.state = store.config.allowAnyShortcut ? .on : .off
        stack.addArrangedSubview(anyShortcutCheckbox)

        let doubleClickCheckbox = NSButton(checkboxWithTitle: "Double-clicking a title bar maximizes or restores",
                                           target: self,
                                           action: #selector(toggleDoubleClickTitleBar(_:)))
        doubleClickCheckbox.state = store.config.doubleClickTitleBar ? .on : .off
        stack.addArrangedSubview(doubleClickCheckbox)

        let loginCheckbox = NSButton(checkboxWithTitle: "Launch Ngotak at login",
                                     target: self,
                                     action: #selector(toggleLaunchAtLogin(_:)))
        loginCheckbox.state = store.config.launchAtLogin ? .on : .off
        stack.addArrangedSubview(loginCheckbox)

        stack.addArrangedSubview(separator())

        // Gaps
        stack.addArrangedSubview(extrasHeader("Gaps"))

        let uniformCheckbox = NSButton(checkboxWithTitle: "Use the same gap on all edges",
                                       target: self,
                                       action: #selector(toggleUniformGaps(_:)))
        uniformCheckbox.state = store.config.useUniformGaps ? .on : .off
        uniformGapCheckbox = uniformCheckbox
        stack.addArrangedSubview(uniformCheckbox)

        let gapRow = NSStackView()
        gapRow.orientation = .horizontal
        gapRow.spacing = 10
        let gapLabel = NSTextField(labelWithString: "Space between windows:")
        let field = NSTextField(string: String(format: "%.0f", store.config.gap))
        field.alignment = .right
        field.target = self
        field.action = #selector(gapChanged)
        field.widthAnchor.constraint(equalToConstant: 64).isActive = true
        gapField = field
        field.setAccessibilityLabel("Space between windows, points")
        let unit = NSTextField(labelWithString: "pt")
        unit.textColor = Theme.Color.textSecondary
        gapRow.addArrangedSubview(gapLabel)
        gapRow.addArrangedSubview(field)
        gapRow.addArrangedSubview(unit)
        stack.addArrangedSubview(gapRow)

        let edgeHeader = NSTextField(labelWithString: "Per-edge gaps (pt):")
        edgeHeader.textColor = Theme.Color.textSecondary
        stack.addArrangedSubview(edgeHeader)

        let edgeRow = NSStackView()
        edgeRow.orientation = .horizontal
        edgeRow.spacing = 8
        for (title, key, value) in [("Left", "left", store.config.gapLeft),
                                    ("Right", "right", store.config.gapRight),
                                    ("Top", "top", store.config.gapTop),
                                    ("Bottom", "bottom", store.config.gapBottom)] {
            let label = NSTextField(labelWithString: title)
            label.textColor = Theme.Color.textSecondary
            let edgeField = NSTextField(string: String(format: "%.0f", value))
            edgeField.alignment = .right
            edgeField.identifier = NSUserInterfaceItemIdentifier(key)
            edgeField.target = self
            edgeField.action = #selector(edgeGapChanged(_:))
            edgeField.widthAnchor.constraint(equalToConstant: 52).isActive = true
            edgeField.isEnabled = !store.config.useUniformGaps
            edgeGapFields[key] = edgeField
            edgeField.setAccessibilityLabel("\(title) gap, points")
            edgeRow.addArrangedSubview(label)
            edgeRow.addArrangedSubview(edgeField)
        }
        stack.addArrangedSubview(edgeRow)

        let notchRow = NSStackView()
        notchRow.orientation = .horizontal
        notchRow.spacing = 10
        let notchLabel = NSTextField(labelWithString: "Extra gap below a notch:")
        let notch = NSTextField(string: String(format: "%.0f", store.config.gapNotch))
        notch.alignment = .right
        notch.target = self
        notch.action = #selector(notchChanged)
        notch.widthAnchor.constraint(equalToConstant: 64).isActive = true
        notchField = notch
        notch.setAccessibilityLabel("Extra gap below a notch, points")
        let notchUnit = NSTextField(labelWithString: "pt")
        notchUnit.textColor = Theme.Color.textSecondary
        notchRow.addArrangedSubview(notchLabel)
        notchRow.addArrangedSubview(notch)
        notchRow.addArrangedSubview(notchUnit)
        stack.addArrangedSubview(notchRow)

        let maximizeGapCheckbox = NSButton(checkboxWithTitle: "Apply gaps to maximized windows",
                                           target: self,
                                           action: #selector(toggleMaximizeGaps(_:)))
        maximizeGapCheckbox.state = store.config.gapsApplyToMaximize ? .on : .off
        stack.addArrangedSubview(maximizeGapCheckbox)

        stack.addArrangedSubview(separator())

        // Ignored apps
        stack.addArrangedSubview(extrasHeader("Ignored Apps"))

        let ignoreHint = NSTextField(wrappingLabelWithString:
            "Drag snapping is disabled for these apps. Add the app currently in front to exclude it.")
        ignoreHint.textColor = Theme.Color.textSecondary
        ignoreHint.preferredMaxLayoutWidth = 600
        stack.addArrangedSubview(ignoreHint)

        let ignoreRow = NSStackView()
        ignoreRow.orientation = .horizontal
        ignoreRow.spacing = 10
        let addIgnore = NSButton(title: "Ignore Frontmost App…",
                                 target: self, action: #selector(ignoreFrontmostApp))
        let clearIgnore = NSButton(title: "Clear List…",
                                   target: self, action: #selector(clearIgnoredApps))
        ignoreRow.addArrangedSubview(addIgnore)
        ignoreRow.addArrangedSubview(clearIgnore)
        stack.addArrangedSubview(ignoreRow)

        let ignoredLabel = NSTextField(labelWithString: "")
        ignoredLabel.font = Theme.Font.secondary
        ignoredLabel.textColor = Theme.Color.textSecondary
        ignoredLabel.identifier = NSUserInterfaceItemIdentifier("ignoredApps")
        ignoredLabel.lineBreakMode = .byTruncatingTail
        ignoredLabel.preferredMaxLayoutWidth = 600
        stack.addArrangedSubview(ignoredLabel)
        refreshIgnoredAppsLabel()

        stack.addArrangedSubview(separator())

        stack.addArrangedSubview(extrasHeader("Configuration"))

        let configRow = NSStackView()
        configRow.orientation = .horizontal
        configRow.spacing = 10
        let export = NSButton(title: "Export…", target: self, action: #selector(exportConfig))
        let importButton = NSButton(title: "Import…", target: self, action: #selector(importConfig))
        configRow.addArrangedSubview(export)
        configRow.addArrangedSubview(importButton)
        stack.addArrangedSubview(configRow)

        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.heightAnchor.constraint(equalToConstant: 8).isActive = true
        stack.addArrangedSubview(spacer)

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.3"
        let footer = NSTextField(labelWithString: "Ngotak \(version) — an independent window manager inspired by Rectangle Pro.")
        footer.textColor = Theme.Color.textTertiary
        footer.font = Theme.Font.secondary
        stack.addArrangedSubview(footer)

        return container
    }

    private func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        box.translatesAutoresizingMaskIntoConstraints = false
        // Legacy rows were designed at 720pt. Keep that as a soft preference so
        // the separator fills wide windows without forcing the window wider.
        let width = box.widthAnchor.constraint(equalToConstant: 720)
        width.priority = .defaultLow
        width.isActive = true
        return box
    }

    // MARK: Extras

    private func extrasHeader(_ text: String) -> NSTextField {
        // All-caps group label, same treatment as the sidebar and card headers.
        GroupLabel(text)
    }

    private func extrasHint(_ text: String) -> NSTextField {
        let hint = NSTextField(wrappingLabelWithString: text)
        hint.font = Theme.Font.secondary
        hint.textColor = Theme.Color.textSecondary
        // Keep a readable measure instead of letting hints run the full pane width.
        hint.preferredMaxLayoutWidth = 600
        return hint
    }

    private func extrasCheckbox(_ title: String, on: Bool,
                                _ action: Selector) -> NSButton {
        let checkbox = NSButton(checkboxWithTitle: title, target: self, action: action)
        checkbox.state = on ? .on : .off
        return checkbox
    }

    // MARK: Workspace Profiles

    private func makeScrollingStack() -> (container: NSView, stack: NSStackView) {
        let container = NSView()
        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        container.addSubview(scrollView)

        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = document

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Theme.Spacing.m
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)

        NSLayoutConstraint.activate([
            document.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: Theme.Spacing.xxl),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: document.trailingAnchor, constant: -Theme.Spacing.xxl),
            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: Theme.Spacing.xl),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -Theme.Spacing.xxl),
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: container.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return (container, stack)
    }

    private func buildWorkspacePane() -> NSView {
        let (container, stack) = makeScrollingStack()
        stack.addArrangedSubview(extrasHeader("Workspace Profiles"))
        stack.addArrangedSubview(extrasHint(
            "Save the current arrangement of accessible windows and restore it later. Geometry is stored relative to each display, so profiles survive resolution changes. Applying a profile never launches apps unless you enable it below."))

        let selectionRow = NSStackView()
        selectionRow.orientation = .horizontal
        selectionRow.spacing = 10
        let popup = NSPopUpButton()
        popup.target = self
        popup.action = #selector(workspaceSelectionChanged)
        popup.widthAnchor.constraint(equalToConstant: 280).isActive = true
        workspacePopup = popup
        popup.setAccessibilityLabel("Workspace profile")
        selectionRow.addArrangedSubview(NSTextField(labelWithString: "Profile:"))
        selectionRow.addArrangedSubview(popup)
        stack.addArrangedSubview(selectionRow)

        let summary = NSTextField(labelWithString: "")
        summary.textColor = Theme.Color.textSecondary
        summary.font = Theme.Font.secondary
        summary.preferredMaxLayoutWidth = 600
        workspaceSummary = summary
        stack.addArrangedSubview(summary)

        let saveRow = NSStackView()
        saveRow.orientation = .horizontal
        saveRow.spacing = 8
        let save = NSButton(title: "Save Current Workspace…",
                            target: self, action: #selector(saveWorkspaceProfile))
        save.toolTip = "Capture the position and size of every accessible window."
        saveRow.addArrangedSubview(save)
        let apply = NSButton(title: "Apply", target: self, action: #selector(applyWorkspaceProfile))
        apply.toolTip = "Move the matched windows to their saved positions."
        saveRow.addArrangedSubview(apply)
        workspaceButtons.append(apply)
        stack.addArrangedSubview(saveRow)

        let editRow = NSStackView()
        editRow.orientation = .horizontal
        editRow.spacing = 8
        for (title, action, tip) in [
            ("Rename…", #selector(renameWorkspaceProfile), "Change the profile name."),
            ("Duplicate", #selector(duplicateWorkspaceProfile), "Create an editable copy."),
            ("Delete", #selector(deleteWorkspaceProfile), "Remove this profile.")
        ] {
            let button = NSButton(title: title, target: self, action: action)
            button.toolTip = tip
            editRow.addArrangedSubview(button)
            workspaceButtons.append(button)
        }
        stack.addArrangedSubview(editRow)

        let importRow = NSStackView()
        importRow.orientation = .horizontal
        importRow.spacing = 8
        let importButton = NSButton(title: "Import…", target: self, action: #selector(importWorkspaceProfiles))
        importButton.toolTip = "Import a workspaces.json file exported by Ngotak."
        let exportButton = NSButton(title: "Export…", target: self, action: #selector(exportWorkspaceProfiles))
        exportButton.toolTip = "Export all workspace profiles as a JSON file."
        importRow.addArrangedSubview(importButton)
        importRow.addArrangedSubview(exportButton)
        stack.addArrangedSubview(importRow)

        let launch = NSButton(checkboxWithTitle: "Launch missing applications when applying a profile",
                              target: self, action: #selector(toggleWorkspaceLaunchApps))
        launch.toolTip = "Off by default. When on, Ngotak asks macOS to open apps named in the profile; windows appear as the apps finish launching."
        workspaceLaunchCheckbox = launch
        stack.addArrangedSubview(launch)

        let empty = NSTextField(wrappingLabelWithString:
            "No profiles yet. Save the current workspace to create one; the starter profiles appear on first launch.")
        empty.textColor = Theme.Color.textSecondary
        empty.preferredMaxLayoutWidth = 600
        workspaceEmptyLabel = empty
        stack.addArrangedSubview(empty)

        refreshWorkspaceProfiles()
        return container
    }

    // MARK: Magnetic Snap

    private func buildMagneticSnapPane() -> NSView {
        let (container, stack) = makeScrollingStack()
        stack.addArrangedSubview(extrasHeader("Magnetic Snap"))
        stack.addArrangedSubview(extrasHint(
            "While dragging a window with no modifier, pull it towards display edges, screen centers and other windows. The preview shows the target; the window snaps when you release. This is separate from custom snap areas and ⌃⌥ edge snapping."))

        let enable = NSButton(checkboxWithTitle: "Enable Magnetic Snap",
                              target: self, action: #selector(toggleMagneticSnap))
        enable.state = store.config.magneticSnap.enabled ? .on : .off
        enable.toolTip = "Disable this to leave existing drag snapping untouched."
        magneticEnableCheckbox = enable
        stack.addArrangedSubview(enable)

        let edgeRow = NSStackView()
        edgeRow.orientation = .horizontal
        edgeRow.spacing = 10
        let edgeLabel = NSTextField(labelWithString: "Display edge distance:")
        let edge = NSTextField(string: String(format: "%.0f", store.config.magneticSnap.displayEdgeDistance))
        edge.alignment = .right
        edge.target = self
        edge.action = #selector(magneticEdgeDistanceChanged)
        edge.widthAnchor.constraint(equalToConstant: 64).isActive = true
        edge.toolTip = "How close a window edge must be to a display edge, in points."
        magneticEdgeField = edge
        edge.setAccessibilityLabel("Display edge distance, points")
        let edgeUnit = NSTextField(labelWithString: "pt")
        edgeUnit.textColor = Theme.Color.textSecondary
        edgeRow.addArrangedSubview(edgeLabel)
        edgeRow.addArrangedSubview(edge)
        edgeRow.addArrangedSubview(edgeUnit)
        stack.addArrangedSubview(edgeRow)

        let windowRow = NSStackView()
        windowRow.orientation = .horizontal
        windowRow.spacing = 10
        let windowLabel = NSTextField(labelWithString: "Window-to-window distance:")
        let window = NSTextField(string: String(format: "%.0f", store.config.magneticSnap.windowDistance))
        window.alignment = .right
        window.target = self
        window.action = #selector(magneticWindowDistanceChanged)
        window.widthAnchor.constraint(equalToConstant: 64).isActive = true
        window.toolTip = "How close another window's edge or center must be, in points."
        magneticWindowField = window
        window.setAccessibilityLabel("Window-to-window distance, points")
        let windowUnit = NSTextField(labelWithString: "pt")
        windowUnit.textColor = Theme.Color.textSecondary
        windowRow.addArrangedSubview(windowLabel)
        windowRow.addArrangedSubview(window)
        windowRow.addArrangedSubview(windowUnit)
        stack.addArrangedSubview(windowRow)

        let strengthRow = NSStackView()
        strengthRow.orientation = .horizontal
        strengthRow.spacing = 10
        let strengthLabel = NSTextField(labelWithString: "Snap strength:")
        strengthLabel.textColor = Theme.Color.textSecondary
        let strength = NSSlider(value: store.config.magneticSnap.strength,
                                minValue: 0, maxValue: 1,
                                target: self, action: #selector(magneticStrengthChanged(_:)))
        strength.widthAnchor.constraint(equalToConstant: 180).isActive = true
        strength.toolTip = "Scales the enter distance: 0 uses half the configured distance, 1 uses all of it."
        magneticStrengthSlider = strength
        strength.setAccessibilityLabel("Snap strength, percent")
        let strengthValue = NSTextField(labelWithString:
            String(format: "%.0f%%", store.config.magneticSnap.strength * 100))
        strengthValue.textColor = Theme.Color.textSecondary
        magneticStrengthLabel = strengthValue
        strengthRow.addArrangedSubview(strengthLabel)
        strengthRow.addArrangedSubview(strength)
        strengthRow.addArrangedSubview(strengthValue)
        stack.addArrangedSubview(strengthRow)

        let animate = NSButton(checkboxWithTitle: "Animate the snap",
                               target: self, action: #selector(toggleMagneticAnimate))
        animate.state = store.config.magneticSnap.animate ? .on : .off
        animate.toolTip = "Uses the global move animation duration."
        magneticAnimateCheckbox = animate
        stack.addArrangedSubview(animate)

        let indicator = NSButton(checkboxWithTitle: "Show the snap preview",
                                 target: self, action: #selector(toggleMagneticIndicator))
        indicator.state = store.config.magneticSnap.showIndicator ? .on : .off
        indicator.toolTip = "Hide the preview if you only want the final snap."
        magneticShowIndicatorCheckbox = indicator
        stack.addArrangedSubview(indicator)

        let centers = NSButton(checkboxWithTitle: "Include screen and window centers",
                               target: self, action: #selector(toggleMagneticCenters))
        centers.state = store.config.magneticSnap.includeCenters ? .on : .off
        magneticCentersCheckbox = centers
        stack.addArrangedSubview(centers)

        let fixed = NSButton(checkboxWithTitle: "Ignore windows that cannot be resized",
                             target: self, action: #selector(toggleMagneticFixedSize))
        fixed.state = store.config.magneticSnap.excludeFixedSizeWindows ? .on : .off
        fixed.toolTip = "Dialogs and panels often report a fixed size; ignoring them avoids noisy guides."
        magneticFixedCheckbox = fixed
        stack.addArrangedSubview(fixed)

        stack.addArrangedSubview(separator())
        stack.addArrangedSubview(extrasHeader("Excluded Applications"))
        stack.addArrangedSubview(extrasHint(
            "Magnetic Snap ignores these apps. Existing keyboard shortcuts and custom snap areas still work for them."))
        let excludeRow = NSStackView()
        excludeRow.orientation = .horizontal
        excludeRow.spacing = 8
        let addExclude = NSButton(title: "Exclude Frontmost App…",
                                  target: self, action: #selector(excludeFrontmostFromMagnetic))
        let clearExclude = NSButton(title: "Clear Excluded Apps",
                                    target: self, action: #selector(clearMagneticExclusions))
        excludeRow.addArrangedSubview(addExclude)
        excludeRow.addArrangedSubview(clearExclude)
        stack.addArrangedSubview(excludeRow)

        let excluded = NSTextField(labelWithString: "")
        excluded.textColor = Theme.Color.textSecondary
        excluded.font = Theme.Font.secondary
        excluded.lineBreakMode = .byTruncatingTail
        excluded.preferredMaxLayoutWidth = 600
        magneticExcludedLabel = excluded
        stack.addArrangedSubview(excluded)

        refreshMagneticSnap()
        return container
    }

    // MARK: Intelligence

    private func buildIntelligencePane() -> NSView {
        let (container, stack) = makeScrollingStack()
        stack.addArrangedSubview(extrasHeader("Ngotak Intelligence"))
        stack.addArrangedSubview(extrasHint(
            "Local, rule-based workspace suggestions. Nothing leaves this Mac and Ngotak never moves windows without an explicit Apply. Context detection only records bundle identifiers and app activation events."))

        let enable = NSButton(checkboxWithTitle: "Enable Intelligence",
                              target: self, action: #selector(toggleIntelligence))
        enable.state = store.config.intelligence.enabled ? .on : .off
        intelligenceToggle = enable
        stack.addArrangedSubview(enable)

        let automatic = NSButton(checkboxWithTitle: "Show automatic layout suggestions",
                                 target: self, action: #selector(toggleIntelligenceAutomatic))
        automatic.state = store.config.intelligence.automaticSuggestions ? .on : .off
        automatic.toolTip = "Suggestions are still recommendation-only; Apply always requires a click."
        intelligenceAutomaticToggle = automatic
        stack.addArrangedSubview(automatic)

        let context = NSButton(checkboxWithTitle: "Detect application context",
                               target: self, action: #selector(toggleIntelligenceContext))
        context.state = store.config.intelligence.contextDetectionEnabled ? .on : .off
        context.toolTip = "Uses NSWorkspace activation notifications. No screenshots, keystrokes or document contents are read."
        intelligenceContextToggle = context
        stack.addArrangedSubview(context)

        let contextLabel = NSTextField(labelWithString: "")
        contextLabel.textColor = Theme.Color.textSecondary
        contextLabel.font = Theme.Font.secondary
        intelligenceContextLabel = contextLabel
        stack.addArrangedSubview(contextLabel)

        let cooldownRow = NSStackView()
        cooldownRow.orientation = .horizontal
        cooldownRow.spacing = 10
        let cooldownLabel = NSTextField(labelWithString: "Automatic suggestion cooldown:")
        let cooldown = NSTextField(string: String(format: "%.0f", store.config.intelligence.cooldown))
        cooldown.alignment = .right
        cooldown.target = self
        cooldown.action = #selector(intelligenceCooldownChanged)
        cooldown.widthAnchor.constraint(equalToConstant: 80).isActive = true
        intelligenceCooldownField = cooldown
        cooldown.setAccessibilityLabel("Automatic suggestion cooldown, seconds")
        let cooldownUnit = NSTextField(labelWithString: "seconds")
        cooldownUnit.textColor = Theme.Color.textSecondary
        cooldownRow.addArrangedSubview(cooldownLabel)
        cooldownRow.addArrangedSubview(cooldown)
        cooldownRow.addArrangedSubview(cooldownUnit)
        stack.addArrangedSubview(cooldownRow)

        let confidenceRow = NSStackView()
        confidenceRow.orientation = .horizontal
        confidenceRow.spacing = 10
        let confidenceLabel = NSTextField(labelWithString: "Minimum confidence:")
        let confidence = NSTextField(string: String(format: "%.0f", store.config.intelligence.minimumConfidence * 100))
        confidence.alignment = .right
        confidence.target = self
        confidence.action = #selector(intelligenceMinimumConfidenceChanged)
        confidence.widthAnchor.constraint(equalToConstant: 60).isActive = true
        intelligenceMinimumConfidenceField = confidence
        confidence.setAccessibilityLabel("Minimum suggestion confidence, percent")
        let confidenceUnit = NSTextField(labelWithString: "%")
        confidenceUnit.textColor = Theme.Color.textSecondary
        confidenceRow.addArrangedSubview(confidenceLabel)
        confidenceRow.addArrangedSubview(confidence)
        confidenceRow.addArrangedSubview(confidenceUnit)
        stack.addArrangedSubview(confidenceRow)

        let actionRow = NSStackView()
        actionRow.orientation = .horizontal
        actionRow.spacing = 8
        let suggest = NSButton(title: "Suggest Now", target: self, action: #selector(suggestNow))
        suggest.toolTip = "Evaluate the current context immediately, ignoring the cooldown."
        let clear = NSButton(title: "Clear Suggestion History",
                             target: self, action: #selector(clearIntelligenceHistory))
        actionRow.addArrangedSubview(suggest)
        actionRow.addArrangedSubview(clear)
        stack.addArrangedSubview(actionRow)

        let refreshContext = NSButton(title: "Refresh Context", target: self, action: #selector(refreshIntelligence))
        refreshContext.bezelStyle = .rounded
        stack.addArrangedSubview(refreshContext)

        stack.addArrangedSubview(separator())
        stack.addArrangedSubview(extrasHeader("Rules"))
        stack.addArrangedSubview(extrasHint(
            "Rules are stored in config.json. Each rule lists app groups (at least one app per group), a priority and target fractions; user-defined rules use the same format."))
        let rulesStack = NSStackView()
        rulesStack.orientation = .vertical
        rulesStack.spacing = 6
        intelligenceRulesStack = rulesStack
        stack.addArrangedSubview(rulesStack)
        refreshIntelligenceRules()

        stack.addArrangedSubview(separator())
        stack.addArrangedSubview(extrasHeader("Suggestion History"))
        let historyStack = NSStackView()
        historyStack.orientation = .vertical
        historyStack.spacing = 4
        intelligenceHistoryStack = historyStack
        stack.addArrangedSubview(historyStack)

        refreshIntelligence()
        return container
    }

    private func buildAppearancePane() -> NSView {
        let (container, stack) = makeScrollingStack()

        // Reticle
        stack.addArrangedSubview(extrasHeader("Reticle"))
        stack.addArrangedSubview(extrasHint(
            "While dragging a window, show a full-screen grid of snappable zones. Drop the window on a zone to snap it."))
        stack.addArrangedSubview(extrasCheckbox("Show reticle grid while dragging",
                                               on: store.config.reticleEnabled,
                                               #selector(toggleReticleEnabled)))

        let gridRow = NSStackView()
        gridRow.orientation = .horizontal
        gridRow.spacing = 10
        let gridLabel = NSTextField(labelWithString: "Grid:")
        gridLabel.textColor = Theme.Color.textSecondary
        let gridPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        for mode in ReticleGrid.allCases {
            gridPopup.addItem(withTitle: mode.title)
        }
        if let index = ReticleGrid.allCases.firstIndex(of: store.config.reticleGrid) {
            gridPopup.selectItem(at: index)
        }
        gridPopup.target = self
        gridPopup.action = #selector(reticleGridChanged(_:))
        gridPopup.setAccessibilityLabel("Reticle grid")
        gridRow.addArrangedSubview(gridLabel)
        gridRow.addArrangedSubview(gridPopup)
        stack.addArrangedSubview(gridRow)

        let reticleModifier = extrasCheckbox("Reticle requires the drag modifier (⌃⌥) to be held",
                                             on: store.config.reticleRequiresModifier,
                                             #selector(toggleReticleModifier))
        stack.addArrangedSubview(reticleModifier)

        let opacityRow = NSStackView()
        opacityRow.orientation = .horizontal
        opacityRow.spacing = 10
        let opacityLabel = NSTextField(labelWithString: "Overlay opacity:")
        opacityLabel.textColor = Theme.Color.textSecondary
        let opacitySlider = NSSlider(value: store.config.reticleOpacity, minValue: 0.05, maxValue: 1.0,
                                     target: self, action: #selector(reticleOpacityChanged(_:)))
        opacitySlider.widthAnchor.constraint(equalToConstant: 180).isActive = true
        opacitySlider.setAccessibilityLabel("Overlay opacity, percent")
        opacityRow.addArrangedSubview(opacityLabel)
        opacityRow.addArrangedSubview(opacitySlider)
        stack.addArrangedSubview(opacityRow)
        reticleDependentControls = [gridPopup, reticleModifier, opacitySlider]

        stack.addArrangedSubview(separator())

        // Menu bar icon
        stack.addArrangedSubview(extrasHeader("Menu Bar Icon"))
        stack.addArrangedSubview(extrasHint(
            "Choose how the menu bar icon looks. If hidden, Ngotak is still running — relaunch it from Finder (or open Settings from System Settings) to bring the window back."))
        stack.addArrangedSubview(extrasCheckbox("Hide the menu bar icon",
                                               on: store.config.hideMenuBarIcon,
                                               #selector(toggleHideMenuBarIcon)))
        let styleRow = NSStackView()
        styleRow.orientation = .horizontal
        styleRow.spacing = 10
        let styleLabel = NSTextField(labelWithString: "Style:")
        styleLabel.textColor = Theme.Color.textSecondary
        let stylePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        for style in MenuBarIconStyle.allCases {
            stylePopup.addItem(withTitle: style.title)
        }
        if let index = MenuBarIconStyle.allCases.firstIndex(of: store.config.menuBarIconStyle) {
            stylePopup.selectItem(at: index)
        }
        stylePopup.target = self
        stylePopup.action = #selector(menuBarIconStyleChanged(_:))
        stylePopup.setAccessibilityLabel("Menu bar icon style")
        styleRow.addArrangedSubview(styleLabel)
        styleRow.addArrangedSubview(stylePopup)
        let sizeSlider = NSSlider(value: store.config.menuBarIconSize, minValue: 10, maxValue: 28,
                                  target: self, action: #selector(menuBarIconSizeChanged(_:)))
        sizeSlider.widthAnchor.constraint(equalToConstant: 140).isActive = true
        sizeSlider.setAccessibilityLabel("Menu bar icon size, points")
        iconSizeLabel = NSTextField(labelWithString: String(format: "%.0f pt", store.config.menuBarIconSize))
        iconSizeLabel?.textColor = Theme.Color.textSecondary
        styleRow.addArrangedSubview(iconSizeLabel!)
        styleRow.addArrangedSubview(sizeSlider)
        stack.addArrangedSubview(styleRow)
        menuBarDependentControls = [stylePopup, sizeSlider, iconSizeLabel!]

        return container
    }

    private func buildExtrasPane() -> NSView {
        let container = NSView()

        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        container.addSubview(scrollView)

        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = document

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)

        NSLayoutConstraint.activate([
            document.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: document.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -24)
        ])

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: container.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        // Throw
        stack.addArrangedSubview(extrasHeader("Window Throw"))
        stack.addArrangedSubview(extrasHint(
            "Flick a window horizontally and it throws to the display on that side. Slower flicks snap; fast flicks throw."))
        stack.addArrangedSubview(extrasCheckbox("Throw windows between displays",
                                               on: store.config.throwEnabled,
                                               #selector(toggleThrowEnabled)))

        let thresholdRow = NSStackView()
        thresholdRow.orientation = .horizontal
        thresholdRow.spacing = 10
        let thresholdLabel = NSTextField(labelWithString: "Flick velocity threshold:")
        thresholdLabel.textColor = Theme.Color.textSecondary
        let thresholdField = NSTextField(string: String(format: "%.0f", store.config.throwVelocityThreshold))
        thresholdField.alignment = .right
        thresholdField.target = self
        thresholdField.action = #selector(throwThresholdChanged(_:))
        thresholdField.widthAnchor.constraint(equalToConstant: 80).isActive = true
        thresholdField.setAccessibilityLabel("Flick velocity threshold, points per second")
        let thresholdUnit = NSTextField(labelWithString: "pt/s")
        thresholdUnit.textColor = Theme.Color.textSecondary
        thresholdRow.addArrangedSubview(thresholdLabel)
        thresholdRow.addArrangedSubview(thresholdField)
        thresholdRow.addArrangedSubview(thresholdUnit)
        stack.addArrangedSubview(thresholdRow)

        let longThrow = extrasCheckbox("Hold ⌘ on release to keep the window's size and position (long throw)",
                                       on: store.config.longThrowModifier,
                                       #selector(toggleLongThrow))
        stack.addArrangedSubview(longThrow)
        let haptic = extrasCheckbox("Haptic feedback when a throw lands",
                                    on: store.config.throwHaptic,
                                    #selector(toggleThrowHaptic))
        stack.addArrangedSubview(haptic)
        throwDependentControls = [thresholdField, longThrow, haptic]

        stack.addArrangedSubview(separator())

        // Mouse triggers
        stack.addArrangedSubview(extrasHeader("Mouse Triggers"))
        stack.addArrangedSubview(extrasHint(
            "Mouse buttons and modifier-only combos can trigger actions. Mouse button shortcuts are stored in config.json (mouseButton); modifier-only combos map their raw modifier bits to an action in modifierOnlyTriggers."))
        stack.addArrangedSubview(extrasCheckbox("Enable mouse triggers",
                                               on: store.config.mouseTriggersEnabled,
                                               #selector(toggleMouseTriggers)))
        let rightClick = extrasCheckbox("Right-click triggers its shortcut",
                                        on: store.config.rightClickTriggerEnabled,
                                        #selector(toggleRightClickTrigger))
        stack.addArrangedSubview(rightClick)
        let modifierOnly = extrasCheckbox("Modifier-only combinations trigger actions",
                                          on: store.config.modifierOnlyEnabled,
                                          #selector(toggleModifierOnly))
        stack.addArrangedSubview(modifierOnly)
        let delayRow = NSStackView()
        delayRow.orientation = .horizontal
        delayRow.spacing = 10
        let delayLabel = NSTextField(labelWithString: "Hold time before a combo fires:")
        delayLabel.textColor = Theme.Color.textSecondary
        let delayField = NSTextField(string: String(format: "%.2f", store.config.modifierOnlyDelay))
        delayField.alignment = .right
        delayField.target = self
        delayField.action = #selector(modifierOnlyDelayChanged(_:))
        delayField.widthAnchor.constraint(equalToConstant: 80).isActive = true
        delayField.setAccessibilityLabel("Hold time before a combo fires, seconds")
        let delayUnit = NSTextField(labelWithString: "s")
        delayUnit.textColor = Theme.Color.textSecondary
        delayRow.addArrangedSubview(delayLabel)
        delayRow.addArrangedSubview(delayField)
        delayRow.addArrangedSubview(delayUnit)
        stack.addArrangedSubview(delayRow)
        mouseDependentControls = [rightClick, modifierOnly, delayField]

        stack.addArrangedSubview(separator())

        // Displays
        stack.addArrangedSubview(extrasHeader("Displays"))
        stack.addArrangedSubview(extrasHint(
            "Zones normally apply to the display the window is on. Spanning treats every connected display as one large desktop, so “Right Half” etc. cover all screens."))
        stack.addArrangedSubview(extrasCheckbox("Treat all displays as one",
                                               on: store.config.treatAllDisplaysAsOne,
                                               #selector(toggleTreatAllDisplaysAsOne)))

        let animRow = NSStackView()
        animRow.orientation = .horizontal
        animRow.spacing = 10
        let animCheckbox = NSButton(checkboxWithTitle: "Animate window moves",
                                    target: self,
                                    action: #selector(toggleMoveAnimations))
        animCheckbox.state = store.config.moveAnimationsEnabled ? .on : .off
        let durationLabel = NSTextField(labelWithString: "Duration:")
        durationLabel.textColor = Theme.Color.textSecondary
        let durationField = NSTextField(string: String(format: "%.2f", store.config.moveAnimationDuration))
        durationField.alignment = .right
        durationField.target = self
        durationField.action = #selector(moveAnimationDurationChanged(_:))
        durationField.widthAnchor.constraint(equalToConstant: 60).isActive = true
        durationField.setAccessibilityLabel("Window move animation duration, seconds")
        let durationUnit = NSTextField(labelWithString: "s")
        durationUnit.textColor = Theme.Color.textSecondary
        animRow.addArrangedSubview(animCheckbox)
        animRow.addArrangedSubview(durationLabel)
        animRow.addArrangedSubview(durationField)
        animRow.addArrangedSubview(durationUnit)
        stack.addArrangedSubview(animRow)
        animationDependentControls = [durationField]

        // Spaces
        stack.addArrangedSubview(separator())
        stack.addArrangedSubview(extrasHeader("Spaces"))
        stack.addArrangedSubview(extrasHint(
            "Move Window to Space 1…10 uses the private CGS API. Next/Previous Space use ⌃← / ⌃→; make sure the Mission Control “Move left/right a space” shortcuts are enabled in System Settings → Keyboard → Keyboard Shortcuts."))

        stack.addArrangedSubview(separator())

        // Todo mode
        stack.addArrangedSubview(extrasHeader("Todo Mode"))
        stack.addArrangedSubview(extrasHint(
            "Todo Mode docks the todo list to a screen edge as a persistent sidebar. Open it from the menu bar icon → Todo List. In Todo mode, stashing a window files its title in this list."))
        stack.addArrangedSubview(extrasCheckbox("Todo mode: sidebar attached to a screen edge",
                                               on: store.config.todoModeEnabled,
                                               #selector(toggleTodoMode)))
        let sideRow = NSStackView()
        sideRow.orientation = .horizontal
        sideRow.spacing = 10
        let sideLabel = NSTextField(labelWithString: "Sidebar edge:")
        sideLabel.textColor = Theme.Color.textSecondary
        let sidePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        for position in SidebarPosition.allCases {
            sidePopup.addItem(withTitle: position.title)
        }
        if let index = SidebarPosition.allCases.firstIndex(of: store.config.todoSidebarPosition) {
            sidePopup.selectItem(at: index)
        }
        sidePopup.target = self
        sidePopup.action = #selector(todoPositionChanged(_:))
        sidePopup.setAccessibilityLabel("Todo sidebar edge")
        sideRow.addArrangedSubview(sideLabel)
        sideRow.addArrangedSubview(sidePopup)
        let widthLabel = NSTextField(labelWithString: "Width:")
        widthLabel.textColor = Theme.Color.textSecondary
        let widthField = NSTextField(string: String(format: "%.0f", store.config.todoSidebarWidth))
        widthField.alignment = .right
        widthField.target = self
        widthField.action = #selector(todoWidthChanged(_:))
        widthField.widthAnchor.constraint(equalToConstant: 80).isActive = true
        widthField.setAccessibilityLabel("Todo sidebar width, points")
        let widthUnit = NSTextField(labelWithString: "pt")
        widthUnit.textColor = Theme.Color.textSecondary
        sideRow.addArrangedSubview(widthLabel)
        sideRow.addArrangedSubview(widthField)
        sideRow.addArrangedSubview(widthUnit)
        stack.addArrangedSubview(sideRow)

        let todoAutoHide = extrasCheckbox("In Todo mode, stashing a window also files it in the todo list",
                                          on: store.config.todoAutoHideStashed,
                                          #selector(toggleTodoAutoHide))
        stack.addArrangedSubview(todoAutoHide)
        todoDependentControls = [sidePopup, widthField, todoAutoHide]

        stack.addArrangedSubview(separator())

        // App rules
        stack.addArrangedSubview(extrasHeader("App Rules"))
        stack.addArrangedSubview(extrasHint(
            "Snap a window automatically when one of these apps opens it. Add the app currently in front, then choose the action."))
        let addRule = NSButton(title: "Add Frontmost App…", target: self, action: #selector(addAppRule))
        stack.addArrangedSubview(addRule)

        let rulesStack = NSStackView()
        rulesStack.orientation = .vertical
        rulesStack.spacing = 6
        rulesStack.identifier = NSUserInterfaceItemIdentifier("appRulesList")
        appRulesStack = rulesStack
        stack.addArrangedSubview(rulesStack)
        refreshAppRules()

        return container
    }

    @objc private func toggleHideMenuBarIcon(_ sender: NSButton) {
        store.update { $0.hideMenuBarIcon = sender.state == .on }
        updateDependentControls()
    }

    @objc private func menuBarIconStyleChanged(_ sender: NSPopUpButton) {
        let styles = MenuBarIconStyle.allCases
        let index = min(max(sender.indexOfSelectedItem, 0), styles.count - 1)
        store.update { $0.menuBarIconStyle = styles[index] }
    }

    @objc private func menuBarIconSizeChanged(_ sender: NSSlider) {
        let value = Double(sender.doubleValue)
        store.update { $0.menuBarIconSize = value }
        iconSizeLabel?.stringValue = String(format: "%.0f pt", value)
    }

    // MARK: App Rules

    private func appRulesList() -> NSStackView? {
        appRulesStack
    }

    private func refreshAppRules() {
        guard let rulesStack = appRulesList() else { return }
        rulesStack.subviews.forEach { $0.removeFromSuperview() }

        let actions: [WindowAction] = [.restore] + WindowAction.allCases.filter { $0 != .restore }
        for (index, rule) in store.config.appRules.enumerated() {
            let row = NSStackView()
            row.orientation = .horizontal
            row.spacing = 10

            let name = NSTextField(labelWithString: rule.appName.isEmpty ? rule.bundleID : rule.appName)
            name.widthAnchor.constraint(equalToConstant: 150).isActive = true

            let popup = NSPopUpButton(frame: .zero, pullsDown: false)
            popup.addItem(withTitle: "None")
            for action in actions {
                popup.addItem(withTitle: action.title)
            }
            if let chosen = rule.snapOnOpenAction,
               let chosenIndex = actions.firstIndex(of: chosen) {
                popup.selectItem(at: chosenIndex + 1)
            } else {
                popup.selectItem(at: 0)
            }
            popup.target = self
            popup.action = #selector(appRuleActionChanged(_:))
            popup.tag = index

            let snapCheckbox = NSButton(checkboxWithTitle: "Snap on open",
                                        target: self,
                                        action: #selector(appRuleSnapChanged(_:)))
            snapCheckbox.state = rule.snapOnOpen ? .on : .off
            snapCheckbox.tag = index

            let remove = NSButton(title: "Remove", target: self, action: #selector(removeAppRule(_:)))
            remove.tag = index

            row.addArrangedSubview(name)
            row.addArrangedSubview(popup)
            row.addArrangedSubview(snapCheckbox)
            row.addArrangedSubview(remove)
            rulesStack.addArrangedSubview(row)
        }

        if store.config.appRules.isEmpty {
            let empty = NSTextField(labelWithString: "No app rules yet.")
            empty.textColor = Theme.Color.textSecondary
            empty.font = Theme.Font.secondary
            rulesStack.addArrangedSubview(empty)
        }
    }

    @objc private func addAppRule() {
        guard let frontmost = NSWorkspace.shared.frontmostApplication,
              let bundleID = frontmost.bundleIdentifier,
              !store.config.appRules.contains(where: { $0.bundleID == bundleID }) else { return }
        let name = frontmost.localizedName ?? bundleID
        store.update { config in
            config.appRules.append(AppRule(bundleID: bundleID,
                                           appName: name,
                                           snapOnOpen: true,
                                           snapOnOpenAction: .leftHalf))
        }
        refreshAppRules()
    }

    @objc private func appRuleActionChanged(_ sender: NSPopUpButton) {
        let index = sender.tag
        guard index < store.config.appRules.count else { return }
        let actions: [WindowAction] = [.restore] + WindowAction.allCases.filter { $0 != .restore }
        let chosenIndex = sender.indexOfSelectedItem - 1
        let action = chosenIndex >= 0 && chosenIndex < actions.count ? actions[chosenIndex] : nil
        store.update { config in
            config.appRules[index].snapOnOpenAction = action
            if action != nil {
                config.appRules[index].snapOnOpenAreaID = nil
                config.appRules[index].snapOnOpen = true
            }
        }
    }

    @objc private func appRuleSnapChanged(_ sender: NSButton) {
        let index = sender.tag
        guard index < store.config.appRules.count else { return }
        store.update { config in
            config.appRules[index].snapOnOpen = sender.state == .on
        }
    }

    @objc private func removeAppRule(_ sender: NSButton) {
        let index = sender.tag
        guard index < store.config.appRules.count else { return }
        store.update { config in
            config.appRules.remove(at: index)
        }
        refreshAppRules()
    }

    private var appRulesStack: NSStackView?
    private var iconSizeLabel: NSTextField?

    // MARK: Shortcuts

    private func buildShortcutsPane() -> NSView {
        let container = NSView()

        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        container.addSubview(scrollView)

        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = document

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)

        NSLayoutConstraint.activate([
            document.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -20)
        ])

        for category in ActionCategory.allCases {
            let header = NSTextField(labelWithString: category.rawValue.uppercased())
            header.font = .systemFont(ofSize: 10, weight: .bold)
            header.textColor = Theme.Color.textSecondary
            stack.addArrangedSubview(header)
            for action in category.actions {
                stack.addArrangedSubview(makeShortcutRow(action))
            }
            stack.setCustomSpacing(18, after: header)
        }

        let resetButton = NSButton(title: "Restore Default Shortcuts",
                                   target: self,
                                   action: #selector(resetShortcuts))
        stack.addArrangedSubview(resetButton)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: container.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        return container
    }

    private func makeShortcutRow(_ action: WindowAction) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12

        let label = NSTextField(labelWithString: action.title)
        label.widthAnchor.constraint(equalToConstant: 280).isActive = true

        let recorder = ShortcutRecorderView(shortcut: store.shortcut(for: action))
        recorder.onChange = { [weak self] shortcut in
            ConfigStore.shared.setShortcut(shortcut, for: action)
            self?.refreshRecorders()
        }
        recorders.append((action, recorder))

        let clear = NSButton(title: "Clear", target: self, action: #selector(clearShortcut(_:)))
        clear.bezelStyle = .rounded
        clear.controlSize = .small
        clear.identifier = NSUserInterfaceItemIdentifier(action.rawValue)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        row.addArrangedSubview(label)
        row.addArrangedSubview(recorder)
        row.addArrangedSubview(clear)
        row.addArrangedSubview(spacer)

        row.heightAnchor.constraint(equalToConstant: 32).isActive = true
        return row
    }

    private func refreshRecorders() {
        for (action, recorder) in recorders {
            recorder.shortcut = store.shortcut(for: action)
        }
    }

    private func refreshAccessibilityStatus() {
        let trusted = AXIsProcessTrusted()
        accessibilityStatus?.stringValue = trusted
            ? "Accessibility: granted"
            : "Accessibility: not granted"
        accessibilityStatus?.textColor = trusted ? .systemGreen : .systemOrange
    }

    // MARK: Snap areas

    private func buildSnapAreasPane() -> NSView {
        let root = NSView()

        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        root.addSubview(scrollView)

        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = document

        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(container)

        previewView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(previewView)
        previewView.setAccessibilityRole(.group)
        previewView.setAccessibilityLabel("Snap area preview")
        previewView.setAccessibilityHelp("Drag to create a snap area. Click an area to select it.")
        previewView.onCreate = { [weak self] normalized in
            guard let self else { return }
            let count = self.store.config.snapAreas.count + 1
            let area = SnapArea(name: "Snap Area \(count)",
                                x: Double(normalized.minX), y: Double(normalized.minY),
                                width: Double(normalized.width), height: Double(normalized.height),
                                displayID: "main", orientation: .any)
            self.store.addSnapArea(area)
            self.selectedAreaID = area.id
            self.refreshSnapAreas()
        }
        previewView.onSelect = { [weak self] id in
            self?.selectedAreaID = id
            self?.refreshSnapAreas()
        }

        let controls = NSStackView()
        controls.orientation = .vertical
        controls.alignment = .leading
        controls.spacing = 10
        controls.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(controls)

        controls.addArrangedSubview(GroupLabel("Snap Areas"))

        let hint = NSTextField(wrappingLabelWithString:
            "Drag on the preview to create an area. Areas can be limited to a display or orientation. Drag a window onto an area without holding a modifier to snap to it.")
        hint.textColor = Theme.Color.textSecondary
        hint.preferredMaxLayoutWidth = 820
        controls.addArrangedSubview(hint)

        let selectionRow = NSStackView()
        selectionRow.orientation = .horizontal
        selectionRow.spacing = 10
        let popup = NSPopUpButton()
        popup.target = self
        popup.action = #selector(areaPopupChanged)
        popup.widthAnchor.constraint(equalToConstant: 240).isActive = true
        areaPopup = popup
        let addButton = NSButton(title: "Add", target: self, action: #selector(addSnapArea))
        addButton.bezelStyle = .rounded
        let deleteButton = NSButton(title: "Delete", target: self, action: #selector(deleteSnapArea))
        deleteButton.bezelStyle = .rounded
        selectionRow.addArrangedSubview(NSTextField(labelWithString: "Area:"))
        selectionRow.addArrangedSubview(popup)
        selectionRow.addArrangedSubview(addButton)
        selectionRow.addArrangedSubview(deleteButton)
        controls.addArrangedSubview(selectionRow)

        let nameRow = NSStackView()
        nameRow.orientation = .horizontal
        nameRow.spacing = 10
        let nameField = NSTextField(string: "")
        nameField.target = self
        nameField.action = #selector(areaFieldChanged)
        nameField.widthAnchor.constraint(equalToConstant: 240).isActive = true
        areaNameField = nameField
        nameRow.addArrangedSubview(NSTextField(labelWithString: "Name:"))
        nameRow.addArrangedSubview(nameField)
        controls.addArrangedSubview(nameRow)

        let displayRow = NSStackView()
        displayRow.orientation = .horizontal
        displayRow.spacing = 10
        let display = NSPopUpButton()
        display.target = self
        display.action = #selector(areaFieldChanged)
        displayPopup = display
        let orientation = NSPopUpButton()
        orientation.target = self
        orientation.action = #selector(areaFieldChanged)
        orientationPopup = orientation
        displayRow.addArrangedSubview(NSTextField(labelWithString: "Display:"))
        displayRow.addArrangedSubview(display)
        displayRow.addArrangedSubview(NSTextField(labelWithString: "Orientation:"))
        displayRow.addArrangedSubview(orientation)
        controls.addArrangedSubview(displayRow)

        let coordinateRow = NSStackView()
        coordinateRow.orientation = .horizontal
        coordinateRow.spacing = 8
        for (title, key) in [("X %", "x"), ("Y %", "y"), ("Width %", "width"), ("Height %", "height")] {
            let label = NSTextField(labelWithString: title)
            label.textColor = Theme.Color.textSecondary
            let field = NSTextField(string: "0")
            field.alignment = .right
            field.target = self
            field.action = #selector(areaFieldChanged)
            field.identifier = NSUserInterfaceItemIdentifier(key)
            field.widthAnchor.constraint(equalToConstant: 60).isActive = true
            coordFields[key] = field
            coordinateRow.addArrangedSubview(label)
            coordinateRow.addArrangedSubview(field)
        }
        controls.addArrangedSubview(coordinateRow)

        let presetRow = NSStackView()
        presetRow.orientation = .horizontal
        presetRow.spacing = 8
        for (title, rect) in [("Left Third", CGRect(x: 0, y: 0, width: 1.0 / 3.0, height: 1)),
                              ("Right Third", CGRect(x: 2.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 1)),
                              ("Top Left", CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)),
                              ("Center", CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))] {
            let button = NSButton(title: title, target: self, action: #selector(applyPreset(_:)))
            button.bezelStyle = .rounded
            button.identifier = NSUserInterfaceItemIdentifier(
                "\(rect.minX),\(rect.minY),\(rect.width),\(rect.height)")
            presetRow.addArrangedSubview(button)
        }
        controls.addArrangedSubview(presetRow)

        NSLayoutConstraint.activate([
            previewView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Theme.Spacing.xl),
            previewView.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Theme.Spacing.xl),
            previewView.topAnchor.constraint(equalTo: container.topAnchor, constant: Theme.Spacing.l),
            previewView.heightAnchor.constraint(equalToConstant: 260),
            controls.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Theme.Spacing.xl),
            controls.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -Theme.Spacing.xl),
            controls.topAnchor.constraint(equalTo: previewView.bottomAnchor, constant: Theme.Spacing.m),
            controls.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -Theme.Spacing.xl),

            container.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            container.topAnchor.constraint(equalTo: document.topAnchor),
            container.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            document.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),

            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])

        return root
    }

    private func refreshSnapAreas() {
        let areas = store.config.snapAreas
        previewView.areas = areas
        if selectedAreaID == nil || !areas.contains(where: { $0.id == selectedAreaID }) {
            selectedAreaID = areas.first?.id
        }
        previewView.selectedID = selectedAreaID

        areaPopup?.removeAllItems()
        for area in areas {
            areaPopup?.addItem(withTitle: area.name)
        }
        if let selectedID = selectedAreaID, let area = areas.first(where: { $0.id == selectedID }) {
            let index = areas.firstIndex(of: area) ?? 0
            areaPopup?.selectItem(at: index)
            areaNameField?.stringValue = area.name
            coordFields["x"]?.stringValue = String(format: "%.1f", area.x * 100)
            coordFields["y"]?.stringValue = String(format: "%.1f", area.y * 100)
            coordFields["width"]?.stringValue = String(format: "%.1f", area.width * 100)
            coordFields["height"]?.stringValue = String(format: "%.1f", area.height * 100)
            rebuildDisplayPopup(selected: area.displayID)
            rebuildOrientationPopup(selected: area.orientation)
            areaNameField?.isEnabled = true
            displayPopup?.isEnabled = true
            orientationPopup?.isEnabled = true
        } else {
            areaNameField?.stringValue = ""
            areaNameField?.isEnabled = false
            displayPopup?.isEnabled = false
            orientationPopup?.isEnabled = false
            for field in coordFields.values {
                field.stringValue = ""
                field.isEnabled = false
            }
        }
    }

    private func rebuildDisplayPopup(selected: String?) {
        guard let popup = displayPopup else { return }
        popup.removeAllItems()
        popup.addItem(withTitle: "Any display")
        popup.addItem(withTitle: "Main display")
        for (index, screen) in NSScreen.screens.enumerated() {
            let number = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) ?? 0
            popup.addItem(withTitle: "Display \(number) (\(index + 1))")
            popup.lastItem?.representedObject = String(describing: number)
        }
        if let selected, !selected.isEmpty {
            if selected == "main" {
                popup.selectItem(at: 1)
            } else if let index = popup.itemArray.firstIndex(where: { $0.representedObject as? String == selected }) {
                popup.selectItem(at: index)
            } else {
                popup.selectItem(at: 0)
            }
        } else {
            popup.selectItem(at: 0)
        }
    }

    private func rebuildOrientationPopup(selected: SnapOrientation) {
        guard let popup = orientationPopup else { return }
        popup.removeAllItems()
        for orientation in SnapOrientation.allCases {
            popup.addItem(withTitle: orientation.title)
        }
        popup.selectItem(at: SnapOrientation.allCases.firstIndex(of: selected) ?? 0)
    }

    private func selectedArea() -> SnapArea? {
        guard let id = selectedAreaID else { return nil }
        return store.config.snapAreas.first { $0.id == id }
    }

    private func updateSelectedArea(_ body: (inout SnapArea) -> Void) {
        guard let id = selectedAreaID else { return }
        store.update { config in
            guard let index = config.snapAreas.firstIndex(where: { $0.id == id }) else { return }
            body(&config.snapAreas[index])
        }
        refreshSnapAreas()
    }

    private func refreshIgnoredAppsLabel() {
        guard let label = findIgnoredLabel(in: window?.contentView) else { return }
        let apps = store.config.ignoredApps
        label.stringValue = apps.isEmpty ? "No apps ignored." : "Ignored: " + apps.joined(separator: ", ")
    }

    private func findIgnoredLabel(in view: NSView?) -> NSTextField? {
        guard let view else { return nil }
        if let field = view as? NSTextField,
           field.identifier?.rawValue == "ignoredApps" {
            return field
        }
        for subview in view.subviews {
            if let found = findIgnoredLabel(in: subview) { return found }
        }
        return nil
    }

    // MARK: Actions

    @objc private func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    @objc private func toggleDragSnap(_ sender: NSButton) {
        store.update { $0.dragToSnapEnabled = sender.state == .on }
    }

    @objc private func toggleNoModifierDrag(_ sender: NSButton) {
        store.update { $0.dragWithoutModifier = sender.state == .on }
    }

    @objc private func toggleEdgeSnap(_ sender: NSButton) {
        store.update {
            $0.dragModifiers = sender.state == .on ? WindowAction.controlOption.rawValue : 0
        }
    }

    @objc private func toggleCycle(_ sender: NSButton) {
        store.update { $0.cycleHalfSizes = sender.state == .on }
    }

    @objc private func toggleMoveCursor(_ sender: NSButton) {
        store.update { $0.moveCursorWithWindow = sender.state == .on }
    }

    @objc private func toggleAllowAnyShortcut(_ sender: NSButton) {
        store.update { $0.allowAnyShortcut = sender.state == .on }
    }

    @objc private func toggleDoubleClickTitleBar(_ sender: NSButton) {
        store.update { $0.doubleClickTitleBar = sender.state == .on }
    }

    @objc private func exportConfig() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Ngotak-config.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(store.config)
            try data.write(to: url, options: .atomic)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not export the configuration"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }
    }

    @objc private func importConfig() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url,
              let data = try? Data(contentsOf: url),
              let imported = try? JSONDecoder().decode(Config.self, from: data) else {
            let alert = NSAlert()
            alert.messageText = "Could not import the configuration"
            alert.informativeText = "The selected file could not be read as an Ngotak configuration."
            alert.alertStyle = .warning
            alert.runModal()
            return
        }
        store.replace(with: imported)
        refreshRecorders()
        refreshSnapAreas()
        refreshAccessibilityStatus()
        refreshWorkspaceProfiles()
        refreshMagneticSnap()
        refreshIntelligence()
        updateDependentControls()
        let alert = NSAlert()
        alert.messageText = "Configuration imported"
        alert.informativeText = "Shortcuts and window behavior take effect immediately. Relaunch Ngotak if anything looks stale."
        alert.runModal()
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSButton) {
        let enabled = sender.state == .on
        guard LaunchAtLogin.set(enabled) else {
            sender.state = enabled ? .off : .on
            let alert = NSAlert()
            alert.messageText = enabled
                ? "Could not enable launch at login"
                : "Could not disable launch at login"
            alert.informativeText = "Check that the Ngotak app is in a folder you can write to, then try again."
            alert.alertStyle = .warning
            alert.runModal()
            return
        }
        store.update { $0.launchAtLogin = enabled }
    }

    @objc private func gapChanged() {
        guard let field = gapField,
              let value = parsed(field, fallback: store.config.gap) else { return }
        let clamped = min(max(value, 0), 200)
        field.stringValue = String(format: "%.0f", clamped)
        store.update { $0.gap = clamped }
    }

    @objc private func edgeGapChanged(_ sender: NSTextField) {
        guard let key = sender.identifier?.rawValue,
              let value = Double(sender.stringValue), value.isFinite else {
            NSSound.beep()
            return
        }
        let clamped = min(max(value, 0), 200)
        sender.stringValue = String(format: "%.0f", clamped)
        store.update {
            switch key {
            case "left": $0.gapLeft = clamped
            case "right": $0.gapRight = clamped
            case "top": $0.gapTop = clamped
            default: $0.gapBottom = clamped
            }
        }
    }

    @objc private func notchChanged() {
        guard let field = notchField,
              let value = parsed(field, fallback: store.config.gapNotch) else { return }
        let clamped = min(max(value, 0), 200)
        field.stringValue = String(format: "%.0f", clamped)
        store.update { $0.gapNotch = clamped }
    }

    @objc private func toggleUniformGaps(_ sender: NSButton) {
        store.update { $0.useUniformGaps = sender.state == .on }
        for field in edgeGapFields.values {
            field.isEnabled = sender.state == .off
        }
    }

    @objc private func toggleMaximizeGaps(_ sender: NSButton) {
        store.update { $0.gapsApplyToMaximize = sender.state == .on }
    }

    // MARK: Extras

    @objc private func toggleReticleEnabled(_ sender: NSButton) {
        store.update { $0.reticleEnabled = sender.state == .on }
        updateDependentControls()
    }

    @objc private func reticleGridChanged(_ sender: NSPopUpButton) {
        let modes = ReticleGrid.allCases
        let index = min(max(sender.indexOfSelectedItem, 0), modes.count - 1)
        store.update { $0.reticleGrid = modes[index] }
    }

    @objc private func toggleReticleModifier(_ sender: NSButton) {
        store.update { $0.reticleRequiresModifier = sender.state == .on }
    }

    @objc private func reticleOpacityChanged(_ sender: NSSlider) {
        store.update { $0.reticleOpacity = Double(sender.doubleValue) }
    }

    @objc private func toggleThrowEnabled(_ sender: NSButton) {
        store.update { $0.throwEnabled = sender.state == .on }
        updateDependentControls()
    }

    @objc private func throwThresholdChanged(_ sender: NSTextField) {
        guard let value = parsed(sender, fallback: store.config.throwVelocityThreshold) else { return }
        let clamped = min(max(value, 100), 10000)
        sender.stringValue = String(format: "%.0f", clamped)
        store.update { $0.throwVelocityThreshold = clamped }
    }

    @objc private func toggleLongThrow(_ sender: NSButton) {
        store.update { $0.longThrowModifier = sender.state == .on }
    }

    @objc private func toggleThrowHaptic(_ sender: NSButton) {
        store.update { $0.throwHaptic = sender.state == .on }
    }

    @objc private func toggleMouseTriggers(_ sender: NSButton) {
        store.update { $0.mouseTriggersEnabled = sender.state == .on }
        updateDependentControls()
    }

    @objc private func toggleRightClickTrigger(_ sender: NSButton) {
        store.update { $0.rightClickTriggerEnabled = sender.state == .on }
    }

    @objc private func toggleModifierOnly(_ sender: NSButton) {
        store.update { $0.modifierOnlyEnabled = sender.state == .on }
    }

    @objc private func modifierOnlyDelayChanged(_ sender: NSTextField) {
        guard let value = parsed(sender, fallback: store.config.modifierOnlyDelay,
                                 format: "%.2f") else { return }
        let clamped = min(max(value, 0.05), 5)
        sender.stringValue = String(format: "%.2f", clamped)
        store.update { $0.modifierOnlyDelay = clamped }
    }

    @objc private func toggleTreatAllDisplaysAsOne(_ sender: NSButton) {
        store.update { $0.treatAllDisplaysAsOne = sender.state == .on }
    }

    @objc private func toggleMoveAnimations(_ sender: NSButton) {
        store.update { $0.moveAnimationsEnabled = sender.state == .on }
        updateDependentControls()
    }

    @objc private func moveAnimationDurationChanged(_ sender: NSTextField) {
        guard let value = parsed(sender, fallback: store.config.moveAnimationDuration,
                                 format: "%.2f") else { return }
        let clamped = min(max(value, 0.0), 2.0)
        sender.stringValue = String(format: "%.2f", clamped)
        store.update { $0.moveAnimationDuration = clamped }
    }

    @objc private func toggleTodoMode(_ sender: NSButton) {
        store.update { $0.todoModeEnabled = sender.state == .on }
        updateDependentControls()
    }

    @objc private func todoPositionChanged(_ sender: NSPopUpButton) {
        let positions = SidebarPosition.allCases
        let index = min(max(sender.indexOfSelectedItem, 0), positions.count - 1)
        store.update { $0.todoSidebarPosition = positions[index] }
    }

    @objc private func todoWidthChanged(_ sender: NSTextField) {
        guard let value = parsed(sender, fallback: store.config.todoSidebarWidth) else { return }
        let clamped = min(max(value, 180), 640)
        sender.stringValue = String(format: "%.0f", clamped)
        store.update { $0.todoSidebarWidth = clamped }
    }

    @objc private func toggleTodoAutoHide(_ sender: NSButton) {
        store.update { $0.todoAutoHideStashed = sender.state == .on }
    }

    @objc private func ignoreFrontmostApp() {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let bundleID = app.bundleIdentifier else { return }
        store.update { config in
            if !config.ignoredApps.contains(bundleID) {
                config.ignoredApps.append(bundleID)
            }
        }
        refreshIgnoredAppsLabel()
    }

    @objc private func clearIgnoredApps() {
        guard confirmDestructive("Clear the ignored apps list?",
                                 info: "Drag snapping will work again in every app.",
                                 action: "Clear") else { return }
        store.update { $0.ignoredApps = [] }
        refreshIgnoredAppsLabel()
    }

    /// Standard confirmation for actions that cannot be undone.
    private func confirmDestructive(_ message: String, info: String, action: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = info
        alert.alertStyle = .warning
        alert.addButton(withTitle: action)
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Parses a numeric field, restoring the current value and beeping on bad input.
    private func parsed(_ field: NSTextField, fallback: Double, format: String = "%.0f") -> Double? {
        guard let value = Double(field.stringValue), value.isFinite else {
            NSSound.beep()
            field.stringValue = String(format: format, fallback)
            return nil
        }
        return value
    }

    @objc private func clearShortcut(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue,
              let action = WindowAction(rawValue: raw) else { return }
        store.setShortcut(nil, for: action)
        refreshRecorders()
    }

    @objc private func resetShortcuts() {
        store.resetShortcuts()
        refreshRecorders()
    }

    @objc private func areaPopupChanged() {
        let index = areaPopup?.indexOfSelectedItem ?? 0
        let areas = store.config.snapAreas
        guard areas.indices.contains(index) else { return }
        selectedAreaID = areas[index].id
        refreshSnapAreas()
    }

    @objc private func addSnapArea() {
        let count = store.config.snapAreas.count + 1
        let area = SnapArea(name: "Snap Area \(count)",
                            x: 0, y: 0, width: 1.0 / 3.0, height: 1,
                            displayID: "main", orientation: .any)
        store.addSnapArea(area)
        selectedAreaID = area.id
        refreshSnapAreas()
    }

    @objc private func deleteSnapArea() {
        guard let id = selectedAreaID else { return }
        let name = store.config.snapAreas.first(where: { $0.id == id })?.name ?? "this snap area"
        guard confirmDestructive("Delete “\(name)”?",
                                 info: "The area is removed immediately. This cannot be undone.",
                                 action: "Delete") else { return }
        store.update { $0.snapAreas.removeAll { $0.id == id } }
        selectedAreaID = store.config.snapAreas.first?.id
        refreshSnapAreas()
    }

    @objc private func areaFieldChanged() {
        var displayID: String?
        if let popup = displayPopup {
            switch popup.indexOfSelectedItem {
            case 0: displayID = nil
            case 1: displayID = "main"
            default: displayID = popup.selectedItem?.representedObject as? String
            }
        }
        let orientation = SnapOrientation.allCases[
            max(0, min(orientationPopup?.indexOfSelectedItem ?? 0,
                       SnapOrientation.allCases.count - 1))]
        updateSelectedArea { area in
            if let name = self.areaNameField?.stringValue, !name.isEmpty {
                area.name = name
            }
            area.displayID = displayID
            area.orientation = orientation
            func value(_ key: String) -> Double? {
                guard let text = self.coordFields[key]?.stringValue,
                      let parsed = Double(text) else { return nil }
                return min(max(parsed / 100, 0), 1)
            }
            if let x = value("x") { area.x = x }
            if let y = value("y") { area.y = y }
            if let width = value("width") { area.width = max(width, 0.02) }
            if let height = value("height") { area.height = max(height, 0.02) }
            if area.x + area.width > 1 { area.width = 1 - area.x }
            if area.y + area.height > 1 { area.height = 1 - area.y }
        }
    }

    @objc private func applyPreset(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue else { return }
        let parts = raw.split(separator: ",").compactMap { Double($0) }
        guard parts.count == 4 else { return }
        updateSelectedArea { area in
            area.x = parts[0]
            area.y = parts[1]
            area.width = parts[2]
            area.height = parts[3]
        }
    }

    // MARK: Workspace profile actions

    private var selectedWorkspace: WorkspaceProfile? {
        let manager = WorkspaceManager.shared
        return manager.profiles.first { $0.id == selectedWorkspaceID }
            ?? manager.profiles.first
    }

    private func refreshWorkspaceProfiles() {
        guard let popup = workspacePopup else { return }
        let manager = WorkspaceManager.shared
        let profiles = manager.profiles
        if selectedWorkspaceID == nil || !profiles.contains(where: { $0.id == selectedWorkspaceID }) {
            selectedWorkspaceID = profiles.first?.id
        }
        popup.removeAllItems()
        for profile in profiles {
            popup.addItem(withTitle: profile.name)
            popup.lastItem?.representedObject = profile.id
        }
        if let id = selectedWorkspaceID, let index = profiles.firstIndex(where: { $0.id == id }) {
            popup.selectItem(at: index)
        }
        workspaceSummary?.stringValue = selectedWorkspace?.previewSummary ?? ""
        workspaceEmptyLabel?.isHidden = !profiles.isEmpty
        let hasSelection = selectedWorkspace != nil
        for button in workspaceButtons { button.isEnabled = hasSelection }
        workspaceLaunchCheckbox?.state = manager.launchMissingApps ? .on : .off
    }

    @objc private func workspaceSelectionChanged(_ sender: NSPopUpButton) {
        selectedWorkspaceID = sender.selectedItem?.representedObject as? UUID
        refreshWorkspaceProfiles()
    }

    @objc private func saveWorkspaceProfile() {
        let alert = NSAlert()
        alert.messageText = "Save Current Workspace"
        alert.informativeText = "Every accessible, non-minimized window will be captured."
        let field = NSTextField(string: "Workspace \(WorkspaceManager.shared.profiles.count + 1)")
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard let profile = WorkspaceManager.shared.saveCurrentWorkspace(named: field.stringValue) else {
            presentWorkspaceResult("No windows were available to capture. Make sure Ngotak has Accessibility permission.")
            return
        }
        selectedWorkspaceID = profile.id
        refreshWorkspaceProfiles()
    }

    @objc private func applyWorkspaceProfile() {
        guard let profile = selectedWorkspace else { return }
        let report = WorkspaceManager.shared.apply(profile)
        presentWorkspaceResult(report.summary)
    }

    private func presentWorkspaceResult(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Workspace"
        alert.informativeText = message
        alert.runModal()
    }

    @objc private func renameWorkspaceProfile() {
        guard let profile = selectedWorkspace else { return }
        let alert = NSAlert()
        alert.messageText = "Rename Profile"
        let field = NSTextField(string: profile.name)
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        alert.accessoryView = field
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        WorkspaceManager.shared.rename(profile, to: field.stringValue)
        refreshWorkspaceProfiles()
    }

    @objc private func duplicateWorkspaceProfile() {
        guard let profile = selectedWorkspace,
              let copy = WorkspaceManager.shared.duplicate(profile) else { return }
        selectedWorkspaceID = copy.id
        refreshWorkspaceProfiles()
    }

    @objc private func deleteWorkspaceProfile() {
        guard let profile = selectedWorkspace else { return }
        let alert = NSAlert()
        alert.messageText = "Delete “\(profile.name)”?"
        alert.informativeText = "This cannot be undone."
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        WorkspaceManager.shared.delete(profile)
        selectedWorkspaceID = nil
        refreshWorkspaceProfiles()
    }

    @objc private func importWorkspaceProfiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let count = try WorkspaceManager.shared.importProfiles(from: url)
            refreshWorkspaceProfiles()
            presentWorkspaceResult("Imported \(count) profile\(count == 1 ? "" : "s").")
        } catch {
            presentWorkspaceResult("Import failed: \(error.localizedDescription)")
        }
    }

    @objc private func exportWorkspaceProfiles() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Ngotak-workspaces.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try WorkspaceManager.shared.exportProfiles(to: url)
        } catch {
            presentWorkspaceResult("Export failed: \(error.localizedDescription)")
        }
    }

    @objc private func toggleWorkspaceLaunchApps(_ sender: NSButton) {
        WorkspaceManager.shared.setLaunchMissingApps(sender.state == .on)
    }

    // MARK: Magnetic Snap actions

    private func refreshMagneticSnap() {
        let config = store.config.magneticSnap
        magneticEdgeField?.stringValue = String(format: "%.0f", config.displayEdgeDistance)
        magneticWindowField?.stringValue = String(format: "%.0f", config.windowDistance)
        magneticStrengthSlider?.doubleValue = config.strength
        magneticStrengthLabel?.stringValue = String(format: "%.0f%%", config.strength * 100)
        magneticEnableCheckbox?.state = config.enabled ? .on : .off
        magneticShowIndicatorCheckbox?.state = config.showIndicator ? .on : .off
        magneticAnimateCheckbox?.state = config.animate ? .on : .off
        magneticCentersCheckbox?.state = config.includeCenters ? .on : .off
        magneticFixedCheckbox?.state = config.excludeFixedSizeWindows ? .on : .off
        let dependent: [NSControl?] = [magneticEdgeField, magneticWindowField,
                                       magneticStrengthSlider, magneticAnimateCheckbox,
                                       magneticShowIndicatorCheckbox, magneticCentersCheckbox,
                                       magneticFixedCheckbox]
        dependent.forEach { $0?.isEnabled = config.enabled }
        let excluded = config.excludedApps
        magneticExcludedLabel?.stringValue = excluded.isEmpty
            ? "No apps excluded."
            : "Excluded: " + excluded.joined(separator: ", ")
    }

    @objc private func toggleMagneticSnap(_ sender: NSButton) {
        store.update { $0.magneticSnap.enabled = sender.state == .on }
        refreshMagneticSnap()
    }

    @objc private func magneticEdgeDistanceChanged() {
        guard let field = magneticEdgeField,
              let value = parsed(field, fallback: store.config.magneticSnap.displayEdgeDistance) else { return }
        let clamped = min(max(value.isFinite ? value : 24, 4), 200)
        field.stringValue = String(format: "%.0f", clamped)
        store.update { $0.magneticSnap.displayEdgeDistance = clamped }
    }

    @objc private func magneticWindowDistanceChanged() {
        guard let field = magneticWindowField,
              let value = parsed(field, fallback: store.config.magneticSnap.windowDistance) else { return }
        let clamped = min(max(value.isFinite ? value : 32, 4), 200)
        field.stringValue = String(format: "%.0f", clamped)
        store.update { $0.magneticSnap.windowDistance = clamped }
    }

    @objc private func magneticStrengthChanged(_ sender: NSSlider) {
        let value = min(max(sender.doubleValue, 0), 1)
        magneticStrengthLabel?.stringValue = String(format: "%.0f%%", value * 100)
        store.update { $0.magneticSnap.strength = value }
    }

    @objc private func toggleMagneticAnimate(_ sender: NSButton) {
        store.update { $0.magneticSnap.animate = sender.state == .on }
    }

    @objc private func toggleMagneticIndicator(_ sender: NSButton) {
        store.update { $0.magneticSnap.showIndicator = sender.state == .on }
    }

    @objc private func toggleMagneticCenters(_ sender: NSButton) {
        store.update { $0.magneticSnap.includeCenters = sender.state == .on }
    }

    @objc private func toggleMagneticFixedSize(_ sender: NSButton) {
        store.update { $0.magneticSnap.excludeFixedSizeWindows = sender.state == .on }
    }

    @objc private func excludeFrontmostFromMagnetic() {
        guard let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else {
            NSSound.beep()
            return
        }
        store.update { config in
            if !config.magneticSnap.excludedApps.contains(bundleID) {
                config.magneticSnap.excludedApps.append(bundleID)
            }
        }
        refreshMagneticSnap()
    }

    @objc private func clearMagneticExclusions() {
        guard confirmDestructive("Clear the Magnetic Snap exclusions?",
                                 info: "Magnetic Snap will consider every app again.",
                                 action: "Clear") else { return }
        store.update { $0.magneticSnap.excludedApps.removeAll() }
        refreshMagneticSnap()
    }

    // MARK: Intelligence actions

    @objc private func refreshIntelligence() {
        let settings = store.config.intelligence
        intelligenceToggle?.state = settings.enabled ? .on : .off
        intelligenceAutomaticToggle?.state = settings.automaticSuggestions ? .on : .off
        intelligenceContextToggle?.state = settings.contextDetectionEnabled ? .on : .off
        intelligenceCooldownField?.stringValue = String(format: "%.0f", settings.cooldown)
        intelligenceMinimumConfidenceField?.stringValue =
            String(format: "%.0f", settings.minimumConfidence * 100)
        let dependent: [NSControl?] = [intelligenceAutomaticToggle, intelligenceContextToggle,
                                       intelligenceCooldownField, intelligenceMinimumConfidenceField]
        dependent.forEach { $0?.isEnabled = settings.enabled }

        let context = ApplicationContextMonitor.shared.context
        if !settings.enabled {
            intelligenceContextLabel?.stringValue = "Intelligence is off."
        } else if ApplicationContextMonitor.shared.isRunning {
            let front = context.frontmostBundleID ?? "none"
            intelligenceContextLabel?.stringValue =
                "Monitoring \(context.runningBundleIDs.count) app\(context.runningBundleIDs.count == 1 ? "" : "s") · frontmost: \(front)"
        } else {
            intelligenceContextLabel?.stringValue = settings.contextDetectionEnabled
                ? "Starting context detection…"
                : "Context detection is off; suggestions use the current snapshot only."
        }

        refreshIntelligenceHistory()
        refreshIntelligenceRules()
    }

    private func refreshIntelligenceRules() {
        guard let stack = intelligenceRulesStack else { return }
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        let rules = store.config.intelligence.rules
        if rules.isEmpty {
            let empty = NSTextField(labelWithString: "No rules configured.")
            empty.textColor = Theme.Color.textSecondary
            stack.addArrangedSubview(empty)
            return
        }
        for rule in rules {
            let groups = rule.groups
                .map { $0.joined(separator: " / ") }
                .joined(separator: "  ·  ")
            let detail = groups.isEmpty
                ? "any \(rule.minRunningApps) running apps"
                : groups
            let row = NSTextField(labelWithString:
                "\(rule.name) — priority \(rule.priority), base confidence \(Int((rule.baseConfidence * 100).rounded()))% — \(detail)")
            row.textColor = rule.enabled ? .labelColor : .disabledControlTextColor
            row.lineBreakMode = .byTruncatingTail
            row.toolTip = row.stringValue
            row.preferredMaxLayoutWidth = 600
            stack.addArrangedSubview(row)
        }
    }

    private func refreshIntelligenceHistory() {
        guard let stack = intelligenceHistoryStack else { return }
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        let history = store.config.intelligence.history
        if history.isEmpty {
            let empty = NSTextField(labelWithString: "No suggestions yet.")
            empty.textColor = Theme.Color.textSecondary
            stack.addArrangedSubview(empty)
            return
        }
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        for entry in history.prefix(10) {
            let status = entry.accepted ? "Applied" : "Suggested"
            let row = NSTextField(labelWithString:
                "\(status) · \(entry.title) · \(Int((entry.confidence * 100).rounded()))% · \(formatter.string(from: entry.date))")
            row.textColor = Theme.Color.textSecondary
            row.lineBreakMode = .byTruncatingTail
            row.toolTip = row.stringValue
            row.preferredMaxLayoutWidth = 600
            stack.addArrangedSubview(row)
        }
    }

    @objc private func toggleIntelligence(_ sender: NSButton) {
        store.update { $0.intelligence.enabled = sender.state == .on }
        if sender.state == .on, store.config.intelligence.contextDetectionEnabled {
            ApplicationContextMonitor.shared.start()
        }
        refreshIntelligence()
    }

    @objc private func toggleIntelligenceAutomatic(_ sender: NSButton) {
        store.update { $0.intelligence.automaticSuggestions = sender.state == .on }
    }

    @objc private func toggleIntelligenceContext(_ sender: NSButton) {
        let enabled = sender.state == .on
        store.update { $0.intelligence.contextDetectionEnabled = enabled }
        if enabled, store.config.intelligence.enabled {
            ApplicationContextMonitor.shared.start()
        } else if !enabled {
            ApplicationContextMonitor.shared.stop()
        }
        refreshIntelligence()
    }

    @objc private func intelligenceCooldownChanged() {
        guard let field = intelligenceCooldownField,
              let value = parsed(field, fallback: store.config.intelligence.cooldown) else { return }
        let clamped = min(max(value.isFinite ? value : 300, 0), 86_400)
        field.stringValue = String(format: "%.0f", clamped)
        store.update { $0.intelligence.cooldown = clamped }
    }

    @objc private func intelligenceMinimumConfidenceChanged() {
        guard let field = intelligenceMinimumConfidenceField,
              let value = parsed(field, fallback: store.config.intelligence.minimumConfidence * 100) else { return }
        let clamped = min(max(value.isFinite ? value : 35, 0), 100)
        field.stringValue = String(format: "%.0f", clamped)
        store.update { $0.intelligence.minimumConfidence = clamped / 100 }
    }

    @objc private func suggestNow() {
        guard store.config.intelligence.enabled else {
            let alert = NSAlert()
            alert.messageText = "Intelligence is off"
            alert.informativeText = "Enable Intelligence first, then try again."
            alert.runModal()
            return
        }
        NotificationCenter.default.post(name: .ngotakRequestIntelligenceSuggestion, object: nil)
    }

    @objc private func clearIntelligenceHistory() {
        guard confirmDestructive("Clear the suggestion history?",
                                 info: "Past suggestions are removed from the list.",
                                 action: "Clear") else { return }
        IntelligenceEngine.shared.clearHistory()
        refreshIntelligence()
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
