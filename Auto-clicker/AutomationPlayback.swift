//
//  AutomationPlayback.swift
//  Auto-clicker
//
//  Created by GitHub Copilot on 2026/4/16.
//

import Combine
import Foundation
import UIKit

struct PlaybackBatch: Identifiable, Equatable {
    let id: Int
    let actions: [AutomationAction]

    var waitAfter: TimeInterval {
        actions.map(\.interval).max() ?? 0
    }

    static func make(from actions: [AutomationAction]) -> [PlaybackBatch] {
        var batches: [PlaybackBatch] = []
        var currentGroup: Int?
        var currentActions: [AutomationAction] = []

        for action in actions {
            if let currentGroup, currentGroup != action.simultaneousGroup {
                batches.append(PlaybackBatch(id: batches.count + 1, actions: currentActions))
                currentActions = []
            }

            currentGroup = action.simultaneousGroup
            currentActions.append(action)
        }

        if !currentActions.isEmpty {
            batches.append(PlaybackBatch(id: batches.count + 1, actions: currentActions))
        }

        return batches
    }
}

struct PlaybackTouch: Identifiable, Equatable {
    let id: UUID
    var x: Double
    var y: Double
    var tintIndex: Int
    var label: String
}

private struct ActionPlaybackPlan: Equatable {
    let id: UUID
    let kind: AutomationActionKind
    let group: Int
    let startX: Double
    let startY: Double
    let endX: Double
    let endY: Double
    let duration: TimeInterval
    let interval: TimeInterval
    let tintIndex: Int

    static func make(from action: AutomationAction, tintIndex: Int) -> ActionPlaybackPlan {
        let randomizedStart = randomizedPoint(
            x: action.startX,
            y: action.startY,
            range: action.normalizedRandomOffsetRange
        )
        let randomizedEnd: (x: Double, y: Double)

        if action.kind.needsEndPoint {
            randomizedEnd = randomizedPoint(
                x: action.endX,
                y: action.endY,
                range: action.normalizedRandomOffsetRange
            )
        } else {
            randomizedEnd = randomizedStart
        }

        let randomizedInterval = max(
            0,
            action.interval + Double.random(in: -action.normalizedRandomIntervalRange ... action.normalizedRandomIntervalRange)
        )

        return ActionPlaybackPlan(
            id: UUID(),
            kind: action.kind,
            group: action.simultaneousGroup,
            startX: randomizedStart.x,
            startY: randomizedStart.y,
            endX: randomizedEnd.x,
            endY: randomizedEnd.y,
            duration: max(0.05, action.duration),
            interval: randomizedInterval,
            tintIndex: tintIndex
        )
    }

    private static func randomizedPoint(x: Double, y: Double, range: Double) -> (x: Double, y: Double) {
        guard range > 0 else {
            return (clamp(x), clamp(y))
        }

        let angle = Double.random(in: 0 ... (.pi * 2))
        let distance = sqrt(Double.random(in: 0 ... 1)) * range
        let randomX = x + cos(angle) * distance
        let randomY = y + sin(angle) * distance

        return (clamp(randomX), clamp(randomY))
    }

    private static func clamp(_ value: Double) -> Double {
        min(1, max(0, value))
    }
}

@MainActor
final class AutomationPlaybackController: ObservableObject {
    @Published private(set) var activeTouches: [PlaybackTouch] = []
    @Published private(set) var isRunning = false
    @Published private(set) var statusText = "Ready"
    @Published private(set) var completedLoops = 0
    @Published private(set) var totalLoops = 0
    @Published private(set) var activeBatchLabel = ""

    private var playbackTask: Task<Void, Never>?
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid

    deinit {
        playbackTask?.cancel()
    }

    func start(script: AutomationScript) {
        stop(updateStatus: false)

        completedLoops = 0
        totalLoops = script.normalizedRepeatCount
        activeBatchLabel = ""
        statusText = script.hasSchedule ? "Waiting for schedule" : "Running"
        isRunning = true
        UIApplication.shared.isIdleTimerDisabled = true
        beginBackgroundTask()

        playbackTask = Task { [weak self] in
            await self?.run(script: script)
        }
    }

    func stop(updateStatus: Bool = true) {
        playbackTask?.cancel()
        playbackTask = nil
        activeTouches.removeAll()
        activeBatchLabel = ""

        if updateStatus {
            statusText = "Stopped"
        }

        isRunning = false
        UIApplication.shared.isIdleTimerDisabled = false
        endBackgroundTask()
    }

    private func run(script: AutomationScript) async {
        defer {
            if !Task.isCancelled {
                activeTouches.removeAll()
                activeBatchLabel = ""
                isRunning = false
                UIApplication.shared.isIdleTimerDisabled = false
                endBackgroundTask()
                playbackTask = nil
            }
        }

        do {
            try await waitForScheduledStartIfNeeded(script)

            let batches = PlaybackBatch.make(from: script.orderedActions)

            guard !batches.isEmpty else {
                statusText = "No actions to run"
                isRunning = false
                UIApplication.shared.isIdleTimerDisabled = false
                endBackgroundTask()
                playbackTask = nil
                return
            }

            for loopIndex in 1 ... script.normalizedRepeatCount {
                try Task.checkCancellation()

                if let scheduledEndAt = script.scheduledEndAt, Date.now >= scheduledEndAt {
                    statusText = "Reached end time"
                    return
                }

                completedLoops = loopIndex - 1

                for batch in batches {
                    try Task.checkCancellation()

                    if let scheduledEndAt = script.scheduledEndAt, Date.now >= scheduledEndAt {
                        statusText = "Reached end time"
                        return
                    }

                    activeBatchLabel = "Batch \(batch.id) / \(batches.count)"
                    statusText = "Loop \(loopIndex) of \(script.normalizedRepeatCount)"

                    try await execute(batch: batch)
                }

                completedLoops = loopIndex
            }

            statusText = "Completed \(script.normalizedRepeatCount) loop(s)"
        } catch is CancellationError {
            statusText = "Stopped"
        } catch {
            statusText = "Playback failed: \(error.localizedDescription)"
        }
    }

    private func waitForScheduledStartIfNeeded(_ script: AutomationScript) async throws {
        guard let scheduledStartAt = script.scheduledStartAt else {
            return
        }

        if let scheduledEndAt = script.scheduledEndAt, scheduledEndAt <= scheduledStartAt {
            statusText = "End time must be later than start time"
            throw CancellationError()
        }

        while Date.now < scheduledStartAt {
            try Task.checkCancellation()

            let remaining = scheduledStartAt.timeIntervalSinceNow
            statusText = "Starts in \(Self.formatDuration(remaining))"
            try await Self.sleep(seconds: min(remaining, 1))
        }
    }

    private func execute(batch: PlaybackBatch) async throws {
        let plans = batch.actions.enumerated().map { index, action in
            ActionPlaybackPlan.make(from: action, tintIndex: index)
        }

        let maxInterval = try await withThrowingTaskGroup(of: TimeInterval.self) { group in
            for plan in plans {
                group.addTask { [weak self] in
                    guard let self else {
                        return 0
                    }

                    try await self.execute(plan: plan)
                    return plan.interval
                }
            }

            var interval: TimeInterval = 0

            for try await value in group {
                interval = max(interval, value)
            }

            return interval
        }

        if maxInterval > 0 {
            statusText = "Waiting \(Self.formatDuration(maxInterval))"
            try await Self.sleep(seconds: maxInterval)
        }
    }

    private func execute(plan: ActionPlaybackPlan) async throws {
        try Task.checkCancellation()

        switch plan.kind {
        case .tap:
            showTouch(plan)
            try await Self.sleep(seconds: 0.12)
            hideTouch(id: plan.id)
        case .hold:
            showTouch(plan)
            try await Self.sleep(seconds: plan.duration)
            hideTouch(id: plan.id)
        case .drag:
            showTouch(plan)
            let frames = max(8, Int(plan.duration * 30))

            for frame in 0 ... frames {
                try Task.checkCancellation()

                let progress = Double(frame) / Double(frames)
                let x = plan.startX + (plan.endX - plan.startX) * progress
                let y = plan.startY + (plan.endY - plan.startY) * progress
                updateTouch(id: plan.id, x: x, y: y)

                if frame < frames {
                    try await Self.sleep(seconds: plan.duration / Double(frames))
                }
            }

            hideTouch(id: plan.id)
        }
    }

    private func showTouch(_ plan: ActionPlaybackPlan) {
        let label = "G\(plan.group)"

        activeTouches.append(
            PlaybackTouch(
                id: plan.id,
                x: plan.startX,
                y: plan.startY,
                tintIndex: plan.tintIndex,
                label: label
            )
        )
    }

    private func updateTouch(id: UUID, x: Double, y: Double) {
        guard let index = activeTouches.firstIndex(where: { $0.id == id }) else {
            return
        }

        activeTouches[index].x = x
        activeTouches[index].y = y
    }

    private func hideTouch(id: UUID) {
        activeTouches.removeAll { $0.id == id }
    }

    private func beginBackgroundTask() {
        guard backgroundTaskID == .invalid else {
            return
        }

        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "AutomationPlayback") { [weak self] in
            Task { @MainActor in
                self?.stop(updateStatus: true)
            }
        }
    }

    private func endBackgroundTask() {
        guard backgroundTaskID != .invalid else {
            return
        }

        UIApplication.shared.endBackgroundTask(backgroundTaskID)
        backgroundTaskID = .invalid
    }

    private static func sleep(seconds: TimeInterval) async throws {
        guard seconds > 0 else {
            return
        }

        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    private static func formatDuration(_ duration: TimeInterval) -> String {
        let positiveDuration = max(0, duration)

        if positiveDuration >= 60 {
            let minutes = Int(positiveDuration) / 60
            let seconds = Int(positiveDuration) % 60
            return "\(minutes)m \(seconds)s"
        }

        return positiveDuration.formatted(.number.precision(.fractionLength(0 ... 1))) + "s"
    }
}