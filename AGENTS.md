# AGENTS.md

Repository guidance for coding agents working in `/Users/xiaom/Code/APP/Auto-clicker`.

## Project Overview

- This is an Xcode-based iOS app named `Auto-clicker`.
- The codebase is Swift, with SwiftUI for UI and SwiftData for persistence.
- `README.md` describes an iOS auto-clicker with recording, replay, multi-touch, floating-ball overlay, timers, drag/hold gestures, and randomized click offsets.
- There is no Node/TypeScript/Python tooling in this repo.
- There is no `package.json`, lint script, or formatter config checked in.

## Important Paths

- `Auto-clicker/Auto_clickerApp.swift`: app entry point and `ModelContainer` setup.
- `Auto-clicker/ContentView.swift`: main SwiftUI screen and current script/action editor flow.
- `Auto-clicker/AutomationModels.swift`: SwiftData `@Model` entities for scripts and actions.
- `Auto-clickerTests/Auto_clickerTests.swift`: unit tests using Swift Testing (`import Testing`).
- `Auto-clickerUITests/Auto_clickerUITests.swift`: UI tests using XCTest.
- `Auto-clickerUITests/Auto_clickerUITestsLaunchTests.swift`: launch-focused UI tests.
- `Auto-clicker.xcodeproj/project.pbxproj`: target names, build settings, and test target wiring.
- `.github/copilot-insturctions.md`: existing repository-specific agent instructions.

## Mandatory Repo Rules

These come from `.github/copilot-insturctions.md` and should be followed:

1. After every code update, run validation.
2. After finishing a feature, analyze what still needs completion.
3. Proactively identify obviously missing functionality when it is directly in scope.
4. Keep going until the relevant feature area is actually complete.
5. If a feature already has a solid existing library, prefer that over rebuilding it from scratch.

Use judgment while applying them:

- Stay within the user’s task unless another missing piece is required for the requested change to work.
- Do not add dependencies casually; explain why they are needed.
- Always report what you validated and what the environment prevented.

## Build, Test, and Validation

## Environment caveat

- This project needs full Xcode for `xcodebuild` workflows.
- In the current environment, `xcodebuild` fails because the active developer directory points to Command Line Tools at `/Library/Developer/CommandLineTools` instead of full Xcode.
- If that happens, switch to a full Xcode install before treating it as a project error.

## Known project metadata

- App target: `Auto-clicker`
- Unit test target: `Auto-clickerTests`
- UI test target: `Auto-clickerUITests`
- Swift version in `project.pbxproj`: `5.0`
- iPhone deployment target in `project.pbxproj`: `26.4`

## Open the project

- Prefer opening `Auto-clicker.xcodeproj` in Xcode.
- Use Xcode for file creation, deletion, target membership, and project-setting edits when possible.

## Build the app

```bash
xcodebuild -project "Auto-clicker.xcodeproj" -scheme "Auto-clicker" -destination 'platform=iOS Simulator,name=iPhone 16' build
```

Replace `iPhone 16` with a simulator that exists locally.

## Run all tests

```bash
xcodebuild -project "Auto-clicker.xcodeproj" -scheme "Auto-clicker" -destination 'platform=iOS Simulator,name=iPhone 16' test
```

## Run a single test target

```bash
xcodebuild -project "Auto-clicker.xcodeproj" -scheme "Auto-clicker" -destination 'platform=iOS Simulator,name=iPhone 16' test -only-testing:Auto-clickerTests
```

```bash
xcodebuild -project "Auto-clicker.xcodeproj" -scheme "Auto-clicker" -destination 'platform=iOS Simulator,name=iPhone 16' test -only-testing:Auto-clickerUITests
```

## Run a single UI test method

```bash
xcodebuild -project "Auto-clicker.xcodeproj" -scheme "Auto-clicker" -destination 'platform=iOS Simulator,name=iPhone 16' test -only-testing:Auto-clickerUITests/Auto_clickerUITests/testExample
```

```bash
xcodebuild -project "Auto-clicker.xcodeproj" -scheme "Auto-clicker" -destination 'platform=iOS Simulator,name=iPhone 16' test -only-testing:Auto-clickerUITests/Auto_clickerUITestsLaunchTests/testLaunch
```

## Run a single unit test

- Unit tests use Swift Testing, not XCTest.
- The safest CLI scope is the full type or target:

```bash
xcodebuild -project "Auto-clicker.xcodeproj" -scheme "Auto-clicker" -destination 'platform=iOS Simulator,name=iPhone 16' test -only-testing:Auto-clickerTests/Auto_clickerTests
```

- If method-level Swift Testing selectors are unreliable, use Xcode’s Test Navigator.

## Linting and formatting

- No `SwiftLint`, `swift-format`, ESLint, Prettier, or custom lint command exists in the repo.
- Do not invent a lint step in automation output.
- Effective validation here means build success, relevant test success, and zero new diagnostics from your changes.

## Minimum validation expectations

- Swift source changes: run the relevant tests.
- Persistence or app-wiring changes: run the full test suite if possible.
- UI changes: run relevant UI tests when available.
- If the environment cannot run Xcode-based validation, state that clearly.

## Code Style and Conventions

## Imports

- Import only what the file uses.
- Follow existing patterns:
  - `SwiftUI` + `SwiftData` in app/view files.
  - `Foundation` + `SwiftData` in model files.
  - `Testing` in unit tests.
  - `XCTest` in UI tests.

## Formatting

- Follow standard Xcode Swift formatting.
- Use 4-space indentation.
- Preserve a trailing newline.
- Keep blank lines minimal and purposeful.
- Match the surrounding style before introducing new layout choices.

## Naming

- Types use UpperCamelCase.
- Functions, properties, locals, and parameters use lowerCamelCase.
- Match filenames to the primary type or view in the file.
- Keep the existing naming split intact: module name `Auto_clicker`, target name `Auto-clicker`.

## Architecture and types

- Follow the current structure instead of introducing a new architecture by default.
- Use SwiftUI views for UI and SwiftData `@Model` types for persisted entities.
- Use `@Environment(\.modelContext)` for writes and `@Query` for reading model collections.
- Keep persistence wiring near the app entry point unless the task clearly needs extraction.
- Prefer concrete Swift types over weakly typed wrappers.

## Error handling

- Handle recoverable errors explicitly.
- Never swallow errors with empty `catch` blocks.
- Preserve startup-critical behavior unless intentionally redesigning it; `Auto_clickerApp.swift` currently uses `fatalError` if `ModelContainer` creation fails.

## SwiftUI patterns

- Keep side effects out of `body`.
- Put mutations in helper methods, following `addScript()`, `deleteScripts(offsets:)`, and the action mutation helpers in `ContentView.swift`.
- Use animation intentionally for user-visible collection changes.
- Preserve previews where practical.

## Testing patterns

- Put unit and logic tests in `Auto-clickerTests`.
- Put interaction and launch tests in `Auto-clickerUITests`.
- Match the framework already used in the file; do not mix Swift Testing and XCTest casually.
- Update or add tests when behavior changes.

## Xcode project handling

- Prefer Xcode for file moves and target membership changes.
- Be careful with manual `project.pbxproj` edits.
- Use `project.pbxproj` as the source of truth for target names and build settings.

## Practical workflow for agents

1. Read the relevant Swift files before editing.
2. Match existing SwiftUI and SwiftData patterns.
3. Make the smallest viable change.
4. Validate immediately after the change.
5. Call out environment limitations, especially missing full Xcode.

## Avoid these mistakes

- Do not add unrelated tooling ecosystems.
- Do not claim a lint command exists when it does not.
- Do not skip validation reporting.
- Do not rewrite the starter architecture without a task-driven reason.

## Updating this file

- Keep it repository-specific and grounded in checked-in files.
- If `.cursor/rules/`, `.cursorrules`, or a correctly named `.github/copilot-instructions.md` is added later, merge the relevant rules here.
