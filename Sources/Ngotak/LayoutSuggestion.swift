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
        self.confidence = min(max(confidence, 0), 1)
        self.windows = windows
        self.createdAt = createdAt
    }

    var confidencePercent: Int {
        Int((confidence * 100).rounded())
    }
}

struct SuggestionHistoryEntry: Codable, Equatable, Identifiable {
    var id: UUID
    var ruleID: UUID
    var title: String
    var date: Date
    var confidence: Double
    var accepted: Bool
}
