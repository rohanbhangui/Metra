//
//  MetraApp.swift
//  Metra
//
//  Created by Rohan Bhangui on 2026-07-29.
//

import SwiftUI

@main
struct MetraApp: App {
    init() {
        AppFont.registerCustomFonts()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
