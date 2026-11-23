import AppKit

/// Borderless panel that can take key focus after a click, so Escape can dismiss it.
private final class SuggestionPanel: NSPanel {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}

/// Small, non-activating recommendation card. Shown only after an explicit
/// opt-in; applying is always a user click. It never moves windows by itself.
final class IntelligenceSuggestionPanel {
    private var panel: NSPanel?
    private var hideTimer: Timer?
    private var suggestion: LayoutSuggestion?
    private var onApply: ((LayoutSuggestion) -> Void)?
    private var onDismiss: (() -> Void)?

    func show(_ suggestion: LayoutSuggestion,
              onApply: @escaping (LayoutSuggestion) -> Void,
              onDismiss: (() -> Void)? = nil) {
        dismiss(notify: false)
        self.suggestion = suggestion
        self.onApply = onApply
        self.onDismiss = onDismiss

        let size = NSSize(width: 360, height: 190)
        let panel = SuggestionPanel(contentRect: NSRect(origin: .zero, size: size),
                                    styleMask: [.borderless, .nonactivatingPanel],
                                    backing: .buffered,
                                    defer: false)
        panel.onEscape = { [weak self] in self?.dismiss(notify: true) }
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.becomesKeyOnlyIfNeeded = true

        let effect = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 12
        effect.layer?.masksToBounds = true
        effect.setAccessibilityLabel("Ngotak layout suggestion")
        panel.contentView = effect

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: effect.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: effect.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: effect.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: effect.bottomAnchor, constant: -14)
        ])

        let title = NSTextField(labelWithString: suggestion.title)
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        title.textColor = .labelColor

        let rationale = NSTextField(wrappingLabelWithString: suggestion.rationale)
        rationale.font = .systemFont(ofSize: 12)
        rationale.textColor = .secondaryLabelColor
        rationale.preferredMaxLayoutWidth = 328

        let confidenceRow = NSStackView()
        confidenceRow.orientation = .horizontal
        confidenceRow.spacing = 10
        let confidenceLabel = NSTextField(
            labelWithString: "Confidence \(suggestion.confidencePercent)%")
        confidenceLabel.font = .systemFont(ofSize: 11)
        confidenceLabel.textColor = .secondaryLabelColor
        let bar = NSProgressIndicator()
        bar.style = .bar
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = 1
        bar.doubleValue = suggestion.confidence
        bar.controlSize = .small
        bar.widthAnchor.constraint(equalToConstant: 150).isActive = true
        confidenceRow.addArrangedSubview(confidenceLabel)
        confidenceRow.addArrangedSubview(bar)

        let safety = NSTextField(labelWithString: "Ngotak moves windows only when you click Apply.")
        safety.font = Theme.Font.secondary
        safety.textColor = Theme.Color.textTertiary

        let buttons = NSStackView()
        buttons.orientation = .horizontal
        buttons.spacing = 8
        let dismiss = NSButton(title: "Dismiss", target: self, action: #selector(dismissTapped))
        dismiss.bezelStyle = .rounded
        dismiss.keyEquivalent = "\r"
        let apply = NSButton(title: "Apply", target: self, action: #selector(applyTapped))
        apply.bezelStyle = .rounded
        apply.keyEquivalent = ""
        buttons.addArrangedSubview(NSView())
        (buttons.arrangedSubviews.first)?.setContentHuggingPriority(.defaultLow, for: .horizontal)
        buttons.addArrangedSubview(dismiss)
        buttons.addArrangedSubview(apply)

        stack.addArrangedSubview(title)
        stack.addArrangedSubview(rationale)
        stack.addArrangedSubview(confidenceRow)
        stack.addArrangedSubview(safety)
        stack.addArrangedSubview(buttons)
        buttons.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        // Escape closes the card; Return must not apply a layout change by accident.
        if let screen = NSScreen.screens.first(where: {
            NSMouseInRect(NSEvent.mouseLocation, $0.frame, false)
        }) ?? NSScreen.main ?? NSScreen.screens.first {
            let visible = screen.visibleFrame
            let origin = NSPoint(x: visible.maxX - size.width - 18,
                                 y: visible.maxY - size.height - 18)
            panel.setFrameOrigin(origin)
        }
        panel.orderFrontRegardless()
        self.panel = panel

        if !NSWorkspace.shared.isVoiceOverEnabled {
            scheduleAutoDismiss()
        }
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [
            .announcement: "\(suggestion.title). \(suggestion.rationale). Press Return to dismiss.",
            .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
    }

    /// Pauses while the pointer rests on the card, so reading does not race the timer.
    private func scheduleAutoDismiss() {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: false) { [weak self] _ in
            guard let self, let panel = self.panel else { return }
            if panel.frame.contains(NSEvent.mouseLocation) {
                self.scheduleAutoDismiss()
            } else {
                self.dismiss(notify: false)
            }
        }
    }

    func dismiss(notify: Bool = false) {
        hideTimer?.invalidate()
        hideTimer = nil
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
        let callback = onDismiss
        onDismiss = nil
        onApply = nil
        suggestion = nil
        if notify { callback?() }
    }

    @objc private func applyTapped() {
        guard let suggestion, let onApply else { return }
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
        hideTimer?.invalidate()
        hideTimer = nil
        self.suggestion = nil
        self.onApply = nil
        self.onDismiss = nil
        onApply(suggestion)
    }

    @objc private func dismissTapped() {
        dismiss(notify: true)
    }
}
