---
name: add-feature-skill
description: >
  Guide for adding new features to BrewPilot. Covers architecture,
  extension points, patterns, and build process.
---

## Overview

BrewPilot is a macOS menu bar app for managing Homebrew services (start, stop, restart) with a live-updating UI.

## Architecture

BrewPilot is a single-file SwiftUI app (`BrewPilot.swift`, ~394 lines). All data models, the service manager, views, and the app entry point live in this one file.

- **Data source**: Homebrew CLI — discovers brew binary at `/opt/homebrew/bin/brew` or `/usr/local/bin/brew`, calls `brew services list --json` via `Process()`, and parses the JSON output
- **State management**: `ObservableObject` + `@Published` (NOT `@Observable`). The app uses `@StateObject` in the app entry point and `@ObservedObject` in views.
- **Refresh timer**: Lives in the VIEW (`ContentView`), not in the manager — uses `Timer.publish(every: 5, on: .main, in: .common).autoconnect()` with `.onReceive`
- **Service actions**: `start`, `stop`, `restart` are executed via `Process()` calling `brew services <action> <name>`, followed by a 500ms sleep and a refresh

## Key Types

| Type | Role |
|---|---|
| `BrewService` | Struct — service name, status, user, file path. Contains nested `ServiceStatus` enum |
| `BrewService.ServiceStatus` | Enum (started/stopped/error/none/unknown) with computed `color`, `label`, `symbolName` |
| `BrewServiceManager` | `@MainActor ObservableObject` — discovers brew, runs commands, parses JSON, holds `@Published` service list |
| `ServiceRowView` | Single service row with hover-reveal action buttons |
| `ActionButton` | Reusable small button with SF Symbol, color, and tooltip |
| `ContentView` | Main popover view — header, service list, error state, empty state, footer with refresh timer |
| `BrewPilotApp` | `@main` entry point — `MenuBarExtra` with `.window` style, uses `@StateObject` for manager |

## How to Add a Feature

1. **Extend the data model** if needed. Add properties to `BrewService` or new cases to `ServiceStatus`. If the data comes from a different brew command, add a new `@Published` property to `BrewServiceManager`.

2. **Add a command method** on `BrewServiceManager`. Follow the pattern of `start()`/`stop()`/`restart()`: call `runBrewServiceCommand()` with the action name. For entirely new brew commands (not `brew services`), use `runCommand()` directly with custom arguments.

3. **Update the JSON parser** if new fields are needed. `parseJSON()` reads from `brew services list --json` output — add new field extraction in the `compactMap` closure.

4. **Create or modify views**. Pass the manager as `@ObservedObject`. Action callbacks use `Task { await manager.someMethod(service) }` for async calls. Use the hover pattern from `ServiceRowView` for interactive elements.

5. **Wire into the UI**. New per-service actions go in `ServiceRowView`'s hover button group. New global features go in `ContentView`'s header or footer sections.

6. **Build and test** (see Build & Test below).

## Extension Points

- **New service actions**: Add a method on `BrewServiceManager` (e.g., `info()`, `cleanup()`), then add an `ActionButton` in `ServiceRowView`'s hover group.
- **New BrewService properties**: Add fields to the `BrewService` struct, parse them in `parseJSON()`, and display them in `ServiceRowView`.
- **New brew commands**: Add a method on `BrewServiceManager` that calls `runCommand(brewPath, arguments: [...])` with different brew subcommands (e.g., `brew list`, `brew info`).
- **New global views**: Add sections between the service list and footer in `ContentView`, or add toolbar items in the header.
- **Additional status cases**: Add new cases to `ServiceStatus` with corresponding `color`, `label`, and `symbolName` computed properties.

## Conventions

- **Single file**: All code goes in `BrewPilot.swift`. Do not create additional Swift files.
- **State pattern**: `ObservableObject` + `@Published` on `BrewServiceManager`, `@StateObject` in the app, `@ObservedObject` in views. Do NOT use `@Observable`.
- **@MainActor**: The manager class is annotated `@MainActor`. All published property updates happen on the main thread.
- **Async actions**: Service commands are `async` methods called from `Task { }` blocks in views.
- **SF Symbols**: `mug.fill` for the app, `circle.fill` / `circle` / `exclamationmark.circle.fill` for service status, `play.fill` / `stop.fill` / `arrow.clockwise` for actions.
- **Hover reveal**: Action buttons in `ServiceRowView` are hidden by default and shown on hover with `.onHover` + `withAnimation`.
- **Color scheme**: Green for running, red for error/stop action, orange for restart/unknown, gray for stopped.
- **MARK comments**: Use `// MARK: -` to separate Data Model, Brew Service Manager, views, and App Entry Point.
- **Layout**: Fixed frame width of 280pt on `ContentView`, max scroll height of 300pt.

## Build & Test

```bash
# Build
bash build.sh

# Run manually
swiftc -parse-as-library -O -o BrewPilot BrewPilot.swift && ./BrewPilot

# Test parsing logic
swift test_parse.swift
```

The build script compiles with `swiftc -parse-as-library -O` and generates `Info.plist` inline. The resulting binary runs as a menu bar app with no Dock icon (LSUIElement = true).
