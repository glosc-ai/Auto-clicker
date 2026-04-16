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

    private var orderedActions: [AutomationAction] {
        script.orderedActions
    }

    var body: some View {
        Form {
            Section("Script") {
                TextField("Script Name", text: $script.name)
                Text(script.actionCountSummary)
                    .foregroundStyle(.secondary)
            }

            Section("Actions") {
                if orderedActions.isEmpty {
                    Text("Add an action to start building the sequence.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(orderedActions) { action in
                        ActionEditorCard(action: action)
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

                EditButton()
            }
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
}

private struct ActionEditorCard: View {
    @Bindable var action: AutomationAction

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Text("Action \(action.sortOrder + 1)")
                    .font(.headline)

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

#Preview {
    ContentView()
        .modelContainer(for: [AutomationScript.self, AutomationAction.self], inMemory: true)
}
