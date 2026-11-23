import AppKit

extension Notification.Name {
    /// Posted by Settings → Intelligence → “Suggest Now” so AppDelegate can
    /// present the recommendation without duplicating UI wiring here.
    static let ngotakRequestIntelligenceSuggestion =
        Notification.Name("NgotakRequestIntelligenceSuggestion")
}

/// Local rule-based recommendation engine. No network, no API keys and no
/// model files. It only reads the ApplicationContext snapshot it is given.
final class IntelligenceEngine {
    static let shared = IntelligenceEngine()

    private let store: ConfigStore

    init(store: ConfigStore = .shared) {
        self.store = store
    }

    /// All matching suggestions, ordered by rule priority then confidence.
    /// Cooldown suppresses the same rule until `settings.cooldown` elapses.
    func recommend(context: ApplicationContext,
                   settings: IntelligenceSettings,
                   now: Date = Date(),
                   ignoringCooldown: Bool = false) -> [LayoutSuggestion] {
        guard settings.enabled else { return [] }
        var matches: [(suggestion: LayoutSuggestion, priority: Int)] = []
        for rule in settings.rules where rule.enabled && rule.matches(context) {
            if !ignoringCooldown,
               let last = settings.lastSuggestionAt[rule.id.uuidString] {
                // A clock set backwards makes elapsed negative. Treat that as
                // "not on cooldown" instead of suppressing the rule until the
                // wall clock catches up (possibly across restarts).
                let elapsed = now.timeIntervalSince(last)
                if elapsed >= 0 && elapsed < settings.cooldown { continue }
            }
            let confidence = rule.confidence(for: context)
            guard confidence >= settings.minimumConfidence else { continue }
            let windows = rule.resolveSlots(in: context).map { slot in
                SuggestedWindow(bundleID: slot.bundleID,
                                appName: appName(for: slot.bundleID),
                                x: slot.x, y: slot.y,
                                width: slot.width, height: slot.height)
            }
            guard !windows.isEmpty else { continue }
            let suggestion = LayoutSuggestion(
                ruleID: rule.id,
                title: "\(rule.name) Workspace",
                rationale: rationale(for: rule, context: context),
                confidence: confidence,
                windows: windows,
                createdAt: now)
            matches.append((suggestion, rule.priority))
        }
        return matches
            .sorted {
                $0.priority == $1.priority
                    ? $0.suggestion.confidence > $1.suggestion.confidence
                    : $0.priority > $1.priority
            }
            .map(\.suggestion)
    }

    func topSuggestion(context: ApplicationContext,
                       settings: IntelligenceSettings,
                       now: Date = Date(),
                       ignoringCooldown: Bool = false) -> LayoutSuggestion? {
        recommend(context: context, settings: settings, now: now,
                  ignoringCooldown: ignoringCooldown).first
    }

    /// Records a presentation for history and cooldown. Persisting through
    /// ConfigStore keeps the existing single-source config format.
    func recordShown(_ suggestion: LayoutSuggestion, at date: Date = Date()) {
        store.update { config in
            config.intelligence.recordShown(suggestion, at: date)
        }
    }

    func markAccepted(ruleID: UUID) {
        store.update { config in
            config.intelligence.markAccepted(ruleID: ruleID)
        }
    }

    func clearHistory() {
        store.update { config in
            config.intelligence.clearHistory()
        }
    }

    func record(recent limit: Int = 20) -> [SuggestionHistoryEntry] {
        Array(store.config.intelligence.history.prefix(max(0, limit)))
    }

    private func appName(for bundleID: String) -> String? {
        NSWorkspace.shared.runningApplications
            .first { $0.bundleIdentifier == bundleID }?
            .localizedName
    }

    private func rationale(for rule: IntelligenceRule,
                           context: ApplicationContext) -> String {
        let names = rule.groups
            .compactMap { context.preferredBundle(in: $0) }
            .compactMap { appName(for: $0) }
        if !names.isEmpty {
            return "Matched " + names.prefix(3).joined(separator: " + ") + "."
        }
        return "Based on your active applications and this rule's priority."
    }
}
