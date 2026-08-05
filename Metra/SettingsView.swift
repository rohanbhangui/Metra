//
//  SettingsView.swift
//  Metra
//

import FamilyControls
import SwiftUI

enum MetraAppearance: String, CaseIterable, Identifiable {
    case light
    case dark
    case system

    var id: String { rawValue }

    var label: String {
        switch self {
        case .light: return "Light"
        case .dark: return "Dark"
        case .system: return "System"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

struct SettingsView: View {
    @Binding var appearanceRaw: String
    @AppStorage(AppBlocking.enabledKey, store: UserDefaults(suiteName: "group.com.plaendesignco.Metra")) private var blocksAppsWhenActive = false
    @AppStorage(CompletionSound.storageKey) private var completionSoundRaw: String = CompletionSound.system.rawValue
    @AppStorage(CompletionSound.soundEnabledKey) private var soundEnabled: Bool = false
    @AppStorage(CompletionSound.hapticsKey) private var completionHaptics: Bool = true
    @AppStorage("metra.breakDuration") private var breakDuration: Int = 5
    @Environment(\.dismiss) private var dismiss
    @State private var activitySelection = AppBlocking.selection
    @State private var showsActivityPicker = false
    @State private var blockerError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $appearanceRaw) {
                        ForEach(MetraAppearance.allCases) { appearance in
                            Text(appearance.label).tag(appearance.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Break Time") {
                    Picker("Break Duration", selection: $breakDuration) {
                        Text("5 min").tag(5)
                        Text("10 min").tag(10)
                    }
                    .pickerStyle(.segmented)
                }

                Section("Sounds & Haptics") {
                    Toggle("Completion Sound", isOn: $soundEnabled)
                        .onChange(of: soundEnabled) { _, enabled in
                            if enabled { Sounds.playCompletion() }
                        }
                    if soundEnabled {
                        Picker("Sound", selection: $completionSoundRaw) {
                            ForEach(CompletionSound.allCases) { sound in
                                Text(sound.label).tag(sound.rawValue)
                            }
                        }
                        .pickerStyle(.menu)
                        .onChange(of: completionSoundRaw) { _, _ in
                            Sounds.playCompletion()
                        }
                    }
                    Toggle("Haptic Feedback", isOn: $completionHaptics)
                }

                Section("App Blocking") {
                    Toggle("Block apps when timer is active", isOn: $blocksAppsWhenActive)
                        .onChange(of: blocksAppsWhenActive) { _, enabled in
                            updateBlocking(enabled: enabled)
                        }

                    Button {
                        Task { @MainActor in
                            await requestBlockingAuthorizationIfNeeded()
                            showsActivityPicker = true
                        }
                    } label: {
                        settingsRow(title: "Choose Apps & Websites", detail: blockingSelectionDetail)
                    }

                    if let blockerError {
                        Text(blockerError)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("About") {
                    Link(destination: URL(string: "https://plaen.co")!) {
                        settingsRow(title: "Privacy Policy", detail: "plaen.co")
                    }

                    Link(destination: URL(string: "mailto:metra-support@plaen.co")!) {
                        settingsRow(title: "Support", detail: "metra-support@plaen.co")
                    }
                }

                Text(appVersionText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .listRowBackground(Color.clear)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .familyActivityPicker(isPresented: $showsActivityPicker, selection: $activitySelection)
        .onAppear {
            activitySelection = AppBlocking.selection
            blocksAppsWhenActive = AppBlocking.isEnabled
        }
        .onChange(of: activitySelection) { _, selection in
            AppBlocking.selection = selection
            AppBlocking.sync(snapshots: SharedTimerStorage.load())
        }
    }

    private var blockingSelectionDetail: String {
        let selectedCount = activitySelection.applicationTokens.count
            + activitySelection.webDomainTokens.count
            + activitySelection.categoryTokens.count
        if selectedCount == 0 {
            return "Select apps, websites, or categories to block while a timer runs."
        }
        return selectedCount == 1 ? "1 selected" : "\(selectedCount) selected"
    }

    private var appVersionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        guard let build, !build.isEmpty, build != version else { return "Version \(version)" }
        return "Version \(version) (\(build))"
    }

    private func updateBlocking(enabled: Bool) {
        AppBlocking.isEnabled = enabled
        blockerError = nil

        if enabled {
            Task { @MainActor in
                await requestBlockingAuthorizationIfNeeded()
                AppBlocking.sync(snapshots: SharedTimerStorage.load())
            }
        } else {
            AppBlocking.sync(snapshots: SharedTimerStorage.load())
        }
    }

    @MainActor
    private func requestBlockingAuthorizationIfNeeded() async {
        do {
            try await AppBlocking.requestAuthorization()
        } catch {
            blocksAppsWhenActive = false
            AppBlocking.isEnabled = false
            blockerError = "Screen Time permission was not granted."
        }
    }

    private func settingsRow(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    SettingsView(appearanceRaw: .constant(MetraAppearance.light.rawValue))
}
