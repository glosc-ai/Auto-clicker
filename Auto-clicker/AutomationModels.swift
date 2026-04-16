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

    @Relationship(deleteRule: .cascade, inverse: \AutomationAction.script)
    var actions: [AutomationAction]

    init(name: String, createdAt: Date = .now, actions: [AutomationAction] = []) {
        self.name = name
        self.createdAt = createdAt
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

    func makeDefaultAction() -> AutomationAction {
        AutomationAction.makeDefault(sortOrder: orderedActions.count, script: self)
    }

    func normalizeActionOrder() {
        for (index, action) in orderedActions.enumerated() {
            action.sortOrder = index
        }
    }
}

@Model
final class AutomationAction {
    var kindRawValue: String
    var sortOrder: Int
    var startX: Double
    var startY: Double
    var endX: Double
    var endY: Double
    var duration: Double
    var interval: Double
    var script: AutomationScript?

    init(
        kind: AutomationActionKind = .tap,
        sortOrder: Int = 0,
        startX: Double = 0.5,
        startY: Double = 0.5,
        endX: Double = 0.5,
        endY: Double = 0.5,
        duration: Double = 0.2,
        interval: Double = 0.5,
        script: AutomationScript? = nil
    ) {
        self.kindRawValue = kind.rawValue
        self.sortOrder = sortOrder
        self.startX = startX
        self.startY = startY
        self.endX = endX
        self.endY = endY
        self.duration = duration
        self.interval = interval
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
        switch kind {
        case .tap:
            return "Tap at \(formattedValue(startX)), \(formattedValue(startY)) then wait \(formattedValue(interval))s"
        case .hold:
            return "Hold at \(formattedValue(startX)), \(formattedValue(startY)) for \(formattedValue(duration))s then wait \(formattedValue(interval))s"
        case .drag:
            return "Drag \(formattedValue(startX)), \(formattedValue(startY)) → \(formattedValue(endX)), \(formattedValue(endY)) in \(formattedValue(duration))s then wait \(formattedValue(interval))s"
        }
    }

    static func makeDefault(sortOrder: Int, script: AutomationScript? = nil) -> AutomationAction {
        AutomationAction(sortOrder: sortOrder, script: script)
    }

    private func formattedValue(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }

        return value.formatted(.number.precision(.fractionLength(0 ... 2)))
    }
}
