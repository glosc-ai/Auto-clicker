//
//  ContentView.swift
//  Auto-clicker
//
//  Created by XiaoM on 2026/4/16.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \AutomationScript.createdAt) private var scripts: [AutomationScript]
    @State private var selectedScriptID: PersistentIdentifier?

    private var selectedScript: AutomationScript? {
        scripts.first { $0.persistentModelID == selectedScriptID }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selectedScriptID) {
                ForEach(scripts) { script in
                    ScriptRowView(
                        script: script,
                        isSelected: selectedScriptID == script.persistentModelID
                    )
                    .tag(script.persistentModelID)
                }
                .onDelete(perform: deleteScripts)
            }
            .overlay {
                if scripts.isEmpty {
                    ContentUnavailableView(
                        "No Scripts",
                        systemImage: "list.bullet.rectangle.portrait",
                        description: Text("Create a script to start building an action sequence.")
                    )
                }
            }
            .navigationTitle("Scripts")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    EditButton()
                }
                ToolbarItem {
                    Button(action: addScript) {
                        Label("New Script", systemImage: "plus")
                    }
                }
            }
        } detail: {
            if let selectedScript {
                ScriptDetailView(script: selectedScript)
            } else {
                ContentUnavailableView(
                    "No Script Selected",
                    systemImage: "hand.tap",
                    description: Text("Select or create a script to edit actions.")
                )
            }
        }
        .onAppear(perform: syncSelection)
        .onChange(of: scripts.count) {
            syncSelection()
        }
    }

    private func addScript() {
        withAnimation {
            let newScript = AutomationScript(name: "Script \(scripts.count + 1)")
            modelContext.insert(newScript)
            selectedScriptID = newScript.persistentModelID
        }
    }

    private func deleteScripts(offsets: IndexSet) {
        let deletedScripts = offsets.map { scripts[$0] }
        let remainingScripts = scripts.enumerated()
            .filter { !offsets.contains($0.offset) }
            .map { $0.element }

        withAnimation {
            for index in offsets {
                modelContext.delete(scripts[index])
            }
        }

        if let selectedScriptID,
           deletedScripts.contains(where: { $0.persistentModelID == selectedScriptID }) {
            self.selectedScriptID = remainingScripts.first?.persistentModelID
        }
    }

    private func syncSelection() {
        guard let selectedScriptID else {
            self.selectedScriptID = scripts.first?.persistentModelID
            return
        }

        if !scripts.contains(where: { $0.persistentModelID == selectedScriptID }) {
            self.selectedScriptID = scripts.first?.persistentModelID
        }
    }
}

private struct ScriptRowView: View {
    let script: AutomationScript
    let isSelected: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(script.displayName)
                    .font(.headline)
                Text(script.actionCountSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(script.simultaneousBatchCount) batches")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Spacer()

            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.tint)
            }
        }
        .contentShape(Rectangle())
    }
}

private struct ScriptDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var script: AutomationScript
    @StateObject private var playbackController = AutomationPlaybackController()
    @State private var showsRecorder = false
    @State private var floatingBallExpanded = false
    @State private var floatingBallOffset: CGSize = .zero

    private var orderedActions: [AutomationAction] {
        script.orderedActions
    }

    var body: some View {
        Form {
            Section("Script") {
                TextField("Script Name", text: $script.name)
                HStack {
                    statLabel(title: "Actions", value: script.actionCountSummary)
                    statLabel(title: "Batches", value: "\(script.simultaneousBatchCount)")
                }

                Stepper(value: $script.repeatCount, in: 1 ... 99) {
                    LabeledContent("Repeat Count") {
                        Text("\(script.normalizedRepeatCount)")
                            .monospacedDigit()
                    }
                }

                Toggle("Enable Floating Ball", isOn: $script.floatingBallEnabled)

                scheduleToggle(
                    title: "Scheduled Start",
                    isEnabled: scheduledStartEnabledBinding,
                    date: scheduledStartBinding
                )

                scheduleToggle(
                    title: "Scheduled End",
                    isEnabled: scheduledEndEnabledBinding,
                    date: scheduledEndBinding
                )
            }

            Section("Playback") {
                PlaybackSurfaceView(
                    touches: playbackController.activeTouches,
                    isRunning: playbackController.isRunning
                )
                .frame(height: 260)

                HStack(spacing: 12) {
                    Button {
                        playbackController.start(script: script)
                    } label: {
                        Label(playbackController.isRunning ? "Restart" : "Play", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)

                    Button {
                        playbackController.stop()
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(!playbackController.isRunning)

                    Button {
                        showsRecorder = true
                    } label: {
                        Label("Record", systemImage: "record.circle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(playbackController.statusText)
                        .font(.subheadline.weight(.medium))
                    if !playbackController.activeBatchLabel.isEmpty {
                        Text(playbackController.activeBatchLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if playbackController.totalLoops > 0 {
                        Text("Completed \(playbackController.completedLoops) / \(playbackController.totalLoops) loops")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("Standard iOS public APIs only allow in-app playback preview. Cross-app touch injection and cross-app floating overlays are not available in an App Store app.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Actions") {
                if orderedActions.isEmpty {
                    Text("Add an action to start building the sequence.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(orderedActions.enumerated()), id: \.element.persistentModelID) { index, action in
                        ActionEditorCard(action: action)
                            .environment(\.actionGroupingContext, .init(
                                canJoinPreviousGroup: index > 0,
                                joinPreviousGroup: {
                                    action.simultaneousGroup = orderedActions[index - 1].simultaneousGroup
                                },
                                createNewGroup: {
                                    action.simultaneousGroup = script.nextSimultaneousGroup
                                }
                            ))
                    }
                    .onDelete(perform: deleteActions)
                    .onMove(perform: moveActions)
                }
            }
        }
        .navigationTitle(script.displayName)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(action: addAction) {
                    Label("Add Action", systemImage: "plus")
                }

                Button(action: { showsRecorder = true }) {
                    Label("Record", systemImage: "record.circle")
                }

                EditButton()
            }
        }
        .sheet(isPresented: $showsRecorder) {
            TouchRecordingSheet(script: script)
        }
        .overlay(alignment: .bottomTrailing) {
            if script.floatingBallEnabled {
                FloatingBallOverlay(
                    isExpanded: $floatingBallExpanded,
                    offset: $floatingBallOffset,
                    isRunning: playbackController.isRunning,
                    onPlay: { playbackController.start(script: script) },
                    onStop: { playbackController.stop() },
                    onRecord: { showsRecorder = true }
                )
                .padding(.trailing, 20)
                .padding(.bottom, 20)
            }
        }
        .onDisappear {
            playbackController.stop(updateStatus: false)
        }
    }

    private func addAction() {
        withAnimation {
            let action = script.makeDefaultAction()
            modelContext.insert(action)
            script.actions.append(action)
            script.normalizeActionOrder()
        }
    }

    private func deleteActions(offsets: IndexSet) {
        let actionsToDelete = offsets.map { orderedActions[$0] }

        withAnimation {
            for action in actionsToDelete {
                script.actions.removeAll { $0 === action }
                modelContext.delete(action)
            }

            script.normalizeActionOrder()
        }
    }

    private func moveActions(from source: IndexSet, to destination: Int) {
        var reorderedActions = orderedActions
        reorderedActions.move(fromOffsets: source, toOffset: destination)

        withAnimation {
            script.actions = reorderedActions
            script.normalizeActionOrder()
        }
    }

    private var scheduledStartEnabledBinding: Binding<Bool> {
        Binding(
            get: { script.scheduledStartAt != nil },
            set: { isEnabled in
                script.scheduledStartAt = isEnabled ? (script.scheduledStartAt ?? .now.addingTimeInterval(60)) : nil
            }
        )
    }

    private var scheduledEndEnabledBinding: Binding<Bool> {
        Binding(
            get: { script.scheduledEndAt != nil },
            set: { isEnabled in
                script.scheduledEndAt = isEnabled ? (script.scheduledEndAt ?? .now.addingTimeInterval(300)) : nil
            }
        )
    }

    private var scheduledStartBinding: Binding<Date> {
        Binding(
            get: { script.scheduledStartAt ?? .now.addingTimeInterval(60) },
            set: { script.scheduledStartAt = $0 }
        )
    }

    private var scheduledEndBinding: Binding<Date> {
        Binding(
            get: { script.scheduledEndAt ?? .now.addingTimeInterval(300) },
            set: { script.scheduledEndAt = $0 }
        )
    }

    private func statLabel(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func scheduleToggle(title: String, isEnabled: Binding<Bool>, date: Binding<Date>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(title, isOn: isEnabled)

            if isEnabled.wrappedValue {
                DatePicker(
                    title,
                    selection: date,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .datePickerStyle(.compact)
            }
        }
    }
}

private struct ActionEditorCard: View {
    @Environment(\.actionGroupingContext) private var groupingContext
    @Bindable var action: AutomationAction

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Action \(action.sortOrder + 1)")
                        .font(.headline)
                    Text(action.batchLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(action.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }

            Picker("Type", selection: $action.kindRawValue) {
                ForEach(AutomationActionKind.allCases) { kind in
                    Text(kind.title)
                        .tag(kind.rawValue)
                }
            }
            .pickerStyle(.segmented)

            LabeledContent("Simultaneous Group") {
                TextField("1", value: $action.simultaneousGroup, format: .number)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 80)
            }

            if groupingContext.canJoinPreviousGroup {
                HStack(spacing: 12) {
                    Button("Join Previous Group") {
                        groupingContext.joinPreviousGroup()
                    }

                    Button("New Group") {
                        groupingContext.createNewGroup()
                    }
                }
                .font(.caption)
            }

            ActionCoordinateFields(
                title: action.kind == .drag ? "Start Point" : "Point",
                x: $action.startX,
                y: $action.startY
            )

            if action.kind.needsEndPoint {
                ActionCoordinateFields(title: "End Point", x: $action.endX, y: $action.endY)
            }

            if action.kind.needsDuration {
                LabeledContent("Duration (s)") {
                    TextField(
                        "Seconds",
                        value: $action.duration,
                        format: .number.precision(.fractionLength(0 ... 2))
                    )
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 120)
                }
            }

            LabeledContent("Interval (s)") {
                TextField(
                    "Seconds",
                    value: $action.interval,
                    format: .number.precision(.fractionLength(0 ... 2))
                )
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 120)
            }

            Divider()

            Text("Randomization")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            LabeledContent("Offset Range") {
                TextField(
                    "0",
                    value: $action.randomOffsetRange,
                    format: .number.precision(.fractionLength(0 ... 2))
                )
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 120)
            }

            LabeledContent("Wait Range (s)") {
                TextField(
                    "0",
                    value: $action.randomIntervalRange,
                    format: .number.precision(.fractionLength(0 ... 2))
                )
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 120)
            }

            Text("Coordinates use 0...1 normalized space. Random values are applied during playback to simulate human variation.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }
}

private struct ActionCoordinateFields: View {
    let title: String
    @Binding var x: Double
    @Binding var y: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack {
                LabeledContent("X") {
                    valueField(binding: $x)
                }

                LabeledContent("Y") {
                    valueField(binding: $y)
                }
            }
        }
    }

    private func valueField(binding: Binding<Double>) -> some View {
        TextField(
            "0",
            value: binding,
            format: .number.precision(.fractionLength(0 ... 2))
        )
        .multilineTextAlignment(.trailing)
        .frame(maxWidth: 80)
    }
}

private struct PlaybackSurfaceView: View {
    let touches: [PlaybackTouch]
    let isRunning: Bool

    private let colors: [Color] = [.blue, .green, .orange, .pink, .red, .teal]

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.thinMaterial)

                GridBackground()
                    .stroke(.quaternary, style: StrokeStyle(lineWidth: 1, dash: [6, 6]))
                    .padding(16)

                if touches.isEmpty {
                    ContentUnavailableView(
                        isRunning ? "Running" : "Playback Preview",
                        systemImage: isRunning ? "waveform.path.ecg" : "play.square",
                        description: Text(isRunning ? "Waiting for the next simulated touch." : "Start playback or open the recorder to preview touches here.")
                    )
                    .padding()
                }

                ForEach(touches) { touch in
                    let point = CGPoint(x: geometry.size.width * touch.x, y: geometry.size.height * touch.y)

                    ZStack {
                        Circle()
                            .fill(colors[touch.tintIndex % colors.count].opacity(0.22))
                            .frame(width: 52, height: 52)
                        Circle()
                            .stroke(colors[touch.tintIndex % colors.count], lineWidth: 2)
                            .frame(width: 52, height: 52)
                        Text(touch.label)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                    .position(point)
                }
            }
        }
    }
}

private struct GridBackground: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let columns = 4
        let rows = 6

        for index in 0 ... columns {
            let x = rect.minX + (rect.width / CGFloat(columns)) * CGFloat(index)
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
        }

        for index in 0 ... rows {
            let y = rect.minY + (rect.height / CGFloat(rows)) * CGFloat(index)
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }

        return path
    }
}

private struct FloatingBallOverlay: View {
    @Binding var isExpanded: Bool
    @Binding var offset: CGSize

    let isRunning: Bool
    let onPlay: () -> Void
    let onStop: () -> Void
    let onRecord: () -> Void

    @State private var dragStartOffset: CGSize = .zero

    var body: some View {
        VStack(alignment: .trailing, spacing: 10) {
            if isExpanded {
                VStack(alignment: .trailing, spacing: 10) {
                    quickActionButton(title: isRunning ? "Restart" : "Play", systemImage: "play.fill", tint: .green, action: onPlay)
                    quickActionButton(title: "Stop", systemImage: "stop.fill", tint: .red, action: onStop)
                        .disabled(!isRunning)
                    quickActionButton(title: "Record", systemImage: "record.circle", tint: .orange, action: onRecord)
                }
                .transition(.scale.combined(with: .opacity))
            }

            Button {
                withAnimation(.snappy) {
                    isExpanded.toggle()
                }
            } label: {
                Circle()
                    .fill(isRunning ? Color.red.gradient : Color.accentColor.gradient)
                    .frame(width: 62, height: 62)
                    .overlay {
                        Image(systemName: isExpanded ? "xmark" : "circle.grid.2x2.fill")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
        }
        .offset(offset)
        .gesture(
            DragGesture()
                .onChanged { value in
                    offset = CGSize(
                        width: dragStartOffset.width + value.translation.width,
                        height: dragStartOffset.height + value.translation.height
                    )
                }
                .onEnded { _ in
                    dragStartOffset = offset
                }
        )
        .animation(.snappy, value: isExpanded)
    }

    private func quickActionButton(title: String, systemImage: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(tint.opacity(0.14), in: Capsule())
        }
        .tint(tint)
        .buttonStyle(.plain)
    }
}

private struct ActionGroupingContext {
    var canJoinPreviousGroup = false
    var joinPreviousGroup: () -> Void = {}
    var createNewGroup: () -> Void = {}
}

private struct ActionGroupingContextKey: EnvironmentKey {
    static let defaultValue = ActionGroupingContext()
}

private extension EnvironmentValues {
    var actionGroupingContext: ActionGroupingContext {
        get { self[ActionGroupingContextKey.self] }
        set { self[ActionGroupingContextKey.self] = newValue }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [AutomationScript.self, AutomationAction.self], inMemory: true)
}
