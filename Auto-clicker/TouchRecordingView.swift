//
//  TouchRecordingView.swift
//  Auto-clicker
//
//  Created by GitHub Copilot on 2026/4/16.
//

import Combine
import Foundation
import SwiftData
import SwiftUI
import UIKit

struct RecordedActionDraft: Identifiable, Equatable {
    let id: UUID
    let group: Int
    let startTime: TimeInterval
    let endTime: TimeInterval
    let kind: AutomationActionKind
    let startX: Double
    let startY: Double
    let endX: Double
    let endY: Double
    let duration: TimeInterval
}

@MainActor
final class TouchRecordingController: ObservableObject {
    struct LiveTouch: Identifiable, Equatable {
        let id: UUID
        var x: Double
        var y: Double
        var group: Int
    }

    @Published private(set) var drafts: [RecordedActionDraft] = []
    @Published private(set) var liveTouches: [LiveTouch] = []

    private struct TouchSession {
        let id: UUID
        let objectID: ObjectIdentifier
        let group: Int
        let startTimestamp: TimeInterval
        let startX: Double
        let startY: Double
        var currentX: Double
        var currentY: Double
        var maxDistance: Double
    }

    private var recordingStartTimestamp: TimeInterval?
    private var sessions: [ObjectIdentifier: TouchSession] = [:]
    private var nextGroup = 1

    func reset() {
        drafts.removeAll()
        liveTouches.removeAll()
        sessions.removeAll()
        recordingStartTimestamp = nil
        nextGroup = 1
    }

    func registerTouchesBegan(_ touches: [RecordedTouchInput]) {
        guard !touches.isEmpty else {
            return
        }

        let group = nextGroup
        nextGroup += 1

        if recordingStartTimestamp == nil {
            recordingStartTimestamp = touches.map(\.timestamp).min()
        }

        for touch in touches {
            let session = TouchSession(
                id: UUID(),
                objectID: touch.objectID,
                group: group,
                startTimestamp: touch.timestamp,
                startX: touch.x,
                startY: touch.y,
                currentX: touch.x,
                currentY: touch.y,
                maxDistance: 0
            )
            sessions[touch.objectID] = session
            liveTouches.append(LiveTouch(id: session.id, x: touch.x, y: touch.y, group: group))
        }
    }

    func registerTouchesMoved(_ touches: [RecordedTouchInput]) {
        for touch in touches {
            guard var session = sessions[touch.objectID] else {
                continue
            }

            let deltaX = touch.x - session.startX
            let deltaY = touch.y - session.startY
            session.currentX = touch.x
            session.currentY = touch.y
            session.maxDistance = max(session.maxDistance, hypot(deltaX, deltaY))
            sessions[touch.objectID] = session

            guard let liveIndex = liveTouches.firstIndex(where: { $0.id == session.id }) else {
                continue
            }

            liveTouches[liveIndex].x = touch.x
            liveTouches[liveIndex].y = touch.y
        }
    }

    func registerTouchesEnded(_ touches: [RecordedTouchInput]) {
        for touch in touches {
            guard let session = sessions.removeValue(forKey: touch.objectID),
                  let recordingStartTimestamp else {
                continue
            }

            let duration = max(0, touch.timestamp - session.startTimestamp)
            let kind: AutomationActionKind

            if session.maxDistance >= 0.03 {
                kind = .drag
            } else if duration >= 0.25 {
                kind = .hold
            } else {
                kind = .tap
            }

            drafts.append(
                RecordedActionDraft(
                    id: session.id,
                    group: session.group,
                    startTime: session.startTimestamp - recordingStartTimestamp,
                    endTime: touch.timestamp - recordingStartTimestamp,
                    kind: kind,
                    startX: session.startX,
                    startY: session.startY,
                    endX: kind == .drag ? touch.x : session.startX,
                    endY: kind == .drag ? touch.y : session.startY,
                    duration: duration
                )
            )

            liveTouches.removeAll { $0.id == session.id }
        }

        drafts.sort {
            if $0.startTime == $1.startTime {
                return $0.group < $1.group
            }

            return $0.startTime < $1.startTime
        }
    }

    func appendRecordedActions(to script: AutomationScript, replaceExisting: Bool, modelContext: ModelContext) {
        let mappedDrafts = mappedDraftsForSaving(startGroup: replaceExisting ? 1 : script.nextSimultaneousGroup)
        var newActions: [AutomationAction] = []

        if replaceExisting {
            for action in script.actions {
                modelContext.delete(action)
            }
            script.actions.removeAll()
        }

        let sortOrderBase = script.orderedActions.count

        for (index, draft) in mappedDrafts.enumerated() {
            let action = AutomationAction(
                kind: draft.kind,
                sortOrder: sortOrderBase + index,
                simultaneousGroup: draft.group,
                startX: draft.startX,
                startY: draft.startY,
                endX: draft.endX,
                endY: draft.endY,
                duration: max(draft.duration, draft.kind == .tap ? 0.12 : 0.2),
                interval: draft.interval,
                script: script
            )
            modelContext.insert(action)
            newActions.append(action)
        }

        script.actions.append(contentsOf: newActions)
        script.normalizeActionOrder()
    }

    var recordedBatchCount: Int {
        Set(drafts.map(\.group)).count
    }

    private func mappedDraftsForSaving(startGroup: Int) -> [SavedDraft] {
        let grouped = Dictionary(grouping: drafts, by: \.group)
        let sortedGroups = grouped.keys.sorted { lhs, rhs in
            let lhsStart = grouped[lhs]?.map(\.startTime).min() ?? 0
            let rhsStart = grouped[rhs]?.map(\.startTime).min() ?? 0
            return lhsStart < rhsStart
        }

        var groupMapping: [Int: Int] = [:]

        for (index, group) in sortedGroups.enumerated() {
            groupMapping[group] = startGroup + index
        }

        var savedDrafts: [SavedDraft] = []

        for (index, group) in sortedGroups.enumerated() {
            guard let draftsForGroup = grouped[group] else {
                continue
            }

            let groupEnd = draftsForGroup.map(\.endTime).max() ?? 0
            let nextGroupStart: TimeInterval?

            if index + 1 < sortedGroups.count,
               let nextDrafts = grouped[sortedGroups[index + 1]] {
                nextGroupStart = nextDrafts.map(\.startTime).min()
            } else {
                nextGroupStart = nil
            }

            let interval = max(0, (nextGroupStart ?? groupEnd) - groupEnd)

            for draft in draftsForGroup.sorted(by: { $0.startTime < $1.startTime }) {
                savedDrafts.append(
                    SavedDraft(
                        kind: draft.kind,
                        group: groupMapping[group] ?? startGroup,
                        startX: draft.startX,
                        startY: draft.startY,
                        endX: draft.endX,
                        endY: draft.endY,
                        duration: draft.duration,
                        interval: interval
                    )
                )
            }
        }

        return savedDrafts
    }
}

private struct SavedDraft {
    let kind: AutomationActionKind
    let group: Int
    let startX: Double
    let startY: Double
    let endX: Double
    let endY: Double
    let duration: TimeInterval
    let interval: TimeInterval
}

struct RecordedTouchInput: Equatable {
    let objectID: ObjectIdentifier
    let x: Double
    let y: Double
    let timestamp: TimeInterval
}

struct TouchRecordingSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let script: AutomationScript
    @StateObject private var recorder = TouchRecordingController()

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Touch Recorder")
                        .font(.title3.weight(.semibold))
                    Text("Tap, hold, drag, or use multiple fingers on the pad below. Each simultaneous touch-down becomes one grouped batch.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack {
                    recorderStat(title: "Actions", value: "\(recorder.drafts.count)")
                    recorderStat(title: "Batches", value: "\(recorder.recordedBatchCount)")
                    recorderStat(title: "Live", value: "\(recorder.liveTouches.count)")
                }

                TouchRecordingSurface(recorder: recorder)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if recorder.drafts.isEmpty {
                    ContentUnavailableView(
                        "No Recording Yet",
                        systemImage: "hand.tap",
                        description: Text("Interact with the pad to capture actions.")
                    )
                    .frame(maxWidth: .infinity)
                } else {
                    List(recorder.drafts.prefix(8)) { draft in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(draft.kind.title) · Group \(draft.group)")
                                Text("Start \(formattedPoint(draft.startX, draft.startY))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Text(draft.duration.formatted(.number.precision(.fractionLength(0 ... 2))) + "s")
                                .font(.caption.monospacedDigit())
                        }
                    }
                    .frame(maxHeight: 220)
                }
            }
            .padding()
            .navigationTitle("Record")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .confirmationAction) {
                    Button("Clear") {
                        recorder.reset()
                    }
                    .disabled(recorder.drafts.isEmpty && recorder.liveTouches.isEmpty)

                    Button("Append") {
                        recorder.appendRecordedActions(to: script, replaceExisting: false, modelContext: modelContext)
                        dismiss()
                    }
                    .disabled(recorder.drafts.isEmpty)

                    Button("Replace") {
                        recorder.appendRecordedActions(to: script, replaceExisting: true, modelContext: modelContext)
                        dismiss()
                    }
                    .disabled(recorder.drafts.isEmpty)
                }
            }
        }
    }

    private func recorderStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func formattedPoint(_ x: Double, _ y: Double) -> String {
        "\(x.formatted(.number.precision(.fractionLength(0 ... 2)))), \(y.formatted(.number.precision(.fractionLength(0 ... 2))))"
    }
}

struct TouchRecordingSurface: UIViewRepresentable {
    @ObservedObject var recorder: TouchRecordingController

    func makeUIView(context: Context) -> RecordingCaptureView {
        let view = RecordingCaptureView()
        view.onTouchesBegan = { recorder.registerTouchesBegan($0) }
        view.onTouchesMoved = { recorder.registerTouchesMoved($0) }
        view.onTouchesEnded = { recorder.registerTouchesEnded($0) }
        return view
    }

    func updateUIView(_ uiView: RecordingCaptureView, context: Context) {
        uiView.liveTouches = recorder.liveTouches
    }
}

final class RecordingCaptureView: UIView {
    var onTouchesBegan: (([RecordedTouchInput]) -> Void)?
    var onTouchesMoved: (([RecordedTouchInput]) -> Void)?
    var onTouchesEnded: (([RecordedTouchInput]) -> Void)?
    var liveTouches: [TouchRecordingController.LiveTouch] = [] {
        didSet {
            setNeedsDisplay()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = UIColor.secondarySystemBackground
        layer.cornerRadius = 18
        layer.cornerCurve = .continuous
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        super.draw(rect)

        let path = UIBezierPath(roundedRect: bounds, cornerRadius: 18)
        UIColor.secondarySystemBackground.setFill()
        path.fill()

        UIColor.tertiaryLabel.setStroke()
        let dashedPath = UIBezierPath(roundedRect: bounds.insetBy(dx: 12, dy: 12), cornerRadius: 14)
        dashedPath.setLineDash([8, 8], count: 2, phase: 0)
        dashedPath.lineWidth = 2
        dashedPath.stroke()

        for touch in liveTouches {
            let point = CGPoint(x: bounds.width * touch.x, y: bounds.height * touch.y)
            let circle = UIBezierPath(ovalIn: CGRect(x: point.x - 22, y: point.y - 22, width: 44, height: 44))
            UIColor.systemBlue.withAlphaComponent(0.25).setFill()
            circle.fill()
            UIColor.systemBlue.setStroke()
            circle.lineWidth = 2
            circle.stroke()

            let text = "G\(touch.group)" as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 11, weight: .semibold),
                .foregroundColor: UIColor.label,
            ]
            let size = text.size(withAttributes: attributes)
            text.draw(
                at: CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2),
                withAttributes: attributes
            )
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        onTouchesBegan?(makeInputs(from: touches))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        onTouchesMoved?(makeInputs(from: touches))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        onTouchesEnded?(makeInputs(from: touches))
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        onTouchesEnded?(makeInputs(from: touches))
    }

    private func makeInputs(from touches: Set<UITouch>) -> [RecordedTouchInput] {
        touches.map { touch in
            let location = touch.location(in: self)
            let normalizedX = bounds.width == 0 ? 0.5 : min(1, max(0, location.x / bounds.width))
            let normalizedY = bounds.height == 0 ? 0.5 : min(1, max(0, location.y / bounds.height))

            return RecordedTouchInput(
                objectID: ObjectIdentifier(touch),
                x: normalizedX,
                y: normalizedY,
                timestamp: touch.timestamp
            )
        }
    }
}