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

        let color: NSColor = isRecording ? .controlAccentColor : (shortcut == nil ? .secondaryLabelColor : .labelColor)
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
        NSColor.secondaryLabelColor.withAlphaComponent(0.35).setStroke()
        screenPath.lineWidth = 1
        screenPath.stroke()

        // Menu bar hint.
        let menuBar = CGRect(x: screenRect.minX, y: screenRect.maxY - 14,
                             width: screenRect.width, height: 14)
        NSColor.secondaryLabelColor.withAlphaComponent(0.12).setFill()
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
            .foregroundColor: NSColor.secondaryLabelColor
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

final class SettingsWindowController: NSWindowController {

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
    private var areaControls: NSStackView?
    private var addButton: NSButton?

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 880, height: 660),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered,
                              defer: false)
        window.title = "Ngotak Settings"
        window.minSize = NSSize(width: 760, height: 520)
        window.center()
        super.init(window: window)

        let tabView = NSTabView(frame: window.contentView?.bounds ?? .zero)
        tabView.autoresizingMask = [.width, .height]
        tabView.tabViewType = .topTabsBezelBorder
        tabView.addTabViewItem(makeTab(title: "General", view: buildGeneralPane()))
        tabView.addTabViewItem(makeTab(title: "Shortcuts", view: buildShortcutsPane()))
        tabView.addTabViewItem(makeTab(title: "Snap Areas", view: buildSnapAreasPane()))
        tabView.addTabViewItem(makeTab(title: "Extras", view: buildExtrasPane()))
        if let index = CommandLine.arguments.firstIndex(of: "--settings-tab"),
           index + 1 < CommandLine.arguments.count,
           let tab = Int(CommandLine.arguments[index + 1]),
           tab >= 0, tab < tabView.numberOfTabViewItems {
            tabView.selectTabViewItem(at: tab)
        }
        window.contentView = tabView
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
    }

    private func makeTab(title: String, view: NSView) -> NSTabViewItem {
        let item = NSTabViewItem(identifier: title)
        item.label = title
        item.view = view
        return item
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

        let header = NSTextField(labelWithString: "Permissions")
        header.font = .boldSystemFont(ofSize: 13)
        stack.addArrangedSubview(header)

        let accessibilityRow = NSStackView()
        accessibilityRow.orientation = .horizontal
        accessibilityRow.spacing = 12
        let status = NSTextField(labelWithString: "Accessibility: checking…")
        status.textColor = .secondaryLabelColor
        accessibilityStatus = status
        let grantButton = NSButton(title: "Open Accessibility Settings…",
                                   target: self,
                                   action: #selector(openAccessibilitySettings))
        accessibilityRow.addArrangedSubview(status)
        accessibilityRow.addArrangedSubview(grantButton)
        stack.addArrangedSubview(accessibilityRow)

        let note = NSTextField(wrappingLabelWithString:
            "Ngotak needs Accessibility access to move and resize windows of other apps. Grant access in System Settings → Privacy & Security → Accessibility, then relaunch Ngotak if snapping does not work.")
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = 720
        stack.addArrangedSubview(note)

        stack.addArrangedSubview(separator())

        let behaviorHeader = NSTextField(labelWithString: "Dragging")
        behaviorHeader.font = .boldSystemFont(ofSize: 13)
        stack.addArrangedSubview(behaviorHeader)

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
        dragHint.textColor = .secondaryLabelColor
        dragHint.preferredMaxLayoutWidth = 720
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
        let gapHeader = NSTextField(labelWithString: "Gaps")
        gapHeader.font = .boldSystemFont(ofSize: 13)
        stack.addArrangedSubview(gapHeader)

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
        let unit = NSTextField(labelWithString: "px")
        unit.textColor = .secondaryLabelColor
        gapRow.addArrangedSubview(gapLabel)
        gapRow.addArrangedSubview(field)
        gapRow.addArrangedSubview(unit)
        stack.addArrangedSubview(gapRow)

        let edgeHeader = NSTextField(labelWithString: "Per-edge gaps (px):")
        edgeHeader.textColor = .secondaryLabelColor
        stack.addArrangedSubview(edgeHeader)

        let edgeRow = NSStackView()
        edgeRow.orientation = .horizontal
        edgeRow.spacing = 8
        for (title, key, value) in [("Left", "left", store.config.gapLeft),
                                    ("Right", "right", store.config.gapRight),
                                    ("Top", "top", store.config.gapTop),
                                    ("Bottom", "bottom", store.config.gapBottom)] {
            let label = NSTextField(labelWithString: title)
            label.textColor = .secondaryLabelColor
            let edgeField = NSTextField(string: String(format: "%.0f", value))
            edgeField.alignment = .right
            edgeField.identifier = NSUserInterfaceItemIdentifier(key)
            edgeField.target = self
            edgeField.action = #selector(edgeGapChanged(_:))
            edgeField.widthAnchor.constraint(equalToConstant: 52).isActive = true
            edgeField.isEnabled = !store.config.useUniformGaps
            edgeGapFields[key] = edgeField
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
        let notchUnit = NSTextField(labelWithString: "px")
        notchUnit.textColor = .secondaryLabelColor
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
        let appHeader = NSTextField(labelWithString: "Ignored Apps")
        appHeader.font = .boldSystemFont(ofSize: 13)
        stack.addArrangedSubview(appHeader)

        let ignoreHint = NSTextField(wrappingLabelWithString:
            "Drag snapping is disabled for these apps. Add the app currently in front to exclude it.")
        ignoreHint.textColor = .secondaryLabelColor
        ignoreHint.preferredMaxLayoutWidth = 720
        stack.addArrangedSubview(ignoreHint)

        let ignoreRow = NSStackView()
        ignoreRow.orientation = .horizontal
        ignoreRow.spacing = 10
        let addIgnore = NSButton(title: "Ignore Frontmost App…",
                                 target: self, action: #selector(ignoreFrontmostApp))
        let clearIgnore = NSButton(title: "Clear List",
                                   target: self, action: #selector(clearIgnoredApps))
        ignoreRow.addArrangedSubview(addIgnore)
        ignoreRow.addArrangedSubview(clearIgnore)
        stack.addArrangedSubview(ignoreRow)

        let ignoredLabel = NSTextField(labelWithString: "")
        ignoredLabel.font = .systemFont(ofSize: 11)
        ignoredLabel.textColor = .secondaryLabelColor
        ignoredLabel.identifier = NSUserInterfaceItemIdentifier("ignoredApps")
        ignoredLabel.lineBreakMode = .byTruncatingTail
        ignoredLabel.preferredMaxLayoutWidth = 720
        stack.addArrangedSubview(ignoredLabel)
        refreshIgnoredAppsLabel()

        stack.addArrangedSubview(separator())

        let configHeader = NSTextField(labelWithString: "Configuration")
        configHeader.font = .boldSystemFont(ofSize: 13)
        stack.addArrangedSubview(configHeader)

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

        let footer = NSTextField(labelWithString: "Ngotak 1.2 — an independent window manager inspired by Rectangle Pro.")
        footer.textColor = .tertiaryLabelColor
        footer.font = .systemFont(ofSize: 11)
        stack.addArrangedSubview(footer)

        return container
    }

    private func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        box.translatesAutoresizingMaskIntoConstraints = false
        box.widthAnchor.constraint(equalToConstant: 720).isActive = true
        return box
    }

    // MARK: Extras

    private func extrasHeader(_ text: String) -> NSTextField {
        let header = NSTextField(labelWithString: text)
        header.font = .boldSystemFont(ofSize: 13)
        return header
    }

    private func extrasHint(_ text: String) -> NSTextField {
        let hint = NSTextField(wrappingLabelWithString: text)
        hint.textColor = .secondaryLabelColor
        hint.preferredMaxLayoutWidth = 720
        return hint
    }

    private func extrasCheckbox(_ title: String, on: Bool,
                                _ action: Selector) -> NSButton {
        let checkbox = NSButton(checkboxWithTitle: title, target: self, action: action)
        checkbox.state = on ? .on : .off
        return checkbox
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
        gridLabel.textColor = .secondaryLabelColor
        let gridPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        for mode in ReticleGrid.allCases {
            gridPopup.addItem(withTitle: mode.title)
        }
        if let index = ReticleGrid.allCases.firstIndex(of: store.config.reticleGrid) {
            gridPopup.selectItem(at: index)
        }
        gridPopup.target = self
        gridPopup.action = #selector(reticleGridChanged(_:))
        gridRow.addArrangedSubview(gridLabel)
        gridRow.addArrangedSubview(gridPopup)
        stack.addArrangedSubview(gridRow)

        stack.addArrangedSubview(extrasCheckbox("Reticle requires the drag modifier (⌃⌥) to be held",
                                               on: store.config.reticleRequiresModifier,
                                               #selector(toggleReticleModifier)))

        let opacityRow = NSStackView()
        opacityRow.orientation = .horizontal
        opacityRow.spacing = 10
        let opacityLabel = NSTextField(labelWithString: "Overlay opacity:")
        opacityLabel.textColor = .secondaryLabelColor
        let opacitySlider = NSSlider(value: store.config.reticleOpacity, minValue: 0.05, maxValue: 1.0,
                                     target: self, action: #selector(reticleOpacityChanged(_:)))
        opacitySlider.widthAnchor.constraint(equalToConstant: 180).isActive = true
        opacityRow.addArrangedSubview(opacityLabel)
        opacityRow.addArrangedSubview(opacitySlider)
        stack.addArrangedSubview(opacityRow)

        stack.addArrangedSubview(separator())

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
        thresholdLabel.textColor = .secondaryLabelColor
        let thresholdField = NSTextField(string: String(format: "%.0f", store.config.throwVelocityThreshold))
        thresholdField.alignment = .right
        thresholdField.target = self
        thresholdField.action = #selector(throwThresholdChanged(_:))
        thresholdField.widthAnchor.constraint(equalToConstant: 80).isActive = true
        let thresholdUnit = NSTextField(labelWithString: "pt/s")
        thresholdUnit.textColor = .secondaryLabelColor
        thresholdRow.addArrangedSubview(thresholdLabel)
        thresholdRow.addArrangedSubview(thresholdField)
        thresholdRow.addArrangedSubview(thresholdUnit)
        stack.addArrangedSubview(thresholdRow)

        stack.addArrangedSubview(extrasCheckbox("Hold ⌘ on release to keep the window's size and position (long throw)",
                                               on: store.config.longThrowModifier,
                                               #selector(toggleLongThrow)))
        stack.addArrangedSubview(extrasCheckbox("Haptic feedback when a throw lands",
                                               on: store.config.throwHaptic,
                                               #selector(toggleThrowHaptic)))

        stack.addArrangedSubview(separator())

        // Mouse triggers
        stack.addArrangedSubview(extrasHeader("Mouse Triggers"))
        stack.addArrangedSubview(extrasHint(
            "Mouse buttons and modifier-only combos can trigger actions. Mouse button shortcuts are stored in config.json (mouseButton); modifier-only combos map their raw modifier bits to an action in modifierOnlyTriggers."))
        stack.addArrangedSubview(extrasCheckbox("Enable mouse triggers",
                                               on: store.config.mouseTriggersEnabled,
                                               #selector(toggleMouseTriggers)))
        stack.addArrangedSubview(extrasCheckbox("Right-click triggers its shortcut",
                                               on: store.config.rightClickTriggerEnabled,
                                               #selector(toggleRightClickTrigger)))
        stack.addArrangedSubview(extrasCheckbox("Modifier-only combinations trigger actions",
                                               on: store.config.modifierOnlyEnabled,
                                               #selector(toggleModifierOnly)))
        let delayRow = NSStackView()
        delayRow.orientation = .horizontal
        delayRow.spacing = 10
        let delayLabel = NSTextField(labelWithString: "Hold time before a combo fires:")
        delayLabel.textColor = .secondaryLabelColor
        let delayField = NSTextField(string: String(format: "%.2f", store.config.modifierOnlyDelay))
        delayField.alignment = .right
        delayField.target = self
        delayField.action = #selector(modifierOnlyDelayChanged(_:))
        delayField.widthAnchor.constraint(equalToConstant: 80).isActive = true
        let delayUnit = NSTextField(labelWithString: "s")
        delayUnit.textColor = .secondaryLabelColor
        delayRow.addArrangedSubview(delayLabel)
        delayRow.addArrangedSubview(delayField)
        delayRow.addArrangedSubview(delayUnit)
        stack.addArrangedSubview(delayRow)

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
        durationLabel.textColor = .secondaryLabelColor
        let durationField = NSTextField(string: String(format: "%.2f", store.config.moveAnimationDuration))
        durationField.alignment = .right
        durationField.target = self
        durationField.action = #selector(moveAnimationDurationChanged(_:))
        durationField.widthAnchor.constraint(equalToConstant: 60).isActive = true
        let durationUnit = NSTextField(labelWithString: "s")
        durationUnit.textColor = .secondaryLabelColor
        animRow.addArrangedSubview(animCheckbox)
        animRow.addArrangedSubview(durationLabel)
        animRow.addArrangedSubview(durationField)
        animRow.addArrangedSubview(durationUnit)
        stack.addArrangedSubview(animRow)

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
        sideLabel.textColor = .secondaryLabelColor
        let sidePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        for position in SidebarPosition.allCases {
            sidePopup.addItem(withTitle: position.title)
        }
        if let index = SidebarPosition.allCases.firstIndex(of: store.config.todoSidebarPosition) {
            sidePopup.selectItem(at: index)
        }
        sidePopup.target = self
        sidePopup.action = #selector(todoPositionChanged(_:))
        sideRow.addArrangedSubview(sideLabel)
        sideRow.addArrangedSubview(sidePopup)
        let widthLabel = NSTextField(labelWithString: "Width:")
        widthLabel.textColor = .secondaryLabelColor
        let widthField = NSTextField(string: String(format: "%.0f", store.config.todoSidebarWidth))
        widthField.alignment = .right
        widthField.target = self
        widthField.action = #selector(todoWidthChanged(_:))
        widthField.widthAnchor.constraint(equalToConstant: 80).isActive = true
        let widthUnit = NSTextField(labelWithString: "px")
        widthUnit.textColor = .secondaryLabelColor
        sideRow.addArrangedSubview(widthLabel)
        sideRow.addArrangedSubview(widthField)
        sideRow.addArrangedSubview(widthUnit)
        stack.addArrangedSubview(sideRow)

        stack.addArrangedSubview(extrasCheckbox("In Todo mode, stashing a window also files it in the todo list",
                                               on: store.config.todoAutoHideStashed,
                                               #selector(toggleTodoAutoHide)))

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
        let styleLabel = NSTextField(labelWithString: "Icon:")
        styleLabel.textColor = .secondaryLabelColor
        let stylePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        for style in MenuBarIconStyle.allCases {
            stylePopup.addItem(withTitle: style.title)
        }
        if let index = MenuBarIconStyle.allCases.firstIndex(of: store.config.menuBarIconStyle) {
            stylePopup.selectItem(at: index)
        }
        stylePopup.target = self
        stylePopup.action = #selector(menuBarIconStyleChanged(_:))
        styleRow.addArrangedSubview(styleLabel)
        styleRow.addArrangedSubview(stylePopup)
        let sizeSlider = NSSlider(value: store.config.menuBarIconSize, minValue: 10, maxValue: 28,
                                  target: self, action: #selector(menuBarIconSizeChanged(_:)))
        sizeSlider.widthAnchor.constraint(equalToConstant: 140).isActive = true
        iconSizeLabel = NSTextField(labelWithString: String(format: "%.0f px", store.config.menuBarIconSize))
        iconSizeLabel?.textColor = .secondaryLabelColor
        styleRow.addArrangedSubview(iconSizeLabel!)
        styleRow.addArrangedSubview(sizeSlider)
        stack.addArrangedSubview(styleRow)

        return container
    }

    @objc private func toggleHideMenuBarIcon(_ sender: NSButton) {
        store.update { $0.hideMenuBarIcon = sender.state == .on }
    }

    @objc private func menuBarIconStyleChanged(_ sender: NSPopUpButton) {
        let styles = MenuBarIconStyle.allCases
        let index = min(max(sender.indexOfSelectedItem, 0), styles.count - 1)
        store.update { $0.menuBarIconStyle = styles[index] }
    }

    @objc private func menuBarIconSizeChanged(_ sender: NSSlider) {
        let value = Double(sender.doubleValue)
        store.update { $0.menuBarIconSize = value }
        iconSizeLabel?.stringValue = String(format: "%.0f px", value)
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
            empty.textColor = .secondaryLabelColor
            empty.font = .systemFont(ofSize: 11)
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
            header.textColor = .secondaryLabelColor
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
        let container = NSView()

        previewView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(previewView)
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
        areaControls = controls
        container.addSubview(controls)

        let header = NSTextField(labelWithString: "Snap Areas")
        header.font = .boldSystemFont(ofSize: 13)
        controls.addArrangedSubview(header)

        let hint = NSTextField(wrappingLabelWithString:
            "Drag on the preview to create an area. Areas can be limited to a display or orientation. Drag a window onto an area without holding a modifier to snap to it.")
        hint.textColor = .secondaryLabelColor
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
        self.addButton = addButton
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
            label.textColor = .secondaryLabelColor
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
            previewView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            previewView.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            previewView.topAnchor.constraint(equalTo: container.topAnchor, constant: 16),
            previewView.heightAnchor.constraint(equalToConstant: 260),
            controls.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            controls.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -20),
            controls.topAnchor.constraint(equalTo: previewView.bottomAnchor, constant: 12)
        ])

        return container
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
        if !areas.isEmpty {
            for field in coordFields.values { field.isEnabled = true }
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
        if let data = try? encoder.encode(store.config) {
            try? data.write(to: url, options: .atomic)
        }
    }

    @objc private func importConfig() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url,
              let data = try? Data(contentsOf: url),
              let imported = try? JSONDecoder().decode(Config.self, from: data) else {
            NSSound.beep()
            return
        }
        store.replace(with: imported)
        refreshRecorders()
        refreshSnapAreas()
        refreshAccessibilityStatus()
        let alert = NSAlert()
        alert.messageText = "Configuration imported"
        alert.informativeText = "Shortcuts and window behavior take effect immediately. Relaunch Ngotak if anything looks stale."
        alert.runModal()
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSButton) {
        let enabled = sender.state == .on
        LaunchAtLogin.set(enabled)
        store.update { $0.launchAtLogin = enabled }
    }

    @objc private func gapChanged() {
        guard let field = gapField, let value = Double(field.stringValue) else { return }
        let clamped = min(max(value, 0), 200)
        field.stringValue = String(format: "%.0f", clamped)
        store.update { $0.gap = clamped }
    }

    @objc private func edgeGapChanged(_ sender: NSTextField) {
        guard let key = sender.identifier?.rawValue,
              let value = Double(sender.stringValue) else { return }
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
        guard let field = notchField, let value = Double(field.stringValue) else { return }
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
    }

    @objc private func throwThresholdChanged(_ sender: NSTextField) {
        guard let value = Double(sender.stringValue) else { return }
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
    }

    @objc private func toggleRightClickTrigger(_ sender: NSButton) {
        store.update { $0.rightClickTriggerEnabled = sender.state == .on }
    }

    @objc private func toggleModifierOnly(_ sender: NSButton) {
        store.update { $0.modifierOnlyEnabled = sender.state == .on }
    }

    @objc private func modifierOnlyDelayChanged(_ sender: NSTextField) {
        guard let value = Double(sender.stringValue) else { return }
        let clamped = min(max(value, 0.05), 5)
        sender.stringValue = String(format: "%.2f", clamped)
        store.update { $0.modifierOnlyDelay = clamped }
    }

    @objc private func toggleTreatAllDisplaysAsOne(_ sender: NSButton) {
        store.update { $0.treatAllDisplaysAsOne = sender.state == .on }
    }

    @objc private func toggleMoveAnimations(_ sender: NSButton) {
        store.update { $0.moveAnimationsEnabled = sender.state == .on }
    }

    @objc private func moveAnimationDurationChanged(_ sender: NSTextField) {
        guard let value = Double(sender.stringValue) else { return }
        let clamped = min(max(value, 0.0), 2.0)
        sender.stringValue = String(format: "%.2f", clamped)
        store.update { $0.moveAnimationDuration = clamped }
    }

    @objc private func toggleTodoMode(_ sender: NSButton) {
        store.update { $0.todoModeEnabled = sender.state == .on }
    }

    @objc private func todoPositionChanged(_ sender: NSPopUpButton) {
        let positions = SidebarPosition.allCases
        let index = min(max(sender.indexOfSelectedItem, 0), positions.count - 1)
        store.update { $0.todoSidebarPosition = positions[index] }
    }

    @objc private func todoWidthChanged(_ sender: NSTextField) {
        guard let value = Double(sender.stringValue) else { return }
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
        store.update { $0.ignoredApps = [] }
        refreshIgnoredAppsLabel()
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
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
