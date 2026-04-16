//
//  Auto_clickerTests.swift
//  Auto-clickerTests
//
//  Created by XiaoM on 2026/4/16.
//

import Testing
@testable import Auto_clicker

struct Auto_clickerTests {

    @Test func defaultActionUsesTapDefaults() {
        let action = AutomationAction.makeDefault(sortOrder: 2)

        #expect(action.sortOrder == 2)
        #expect(action.kind == .tap)
        #expect(action.startX == 0.5)
        #expect(action.startY == 0.5)
        #expect(action.endX == 0.5)
        #expect(action.endY == 0.5)
        #expect(action.duration == 0.2)
        #expect(action.interval == 0.5)
    }

    @Test func dragSummaryIncludesEndpointsAndDuration() {
        let action = AutomationAction(
            kind: .drag,
            sortOrder: 0,
            startX: 10,
            startY: 20,
            endX: 30,
            endY: 40,
            duration: 1.5,
            interval: 0.75
        )

        #expect(action.summary == "Drag 10, 20 → 30, 40 in 1.5s then wait 0.75s")
    }

    @Test func holdSummaryIncludesInterval() {
        let action = AutomationAction(kind: .hold, startX: 1, startY: 2, duration: 3, interval: 4)

        #expect(action.summary == "Hold at 1, 2 for 3s then wait 4s")
    }

    @Test func scriptHelpersHandleNamingAndOrdering() {
        let script = AutomationScript(name: "   ")
        let lateAction = AutomationAction(sortOrder: 3)
        let earlyAction = AutomationAction(sortOrder: 1)
        script.actions = [lateAction, earlyAction]

        script.normalizeActionOrder()

        #expect(script.displayName == "Untitled Script")
        #expect(script.actionCountSummary == "2 actions")
        #expect(script.orderedActions[0].sortOrder == 0)
        #expect(script.orderedActions[1].sortOrder == 1)
    }
}
