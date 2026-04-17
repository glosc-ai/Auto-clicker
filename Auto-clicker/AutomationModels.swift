//
//  AutomationModels.swift
//  Auto-clicker
//
//  Created by XiaoM on 2026/4/16.
//

import Foundation
import SwiftData

enum AutomationActionKind: String, Codable, CaseIterable, Identifiable {
    case tap
    case hold
    case drag

    var id: Self { self }

    var title: String {
        rawValue.capitalized
    }

    var needsEndPoint: Bool {
        self == .drag
    }

    var needsDuration: Bool {
        self != .tap
    }
}

@Model
final class AutomationScript {
    var name: String
    var createdAt: Date
    var repeatCount: Int
    var scheduledStartAt: Date?
    var scheduledEndAt: Date?
    var floatingBallEnabled: Bool

    @Relationship(deleteRule: .cascade, inverse: \AutomationAction.script)
    var actions: [AutomationAction]

    init(
        name: String,
        createdAt: Date = .now,
        repeatCount: Int = 1,
        scheduledStartAt: Date? = nil,
        scheduledEndAt: Date? = nil,
        floatingBallEnabled: Bool = true,
        actions: [AutomationAction] = []
    ) {
        self.name = name
        self.createdAt = createdAt
        self.repeatCount = max(1, repeatCount)
        self.scheduledStartAt = scheduledStartAt
        self.scheduledEndAt = scheduledEndAt
        self.floatingBallEnabled = floatingBallEnabled
        self.actions = actions

        for action in actions {
            action.script = self
        }

        normalizeActionOrder()
    }

    var displayName: String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? "Untitled Script" : trimmedName
    }

    var actionCountSummary: String {
        let count = orderedActions.count
        return count == 1 ? "1 action" : "\(count) actions"
    }

    var orderedActions: [AutomationAction] {
        actions.sorted { $0.sortOrder < $1.sortOrder }
    }

    var simultaneousBatchCount: Int {
        var count = 0
        var previousGroup: Int?

        for action in orderedActions {
            if action.simultaneousGroup != previousGroup {
                count += 1
                previousGroup = action.simultaneousGroup
            }
        }

        return count
    }

    var normalizedRepeatCount: Int {
        max(1, repeatCount)
    }

    var hasSchedule: Bool {
        scheduledStartAt != nil || scheduledEndAt != nil
    }

    var nextSimultaneousGroup: Int {
        (orderedActions.map(\.simultaneousGroup).max() ?? 0) + 1
    }

    func makeDefaultAction() -> AutomationAction {
        AutomationAction.makeDefault(
            sortOrder: orderedActions.count,
            simultaneousGroup: nextSimultaneousGroup,
            script: self
        )
    }

    func normalizeActionOrder() {
        for (index, action) in orderedActions.enumerated() {
            action.sortOrder = index

            if action.simultaneousGroup <= 0 {
                action.simultaneousGroup = index + 1
            }
        }
    }
}

@Model
final class AutomationAction {
    var kindRawValue: String
    var sortOrder: Int
    var simultaneousGroup: Int
    var startX: Double
    var startY: Double
    var endX: Double
    var endY: Double
    var duration: Double
    var interval: Double
    var randomOffsetRange: Double
    var randomIntervalRange: Double
    var script: AutomationScript?

    init(
        kind: AutomationActionKind = .tap,
        sortOrder: Int = 0,
        simultaneousGroup: Int = 1,
        startX: Double = 0.5,
        startY: Double = 0.5,
        endX: Double = 0.5,
        endY: Double = 0.5,
        duration: Double = 0.2,
        interval: Double = 0.5,
        randomOffsetRange: Double = 0,
        randomIntervalRange: Double = 0,
        script: AutomationScript? = nil
    ) {
        self.kindRawValue = kind.rawValue
        self.sortOrder = sortOrder
        self.simultaneousGroup = max(1, simultaneousGroup)
        self.startX = startX
        self.startY = startY
        self.endX = endX
        self.endY = endY
        self.duration = duration
        self.interval = interval
        self.randomOffsetRange = randomOffsetRange
        self.randomIntervalRange = randomIntervalRange
        self.script = script
    }

    var kind: AutomationActionKind {
        get {
            AutomationActionKind(rawValue: kindRawValue) ?? .tap
        }
        set {
            kindRawValue = newValue.rawValue
        }
    }

    var summary: String {
        let randomizationSummary = randomizationSummarySuffix

        switch kind {
        case .tap:
            return "Tap at \(formattedValue(startX)), \(formattedValue(startY)) then wait \(formattedValue(interval))s\(randomizationSummary)"
        case .hold:
            return "Hold at \(formattedValue(startX)), \(formattedValue(startY)) for \(formattedValue(duration))s then wait \(formattedValue(interval))s\(randomizationSummary)"
        case .drag:
            return "Drag \(formattedValue(startX)), \(formattedValue(startY)) → \(formattedValue(endX)), \(formattedValue(endY)) in \(formattedValue(duration))s then wait \(formattedValue(interval))s\(randomizationSummary)"
        }
    }

    var normalizedRandomOffsetRange: Double {
        max(0, randomOffsetRange)
    }

    var normalizedRandomIntervalRange: Double {
        max(0, randomIntervalRange)
    }

    var batchLabel: String {
        "Group \(simultaneousGroup)"
    }

    static func makeDefault(
        sortOrder: Int,
        simultaneousGroup: Int = 1,
        script: AutomationScript? = nil
    ) -> AutomationAction {
        AutomationAction(sortOrder: sortOrder, simultaneousGroup: simultaneousGroup, script: script)
    }

    private var randomizationSummarySuffix: String {
        var components: [String] = []

        if normalizedRandomOffsetRange > 0 {
            components.append("offset ±\(formattedValue(normalizedRandomOffsetRange))")
        }

        if normalizedRandomIntervalRange > 0 {
            components.append("wait ±\(formattedValue(normalizedRandomIntervalRange))s")
        }

        guard !components.isEmpty else {
            return ""
        }

        return " (\(components.joined(separator: ", ")) )"
            .replacingOccurrences(of: " )", with: ")")
    }

    private func formattedValue(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }

        return value.formatted(.number.precision(.fractionLength(0 ... 2)))
    }
}
