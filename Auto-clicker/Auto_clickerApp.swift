//
//  Auto_clickerApp.swift
//  Auto-clicker
//
//  Created by XiaoM on 2026/4/16.
//

import Foundation
import SwiftData
import SwiftUI

@main
struct Auto_clickerApp: App {
    private let sharedModelContainer = Self.makeSharedModelContainer()

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(sharedModelContainer)
    }

    private static func makeSharedModelContainer() -> ModelContainer {
        let isTesting = ProcessInfo.processInfo.arguments.contains("UI_TESTING_IN_MEMORY")
        let schema = Schema([
            AutomationScript.self,
            AutomationAction.self,
        ])

        do {
            return try loadModelContainer(schema: schema, isStoredInMemoryOnly: isTesting)
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }

    private static func loadModelContainer(
        schema: Schema,
        isStoredInMemoryOnly: Bool
    ) throws -> ModelContainer {
        let configuration = try SwiftDataStore.makeConfiguration(
            schema: schema,
            isStoredInMemoryOnly: isStoredInMemoryOnly
        )

        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            guard !isStoredInMemoryOnly else {
                throw error
            }

            NSLog("SwiftData store failed to load. Resetting persisted store. Error: \(String(describing: error))")
            return try recoverModelContainer(schema: schema, initialLoadError: error)
        }
    }

    private static func recoverModelContainer(
        schema: Schema,
        initialLoadError: Error
    ) throws -> ModelContainer {
        let storeURL = try SwiftDataStore.storeURL()

        do {
            try SwiftDataStore.resetPersistentStore(at: storeURL)

            let configuration = try SwiftDataStore.makeConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false
            )

            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            throw ModelContainerBootstrapError.recoveryFailed(
                storeURL: storeURL,
                initialLoadError: initialLoadError,
                recoveryError: error
            )
        }
    }
}

enum ModelContainerBootstrapError: LocalizedError {
    case recoveryFailed(storeURL: URL, initialLoadError: Error, recoveryError: Error)

    var errorDescription: String? {
        switch self {
        case let .recoveryFailed(storeURL, initialLoadError, recoveryError):
            return "Failed to recover SwiftData store at \(storeURL.path). Initial load error: \(initialLoadError). Recovery error: \(recoveryError)"
        }
    }
}

enum SwiftDataStore {
    static let configurationName = "default"
    static let storeFileName = "default.store"

    static func makeConfiguration(
        schema: Schema,
        isStoredInMemoryOnly: Bool
    ) throws -> ModelConfiguration {
        guard !isStoredInMemoryOnly else {
            return ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        }

        return ModelConfiguration(
            configurationName,
            schema: schema,
            url: try storeURL(),
            allowsSave: true,
            cloudKitDatabase: .automatic
        )
    }

    static func storeURL(fileManager: FileManager = .default) throws -> URL {
        let applicationSupportURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        return applicationSupportURL.appendingPathComponent(storeFileName)
    }

    static func resetPersistentStore(
        at storeURL: URL,
        fileManager: FileManager = .default
    ) throws {
        for removableURL in try removableStoreURLs(for: storeURL, fileManager: fileManager) {
            guard fileManager.fileExists(atPath: removableURL.path) else {
                continue
            }

            try fileManager.removeItem(at: removableURL)
        }
    }

    private static func removableStoreURLs(
        for storeURL: URL,
        fileManager: FileManager
    ) throws -> [URL] {
        let directoryURL = storeURL.deletingLastPathComponent()
        let storeFileName = storeURL.lastPathComponent

        guard fileManager.fileExists(atPath: directoryURL.path) else {
            return [storeURL]
        }

        return try fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil
        ).filter { fileURL in
            let fileName = fileURL.lastPathComponent
            return fileName == storeFileName
                || fileName.hasPrefix("\(storeFileName)-")
                || fileName.hasPrefix("\(storeFileName).")
        }
    }
}
