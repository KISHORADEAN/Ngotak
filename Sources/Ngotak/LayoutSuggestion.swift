import Foundation

/// One window in a recommendation: a running app and its target fractions
/// (0…1) inside the target display's visible frame.
struct SuggestedWindow: Codable, Equatable {
    var bundleID: String
    var appName: String?
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    init(bundleID: String, appName: String? = nil,
         x: Double, y: Double, width: Double, height: Double) {
        self.bundleID = bundleID
        self.appName = appName
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

struct LayoutSuggestion: Codable, Equatable, Identifiable {
    var id: UUID
    var ruleID: UUID
    var title: String
    var rationale: String
    var confidence: Double
    var windows: [SuggestedWindow]
    var createdAt: Date

    init(id: UUID = UUID(), ruleID: UUID, title: String, rationale: String,
         confidence: Double, windows: [SuggestedWindow], createdAt: Date = Date()) {
        self.id = id
        self.ruleID = ruleID
        self.title = title
        self.rationale = rationale
        self.confidence = Self.safeConfidence(confidence)
        self.windows = windows
        self.createdAt = createdAt
    }

    private static func safeConfidence(_ value: Double) -> Double {
        value.isFinite ? min(max(value, 0), 1) : 0
    }

    var confidencePercent: Int {
        Int((Self.safeConfidence(confidence) * 100).rounded())
    }
}

struct SuggestionHistoryEntry: Codable, Equatable, Identifiable {
    var id: UUID
    var ruleID: UUID
    var title: String
    var date: Date
    var confidence: Double
    var accepted: Bool

    init(id: UUID, ruleID: UUID, title: String, date: Date,
         confidence: Double, accepted: Bool) {
        self.id = id
        self.ruleID = ruleID
        self.title = title
        self.date = date
        self.confidence = confidence.isFinite ? min(max(confidence, 0), 1) : 0
        self.accepted = accepted
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        ruleID = (try? c.decode(UUID.self, forKey: .ruleID)) ?? UUID()
        title = (try? c.decode(String.self, forKey: .title)) ?? "Workspace"
        date = (try? c.decode(Date.self, forKey: .date)) ?? Date()
        let value = (try? c.decode(Double.self, forKey: .confidence)) ?? 0
        // 1e300 here used to trap confidencePercent and crash Settings on open.
        confidence = value.isFinite ? min(max(value, 0), 1) : 0
        accepted = (try? c.decode(Bool.self, forKey: .accepted)) ?? false
    }

    private enum CodingKeys: String, CodingKey {
        case id, ruleID, title, date, confidence, accepted
    }
}
