//
//  AppBlocking.swift
//  Metra
//

import FamilyControls
import Foundation
import ManagedSettings

enum AppBlocking {
    static let enabledKey = "metra.blocking.enabled"

    private static let appGroupID = "group.com.plaendesignco.Metra"
    private static let selectionKey = "metra.blocking.selection"
    private static let store = ManagedSettingsStore()

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }

    static var isEnabled: Bool {
        get { defaults?.bool(forKey: enabledKey) ?? false }
        set {
            defaults?.set(newValue, forKey: enabledKey)
            if !newValue {
                clearShields()
            }
        }
    }

    static var selection: FamilyActivitySelection {
        get {
            guard let data = defaults?.data(forKey: selectionKey),
                  let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else {
                return FamilyActivitySelection()
            }
            return selection
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            defaults?.set(data, forKey: selectionKey)
        }
    }

    static func requestAuthorization() async throws {
        try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
    }

    static func sync(timers: [PomodoroTimer]) {
        sync(isAnyTimerRunning: timers.contains { $0.mode == .running })
    }

    static func sync(snapshots: [SharedTimerSnapshot]) {
        sync(isAnyTimerRunning: snapshots.contains { $0.mode == TimerMode.running.rawValue })
    }

    private static func sync(isAnyTimerRunning: Bool) {
        guard isEnabled, isAnyTimerRunning else {
            clearShields()
            return
        }

        let selection = selection
        store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
        store.shield.applicationCategories = selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
        store.shield.webDomainCategories = selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
    }

    private static func clearShields() {
        store.clearAllSettings()
    }
}
