<p align="center">
  <img src="metra-og.png" alt="Metra" width="100%" />
</p>

# Metra

Metra is an iOS focus-timer app for running several named Pomodoro-style timers side by side. Instead of one countdown, you page horizontally through a deck of timers — weather-app style — each set, started, paused, and completed with a drag gesture rather than buttons.

## How it works

- **Gesture-driven timers** — pull a timer's pill up to start it, tap to pause/resume, drag it down to mark it complete, and reset with a tap. A built-in guided tour walks new users through each gesture.
- **Multiple timers, one deck** — swipe sideways between timers; the last page is always "add a new timer." Each timer gets its own accent color and optional break duration.
- **Wall-clock accurate** — countdowns are driven off an absolute `endAt` timestamp rather than a decrementing counter, so remaining time stays correct across backgrounding, screen lock, and app relaunch.
- **Live Activities & Dynamic Island** — running timers surface on the Lock Screen and in the Dynamic Island, with play/pause and reset controls that work without opening the app.
- **Siri & Shortcuts** — start, pause, resume, complete, and check the status of timers by voice or from the Shortcuts app, backed by App Intents and an app-group shared timer store.
- **App blocking while focused** — optionally shield selected apps, websites, or categories (via Screen Time / Family Controls) for as long as a timer is running.
- **Notifications, sounds & haptics** — configurable completion sound and haptic feedback when a timer finishes.
- **Light / dark / system appearance**, all synced across the app, widgets, and Live Activity.

## Project structure

- `Metra/` — the main app (SwiftUI views, timer model/store, Siri intents, app blocking, settings).
- `MetraLiveActivity/` — the Live Activity / Dynamic Island widget extension.
- `Metra.xcodeproj` — Xcode project.

## Requirements

- Xcode (recent version supporting Swift Concurrency, ActivityKit, and App Intents)
- iOS device or simulator running a version that supports Live Activities and Family Controls

## Getting started

1. Open `Metra.xcodeproj` in Xcode.
2. Select the `Metra` scheme and a simulator or device.
3. Build and run.

Screen Time permissions are required for the app-blocking feature; Live Activities require a physical device or a simulator with Dynamic Island support to see the full experience.
