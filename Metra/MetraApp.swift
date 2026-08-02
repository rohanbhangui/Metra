//
//  MetraApp.swift
//  Metra
//
//  Created by Rohan Bhangui on 2026-07-29.
//

import AppIntents
import SwiftUI

@main
struct MetraApp: App {
    init() {
        AppFont.registerCustomFonts()
        MetraAppShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
