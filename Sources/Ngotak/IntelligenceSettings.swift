import Foundation

/// Intelligence is recommendation-only by default and fully local. Settings
/// live inside Config so existing config.json files keep working: every new
/// key decodes with a safe default.
struct IntelligenceSettings: Codable, Equatable {
    var enabled = false
    var automaticSuggestions = true
    var contextDetectionEnabled = true
    /// Minimum seconds between automatic suggestions for the same rule.
    var cooldown: Double = 300
    var minimumConfidence: Double = 0.35
    var history: [SuggestionHistoryEntry] = []
    var rules: [IntelligenceRule] = IntelligenceRule.defaults()
    /// Last automatic presentation per rule id, used for cooldown checks.
    var lastSuggestionAt: [String: Date] = [:]

    static let historyLimit = 50

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? false
        automaticSuggestions = (try? c.decode(Bool.self, forKey: .automaticSuggestions)) ?? true
        contextDetectionEnabled = (try? c.decode(Bool.self, forKey: .contextDetectionEnabled)) ?? true
        let cooldownValue = (try? c.decode(Double.self, forKey: .cooldown)) ?? 300
        cooldown = cooldownValue.isFinite ? min(max(cooldownValue, 0), 86_400) : 300
        let minimum = (try? c.decode(Double.self, forKey: .minimumConfidence)) ?? 0.35
        minimumConfidence = minimum.isFinite ? min(max(minimum, 0), 1) : 0.35
        history = Array(((try? c.decode([SuggestionHistoryEntry].self, forKey: .history)) ?? [])
            .prefix(Self.historyLimit))
        rules = (try? c.decode([IntelligenceRule].self, forKey: .rules)) ?? IntelligenceRule.defaults()
        lastSuggestionAt = (try? c.decode([String: Date].self, forKey: .lastSuggestionAt)) ?? [:]
    }

    private enum CodingKeys: String, CodingKey {
        case enabled, automaticSuggestions, contextDetectionEnabled, cooldown
        case minimumConfidence, history, rules, lastSuggestionAt
    }

    mutating func recordShown(_ suggestion: LayoutSuggestion, at date: Date = Date()) {
        lastSuggestionAt[suggestion.ruleID.uuidString] = date
        history.insert(SuggestionHistoryEntry(id: UUID(),
                                              ruleID: suggestion.ruleID,
                                              title: suggestion.title,
                                              date: date,
                                              confidence: suggestion.confidence,
                                              accepted: false),
                       at: 0)
        if history.count > Self.historyLimit {
            history.removeLast(history.count - Self.historyLimit)
        }
    }

    mutating func markAccepted(ruleID: UUID, at date: Date = Date()) {
        guard let index = history.firstIndex(where: { $0.ruleID == ruleID && !$0.accepted }) else {
            return
        }
        history[index].accepted = true
        history[index].date = date
    }

    mutating func clearHistory() {
        history.removeAll()
        lastSuggestionAt.removeAll()
    }
}
