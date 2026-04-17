//
//  Auto_clickerTests.swift
//  Auto-clickerTests
//
//  Created by XiaoM on 2026/4/16.
//

import Foundation
import SwiftData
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

    @Test func summaryIncludesRandomizationDetails() {
        let action = AutomationAction(
            kind: .tap,
            sortOrder: 0,
            simultaneousGroup: 1,
            randomOffsetRange: 0.1,
            randomIntervalRange: 0.25
        )

        #expect(action.summary.contains("offset ±0.1"))
        #expect(action.summary.contains("wait ±0.25s"))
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

    @Test func resetPersistentStoreRemovesStoreFilesOnly() throws {
        let fileManager = FileManager.default
        let temporaryDirectory = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fileManager.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        defer {
            try? fileManager.removeItem(at: temporaryDirectory)
        }

        let storeURL = temporaryDirectory.appendingPathComponent(SwiftDataStore.storeFileName)
        let relatedStoreURLs = [
            storeURL,
            URL(fileURLWithPath: storeURL.path + "-wal"),
            URL(fileURLWithPath: storeURL.path + "-shm"),
            URL(fileURLWithPath: storeURL.path + ".metadata"),
        ]
        let unrelatedURL = temporaryDirectory.appendingPathComponent("keep.txt")

        for url in relatedStoreURLs + [unrelatedURL] {
            fileManager.createFile(atPath: url.path, contents: Data())
        }

        try SwiftDataStore.resetPersistentStore(at: storeURL, fileManager: fileManager)

        for url in relatedStoreURLs {
            #expect(fileManager.fileExists(atPath: url.path) == false)
        }

        #expect(fileManager.fileExists(atPath: unrelatedURL.path))
    }

    @Test func playbackBatchesGroupContiguousActions() {
        let actions = [
            AutomationAction(sortOrder: 0, simultaneousGroup: 1),
            AutomationAction(sortOrder: 1, simultaneousGroup: 1),
            AutomationAction(sortOrder: 2, simultaneousGroup: 2),
            AutomationAction(sortOrder: 3, simultaneousGroup: 2),
            AutomationAction(sortOrder: 4, simultaneousGroup: 3),
        ]

        let batches = PlaybackBatch.make(from: actions)

        #expect(batches.count == 3)
        #expect(batches[0].actions.count == 2)
        #expect(batches[1].actions.count == 2)
        #expect(batches[2].actions.count == 1)
    }

    @MainActor
    @Test func recorderTurnsSimultaneousTouchesIntoSameGroup() throws {
        let container = try ModelContainer(
            for: AutomationScript.self,
            AutomationAction.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let modelContext = container.mainContext
        let script = AutomationScript(name: "Recorded")
        modelContext.insert(script)

        let recorder = TouchRecordingController()
        let touchA = NSObject()
        let touchB = NSObject()

        recorder.registerTouchesBegan([
            RecordedTouchInput(objectID: ObjectIdentifier(touchA), x: 0.2, y: 0.3, timestamp: 1.0),
            RecordedTouchInput(objectID: ObjectIdentifier(touchB), x: 0.8, y: 0.7, timestamp: 1.0),
        ])
        recorder.registerTouchesEnded([
            RecordedTouchInput(objectID: ObjectIdentifier(touchA), x: 0.2, y: 0.3, timestamp: 1.1),
            RecordedTouchInput(objectID: ObjectIdentifier(touchB), x: 0.8, y: 0.7, timestamp: 1.12),
        ])

        recorder.appendRecordedActions(to: script, replaceExisting: true, modelContext: modelContext)

        #expect(script.actions.count == 2)
        #expect(script.orderedActions[0].simultaneousGroup == script.orderedActions[1].simultaneousGroup)
        #expect(script.simultaneousBatchCount == 1)
    }

    @MainActor
    @Test func recorderCapturesDragAction() throws {
        let container = try ModelContainer(
            for: AutomationScript.self,
            AutomationAction.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let modelContext = container.mainContext
        let script = AutomationScript(name: "Drag")
        modelContext.insert(script)

        let recorder = TouchRecordingController()
        let dragTouch = NSObject()

        recorder.registerTouchesBegan([
            RecordedTouchInput(objectID: ObjectIdentifier(dragTouch), x: 0.1, y: 0.2, timestamp: 1.0),
        ])
        recorder.registerTouchesMoved([
            RecordedTouchInput(objectID: ObjectIdentifier(dragTouch), x: 0.6, y: 0.8, timestamp: 1.4),
        ])
        recorder.registerTouchesEnded([
            RecordedTouchInput(objectID: ObjectIdentifier(dragTouch), x: 0.6, y: 0.8, timestamp: 1.6),
        ])

        recorder.appendRecordedActions(to: script, replaceExisting: true, modelContext: modelContext)

        #expect(script.actions.count == 1)
        #expect(script.orderedActions[0].kind == .drag)
        #expect(script.orderedActions[0].endX == 0.6)
        #expect(script.orderedActions[0].endY == 0.8)
    }
}
