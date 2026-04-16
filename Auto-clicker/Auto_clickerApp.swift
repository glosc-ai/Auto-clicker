//
//  Auto_clickerApp.swift
//  Auto-clicker
//
//  Created by XiaoM on 2026/4/16.
//

import SwiftUI
import SwiftData

@main
struct Auto_clickerApp: App {
    var sharedModelContainer: ModelContainer = {
        let isTesting = ProcessInfo.processInfo.arguments.contains("UI_TESTING_IN_MEMORY")
        let schema = Schema([
            AutomationScript.self,
            AutomationAction.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: isTesting)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(sharedModelContainer)
    }
}
