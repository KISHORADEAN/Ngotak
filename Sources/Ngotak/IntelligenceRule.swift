import Foundation

/// Deterministic, local rule. A rule matches when every non-empty app group
/// has at least one running member and the context has at least
/// `minRunningApps` regular apps. Higher `priority` wins between matches.
struct IntelligenceRule: Codable, Equatable, Identifiable {
    struct Slot: Codable, Equatable {
        enum Source: String, Codable {
            case group
            case frontmostOrder
        }

        var source: Source
        var index: Int
        var x: Double
        var y: Double
        var width: Double
        var height: Double

        init(source: Source, index: Int,
             x: Double, y: Double, width: Double, height: Double) {
            self.source = source
            self.index = index
            self.x = x
            self.y = y
            self.width = width
            self.height = height
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            source = (try? c.decode(Source.self, forKey: .source)) ?? .group
            index = (try? c.decode(Int.self, forKey: .index)) ?? 0
            x = Self.finite((try? c.decode(Double.self, forKey: .x)) ?? 0, 0)
            y = Self.finite((try? c.decode(Double.self, forKey: .y)) ?? 0, 0)
            width = Self.finite((try? c.decode(Double.self, forKey: .width)) ?? 1, 0.05)
            height = Self.finite((try? c.decode(Double.self, forKey: .height)) ?? 1, 0.05)
        }

        private static func finite(_ value: Double, _ fallback: Double) -> Double {
            value.isFinite ? value : fallback
        }

        private enum CodingKeys: String, CodingKey {
            case source, index, x, y, width, height
        }
    }

    var id: UUID
    var name: String
    var enabled: Bool
    var priority: Int
    var groups: [[String]]
    var minRunningApps: Int
    var baseConfidence: Double
    var slots: [Slot]

    init(id: UUID = UUID(), name: String, enabled: Bool = true,
         priority: Int = 50, groups: [[String]] = [], minRunningApps: Int = 0,
         baseConfidence: Double = 0.6, slots: [Slot] = []) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.priority = min(max(priority, 0), 100)
        self.groups = groups
        self.minRunningApps = max(0, minRunningApps)
        self.baseConfidence = baseConfidence.isFinite ? min(max(baseConfidence, 0), 1) : 0.6
        self.slots = slots
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? "Rule"
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? true
        priority = min(max((try? c.decode(Int.self, forKey: .priority)) ?? 50, 0), 100)
        groups = (try? c.decode([[String]].self, forKey: .groups)) ?? []
        minRunningApps = max(0, (try? c.decode(Int.self, forKey: .minRunningApps)) ?? 0)
        let base = (try? c.decode(Double.self, forKey: .baseConfidence)) ?? 0.6
        baseConfidence = base.isFinite ? min(max(base, 0), 1) : 0.6
        slots = (try? c.decode([Slot].self, forKey: .slots)) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, enabled, priority, groups, minRunningApps, baseConfidence, slots
    }

    func matches(_ context: ApplicationContext) -> Bool {
        guard context.runningBundleIDs.count >= minRunningApps else { return false }
        for group in groups where !group.isEmpty {
            if !group.contains(where: context.isRunning) { return false }
        }
        return true
    }

    /// Base confidence plus a small, bounded bonus for how often the matched
    /// apps have been activated in this session.
    func confidence(for context: ApplicationContext) -> Double {
        let matches = groups.flatMap { $0 }.filter(context.isRunning)
        let activations = matches.reduce(0) { $0 + min(context.activationCount(for: $1), 10) }
        let bonus = min(0.15, Double(activations) * 0.01)
        return min(max(baseConfidence + bonus, 0), 1)
    }

    /// Resolves the rule's slots to concrete running apps. Slots that cannot
    /// be filled (missing app, out-of-range index, duplicate app) are skipped;
    /// the caller reports incomplete restoration instead of crashing.
    func resolveSlots(in context: ApplicationContext) -> [ResolvedSlot] {
        var used: Set<String> = []
        var result: [ResolvedSlot] = []
        let ordered = context.orderedBundleIDs
        for slot in slots {
            let bundleID: String?
            switch slot.source {
            case .group:
                guard groups.indices.contains(slot.index) else { continue }
                bundleID = groups[slot.index].first {
                    context.isRunning($0) && !used.contains($0)
                }
            case .frontmostOrder:
                bundleID = slot.index >= 0 && slot.index < ordered.count
                    ? ordered[slot.index]
                    : nil
            }
            guard let bundleID, !used.contains(bundleID) else { continue }
            let rect = CGRect(x: slot.x, y: slot.y, width: slot.width, height: slot.height)
            guard rect.isFinite, rect.width > 0, rect.height > 0 else { continue }
            used.insert(bundleID)
            result.append(ResolvedSlot(bundleID: bundleID,
                                       x: slot.x, y: slot.y,
                                       width: slot.width, height: slot.height))
        }
        return result
    }

    static func defaults() -> [IntelligenceRule] {
        [
            IntelligenceRule(
                name: "Coding",
                priority: 80,
                groups: [
                    ["com.microsoft.VSCode", "com.apple.dt.Xcode", "com.todesktop.230313mzl4w4u92",
                     "com.sublimetext.4", "dev.zed.Zed"],
                    ["com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable"]
                ],
                baseConfidence: 0.72,
                slots: [
                    Slot(source: .group, index: 0, x: 0, y: 0, width: 0.65, height: 1),
                    Slot(source: .group, index: 1, x: 0.65, y: 0, width: 0.35, height: 1)
                ]),
            IntelligenceRule(
                name: "Research",
                priority: 60,
                groups: [
                    ["com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox",
                     "company.thebrowser.Browser", "com.microsoft.edgemac"],
                    ["com.apple.Notes", "md.obsidian", "notion.id", "net.shinyfrog.bear"]
                ],
                baseConfidence: 0.66,
                slots: [
                    Slot(source: .group, index: 0, x: 0, y: 0, width: 0.70, height: 1),
                    Slot(source: .group, index: 1, x: 0.70, y: 0, width: 0.30, height: 1)
                ]),
            IntelligenceRule(
                name: "Productivity",
                priority: 40,
                minRunningApps: 2,
                baseConfidence: 0.52,
                slots: [
                    Slot(source: .frontmostOrder, index: 0, x: 0, y: 0, width: 0.60, height: 1),
                    Slot(source: .frontmostOrder, index: 1, x: 0.60, y: 0, width: 0.40, height: 1)
                ])
        ]
    }
}

/// A rule slot resolved to a concrete running application.
struct ResolvedSlot: Equatable {
    var bundleID: String
    var x: Double
    var y: Double
    var width: Double
    var height: Double
}
