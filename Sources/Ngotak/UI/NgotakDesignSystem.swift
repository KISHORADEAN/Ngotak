import AppKit

/// Central design tokens for Ngotak's AppKit UI.
///
/// Every value here maps to a native macOS semantic colour or system font, so
/// Light, Dark and the user's accent colour all work without extra code.
/// Views should read from `Theme` instead of hardcoding colours, fonts or gaps.
enum Theme {

    // MARK: Colours

    enum Color {
        /// Window/content background.
        static let background = NSColor.windowBackgroundColor
        /// Sidebar and grouped-row surface.
        static let sidebar = NSColor.underPageBackgroundColor
        /// Card surface inside a pane, slightly raised from the background.
        static let card = dynamic(light: 0xFAFAFC, dark: 0x3A3A3C)
        /// Selected navigation row.
        static let selection = NSColor.controlAccentColor.withAlphaComponent(0.12)
        /// Hairline between rows and panes.
        static let separator = NSColor.separatorColor
        /// Card outline.
        static let border = NSColor.separatorColor.withAlphaComponent(0.6)

        static let textPrimary = NSColor.labelColor
        static let textSecondary = NSColor.secondaryLabelColor
        static let textTertiary = NSColor.tertiaryLabelColor

        static let accent = NSColor.controlAccentColor
        static let success = NSColor.systemGreen
        static let warning = NSColor.systemOrange
        static let danger = NSColor.systemRed

        /// Builds a colour that adapts to Light/Dark without hardcoding it in views.
        private static func dynamic(light: UInt32, dark: UInt32) -> NSColor {
            NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return NSColor(hex: isDark ? dark : light)
            }
        }
    }

    // MARK: Typography

    enum Font {
        static let title = NSFont.systemFont(ofSize: 22, weight: .semibold)
        static let sectionTitle = NSFont.systemFont(ofSize: 13, weight: .semibold)
        /// Small all-caps group label above a card.
        static let groupLabel = NSFont.systemFont(ofSize: 10, weight: .semibold)
        static let body = NSFont.systemFont(ofSize: 13, weight: .regular)
        static let bodyEmphasised = NSFont.systemFont(ofSize: 13, weight: .medium)
        static let secondary = NSFont.systemFont(ofSize: 11, weight: .regular)
        static let caption = NSFont.systemFont(ofSize: 10, weight: .regular)
        static let shortcut = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)
        static let sidebar = NSFont.systemFont(ofSize: 13, weight: .regular)
        static let sidebarSelected = NSFont.systemFont(ofSize: 13, weight: .semibold)
    }

    // MARK: Spacing — a single 4pt scale

    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let xxxl: CGFloat = 32

        /// Standard content inset from the pane edge.
        static let contentInset: CGFloat = 32
        /// Inset of a row inside a card.
        static let rowInset: CGFloat = 16
        /// Height of a two-line settings row.
        static let rowHeight: CGFloat = 50
        /// Height of a one-line settings row.
        static let compactRowHeight: CGFloat = 40
        /// Sidebar width, matching System Settings proportions.
        static let sidebarWidth: CGFloat = 220
    }

    enum Radius {
        static let small: CGFloat = 6
        static let medium: CGFloat = 8
        static let large: CGFloat = 10
    }

    // MARK: Motion

    enum Motion {
        /// True when the user asked macOS to reduce motion.
        static var isReduced: Bool {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }

        /// Short, purposeful duration; zero when Reduce Motion is on.
        static func duration(_ normal: TimeInterval = 0.18) -> TimeInterval {
            isReduced ? 0 : normal
        }

        /// Animates a change unless Reduce Motion is enabled.
        static func run(_ changes: @escaping () -> Void, completion: (() -> Void)? = nil) {
            let duration = duration()
            guard duration > 0 else {
                changes()
                completion?()
                return
            }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = duration
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                changes()
            } completionHandler: {
                completion?()
            }
        }
    }
}

// MARK: - Small shared components

/// All-caps group label shown above a card ("STARTUP", "APPEARANCE").
final class GroupLabel: NSTextField {
    init(_ text: String) {
        super.init(frame: .zero)
        stringValue = text.uppercased()
        font = Theme.Font.groupLabel
        textColor = Theme.Color.textTertiary
        isEditable = false
        isBordered = false
        drawsBackground = false
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(text)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// Rounded container that groups related settings rows.
final class SettingsCard: NSView {
    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Theme.Radius.large
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = Theme.Color.card.cgColor
        layer?.borderColor = Theme.Color.border.cgColor
        layer?.borderWidth = 1
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = Theme.Color.card.cgColor
            layer?.borderColor = Theme.Color.border.cgColor
        }
    }
}

/// One settings row: title, optional subtitle, and a trailing control.
/// Rows are laid out by the caller; this view only draws the text block so
/// existing controls (switches, popups, sliders) can be attached as `accessory`.
final class SettingsRow: NSView {
    let titleLabel = NSTextField(labelWithString: "")
    let subtitleLabel = NSTextField(labelWithString: "")
    private let separator = NSBox()

    init(title: String, subtitle: String?, showsSeparator: Bool = true) {
        super.init(frame: .zero)

        titleLabel.stringValue = title
        titleLabel.font = subtitle == nil ? Theme.Font.body : Theme.Font.bodyEmphasised
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.lineBreakMode = .byTruncatingTail

        addSubview(titleLabel)
        addSubview(subtitleLabel)

        subtitleLabel.stringValue = subtitle ?? ""
        subtitleLabel.font = Theme.Font.secondary
        subtitleLabel.textColor = Theme.Color.textSecondary
        subtitleLabel.lineBreakMode = .byWordWrapping
        subtitleLabel.maximumNumberOfLines = 0
        subtitleLabel.preferredMaxLayoutWidth = 420
        subtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        subtitleLabel.isHidden = subtitle == nil
        if subtitle == nil {
            subtitleLabel.heightAnchor.constraint(equalToConstant: 0).isActive = true
        }

        separator.boxType = .separator
        separator.isHidden = !showsSeparator
        addSubview(separator)

        setAccessibilityRole(.group)
        setAccessibilityLabel(subtitle.map { "\(title). \($0)" } ?? title)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        separator.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Theme.Spacing.rowInset),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: Theme.Spacing.m),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Theme.Spacing.l),

            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: Theme.Spacing.xxs),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Theme.Spacing.l),
            subtitleLabel.bottomAnchor.constraint(equalTo: separator.topAnchor, constant: -Theme.Spacing.m),

            separator.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Theme.Spacing.rowInset),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Theme.Spacing.rowInset),
            separator.bottomAnchor.constraint(equalTo: bottomAnchor),
            separator.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Hides the hairline under the last row of a card.
    func setSeparatorHidden(_ hidden: Bool) {
        separator.isHidden = hidden
    }

    /// Places a control on the trailing edge, vertically centred on the title.
    func setAccessory(_ view: NSView) {
        addSubview(view)
        view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            view.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Theme.Spacing.rowInset),
            view.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.leadingAnchor, constant: -Theme.Spacing.m),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.leadingAnchor, constant: -Theme.Spacing.m)
        ])
    }

    override func layout() {
        super.layout()
        let width = subtitleLabel.frame.width
        if width > 0, abs(subtitleLabel.preferredMaxLayoutWidth - width) > 1 {
            subtitleLabel.preferredMaxLayoutWidth = width
        }
    }
}

/// Empty-state block: icon-free by design, just a title and one sentence.
final class EmptyStateView: NSView {
    init(title: String, message: String) {
        super.init(frame: .zero)
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = Theme.Font.bodyEmphasised
        titleLabel.textColor = Theme.Color.textSecondary
        titleLabel.alignment = .center

        let messageLabel = NSTextField(wrappingLabelWithString: message)
        messageLabel.font = Theme.Font.secondary
        messageLabel.textColor = Theme.Color.textTertiary
        messageLabel.alignment = .center

        let stack = NSStackView(views: [titleLabel, messageLabel])
        stack.orientation = .vertical
        stack.spacing = Theme.Spacing.xs
        stack.alignment = .centerX
        addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 320)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// Monospaced badge for a keyboard shortcut, e.g. "⌃⌥←".
final class ShortcutBadge: NSView {
    init(_ shortcut: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Theme.Radius.small
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = Theme.Color.separator.withAlphaComponent(0.35).cgColor

        let label = NSTextField(labelWithString: shortcut)
        label.font = Theme.Font.shortcut
        label.textColor = Theme.Color.textSecondary
        addSubview(label)
        label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Theme.Spacing.s),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Theme.Spacing.s),
            label.topAnchor.constraint(equalTo: topAnchor, constant: Theme.Spacing.xxs),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Theme.Spacing.xxs)
        ])
        setAccessibilityRole(.staticText)
        setAccessibilityLabel("Shortcut \(shortcut)")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}
