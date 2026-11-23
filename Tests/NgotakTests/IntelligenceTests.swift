import XCTest
@testable import Ngotak

final class IntelligenceTests: XCTestCase {

    private static func temporaryStore() -> ConfigStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NgotakTests-\(UUID().uuidString)", isDirectory: true)
        return ConfigStore(baseDirectory: directory)
    }

    private func context(frontmost: String? = "com.apple.Safari",
                         running: [String] = ["com.apple.Safari", "com.apple.Notes"],
                         counts: [String: Int] = [:]) -> ApplicationContext {
        ApplicationContext(frontmostBundleID: frontmost,
                           runningBundleIDs: running,
                           activationCounts: counts,
                           displayCount: 2)
    }

    func testRuleMatchesOnlyWhenEveryGroupHasARunningApp() {
        let rule = IntelligenceRule(
            name: "Research",
            groups: [["com.apple.Safari", "com.google.Chrome"],
                     ["com.apple.Notes"]])
        XCTAssertTrue(rule.matches(context()))
        XCTAssertFalse(rule.matches(context(running: ["com.apple.Safari"])))
        XCTAssertTrue(rule.matches(context(running: ["com.apple.Safari", "com.apple.Notes", "x"])))
    }

    func testRuleWithNoGroupsFallsBackToMinimumRunningApps() {
        let rule = IntelligenceRule(name: "Any", groups: [], minRunningApps: 3)
        XCTAssertFalse(rule.matches(context(running: ["a", "b"])))
        XCTAssertTrue(rule.matches(context(running: ["a", "b", "c"])))
    }

    func testConfidenceIsBoostedByActivationsAndCapped() {
        let rule = IntelligenceRule(name: "R", groups: [["com.apple.Safari"]],
                                    baseConfidence: 0.95)
        XCTAssertEqual(rule.confidence(for: context()), 0.95, accuracy: 0.0001)
        let boosted = rule.confidence(for: context(counts: ["com.apple.Safari": 5]))
        XCTAssertEqual(boosted, 1.0, accuracy: 0.0001)
    }

    func testResolveSlotsSkipsDuplicatesAndOutOfRange() {
        let rule = IntelligenceRule(
            name: "Coding",
            groups: [["com.apple.Safari", "com.apple.Notes"], ["com.apple.Notes"]],
            slots: [
                IntelligenceRule.Slot(source: .group, index: 0, x: 0, y: 0, width: 0.5, height: 1),
                IntelligenceRule.Slot(source: .group, index: 1, x: 0.5, y: 0, width: 0.5, height: 1),
                IntelligenceRule.Slot(source: .group, index: 9, x: 0, y: 0, width: 1, height: 1)
            ])
        let slots = rule.resolveSlots(in: context())
        XCTAssertEqual(slots.map(\.bundleID), ["com.apple.Safari", "com.apple.Notes"])
    }

    func testFrontmostOrderSlotPrefersFrontmostApp() {
        let rule = IntelligenceRule(
            name: "Order",
            slots: [IntelligenceRule.Slot(source: .frontmostOrder, index: 0,
                                          x: 0, y: 0, width: 1, height: 1)])
        let slots = rule.resolveSlots(in: context(frontmost: "com.apple.Notes"))
        XCTAssertEqual(slots.first?.bundleID, "com.apple.Notes")
    }

    func testCooldownSuppressesSameRuleUntilItExpires() {
        let rule = IntelligenceRule(
            name: "Research",
            groups: [["com.apple.Safari"], ["com.apple.Notes"]],
            baseConfidence: 0.9,
            slots: [IntelligenceRule.Slot(source: .group, index: 0,
                                          x: 0, y: 0, width: 0.5, height: 1),
                    IntelligenceRule.Slot(source: .group, index: 1,
                                          x: 0.5, y: 0, width: 0.5, height: 1)])
        var settings = IntelligenceSettings()
        settings.enabled = true
        settings.rules = [rule]
        settings.cooldown = 300
        settings.lastSuggestionAt[rule.id.uuidString] = Date(timeIntervalSince1970: 1_000)

        let engine = IntelligenceEngine(store: Self.temporaryStore())
        let now = Date(timeIntervalSince1970: 1_100)
        XCTAssertTrue(engine.recommend(context: context(), settings: settings, now: now).isEmpty)
        XCTAssertEqual(engine.recommend(context: context(), settings: settings,
                                        now: now, ignoringCooldown: true).count, 1)

        let later = Date(timeIntervalSince1970: 1_301)
        XCTAssertEqual(engine.recommend(context: context(), settings: settings, now: later).count, 1)
    }

    func testCooldownEndsExactlyAtBoundary() {
        let rule = IntelligenceRule(
            name: "Research",
            groups: [["com.apple.Safari"]],
            baseConfidence: 0.9,
            slots: [IntelligenceRule.Slot(source: .group, index: 0,
                                          x: 0, y: 0, width: 1, height: 1)])
        var settings = IntelligenceSettings()
        settings.enabled = true
        settings.rules = [rule]
        settings.cooldown = 300
        settings.lastSuggestionAt[rule.id.uuidString] = Date(timeIntervalSince1970: 1_000)
        let engine = IntelligenceEngine(store: Self.temporaryStore())

        XCTAssertEqual(engine.recommend(
            context: context(), settings: settings,
            now: Date(timeIntervalSince1970: 1_300)).count, 1)
        XCTAssertTrue(engine.recommend(
            context: context(), settings: settings,
            now: Date(timeIntervalSince1970: 1_299)).isEmpty)
    }

    func testCooldownDoesNotTrustAClockMovedBackwards() {
        let rule = IntelligenceRule(
            name: "Research",
            groups: [["com.apple.Safari"]],
            baseConfidence: 0.9,
            slots: [IntelligenceRule.Slot(source: .group, index: 0,
                                          x: 0, y: 0, width: 1, height: 1)])
        var settings = IntelligenceSettings()
        settings.enabled = true
        settings.rules = [rule]
        settings.cooldown = 300
        // Persisted on a clock that was ahead; the current clock is behind.
        settings.lastSuggestionAt[rule.id.uuidString] = Date(timeIntervalSince1970: 10_000)
        let engine = IntelligenceEngine(store: Self.temporaryStore())

        XCTAssertEqual(engine.recommend(
            context: context(), settings: settings,
            now: Date(timeIntervalSince1970: 1_000)).count, 1)
    }

    func testHistoryConfidenceIsClampedOnDecode() throws {
        let json = #"{"confidence":1e300,"id":"00000000-0000-0000-0000-000000000001","ruleID":"00000000-0000-0000-0000-000000000002","title":"T","date":0,"accepted":false}"#
        let entry = try JSONDecoder().decode(SuggestionHistoryEntry.self,
                                             from: Data(json.utf8))
        XCTAssertEqual(entry.confidence, 1)
    }

    func testConfidencePercentCannotOverflow() {
        let suggestion = LayoutSuggestion(
            ruleID: UUID(), title: "T", rationale: "",
            confidence: 1e300,
            windows: [SuggestedWindow(bundleID: "a", x: 0, y: 0, width: 1, height: 1)])
        XCTAssertEqual(suggestion.confidencePercent, 100)

        let entry = SuggestionHistoryEntry(id: UUID(), ruleID: UUID(), title: "T",
                                           date: Date(), confidence: .nan, accepted: false)
        XCTAssertEqual(entry.confidence, 0)
    }

    func testRuleConfidenceRejectsNaN() {
        let rule = IntelligenceRule(name: "R", groups: [["com.apple.Safari"]],
                                    baseConfidence: .nan)
        XCTAssertEqual(rule.baseConfidence, 0.6)
        XCTAssertEqual(rule.confidence(for: context()), 0.6, accuracy: 0.0001)
    }

    func testMinimumConfidenceFiltersWeakMatches() {
        let rule = IntelligenceRule(
            name: "Weak",
            groups: [["com.apple.Safari"]],
            baseConfidence: 0.2,
            slots: [IntelligenceRule.Slot(source: .group, index: 0,
                                          x: 0, y: 0, width: 1, height: 1)])
        var settings = IntelligenceSettings()
        settings.enabled = true
        settings.rules = [rule]
        settings.minimumConfidence = 0.5
        let engine = IntelligenceEngine(store: Self.temporaryStore())
        XCTAssertTrue(engine.recommend(context: context(), settings: settings).isEmpty)
    }

    func testDisabledIntelligenceReturnsNothing() {
        var settings = IntelligenceSettings()
        settings.enabled = false
        settings.rules = IntelligenceRule.defaults()
        let engine = IntelligenceEngine(store: Self.temporaryStore())
        XCTAssertTrue(engine.recommend(context: context(), settings: settings).isEmpty)
    }

    func testHistoryIsCappedAndAcceptMarksTheLatestEntry() {
        var settings = IntelligenceSettings()
        let ruleID = UUID()
        for index in 0..<(IntelligenceSettings.historyLimit + 5) {
            let suggestion = LayoutSuggestion(
                ruleID: ruleID, title: "S", rationale: "",
                confidence: 0.5,
                windows: [SuggestedWindow(bundleID: "a", x: 0, y: 0, width: 1, height: 1)],
                createdAt: Date(timeIntervalSince1970: Double(index)))
            settings.recordShown(suggestion, at: Date(timeIntervalSince1970: Double(index)))
        }
        XCTAssertEqual(settings.history.count, IntelligenceSettings.historyLimit)
        XCTAssertEqual(settings.history.first?.accepted, false)
        settings.markAccepted(ruleID: ruleID)
        XCTAssertEqual(settings.history.first?.accepted, true)
    }

    func testSettingsDecodeClampsBadValues() throws {
        let json = #"{"enabled":true,"cooldown":-50,"minimumConfidence":9,"rules":[]}"#
        let settings = try JSONDecoder().decode(IntelligenceSettings.self,
                                                from: Data(json.utf8))
        XCTAssertEqual(settings.cooldown, 0)
        XCTAssertEqual(settings.minimumConfidence, 1)
        XCTAssertTrue(settings.enabled)
    }

    func testConfigDecodesWithoutIntelligenceKeys() throws {
        let config = try JSONDecoder().decode(Config.self, from: Data(#"{"gap":10}"#.utf8))
        XCTAssertFalse(config.intelligence.enabled)
        XCTAssertTrue(config.intelligence.automaticSuggestions)
        XCTAssertFalse(config.magneticSnap.enabled)
        XCTAssertFalse(config.intelligence.rules.isEmpty)
    }
}
