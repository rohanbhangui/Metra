//
//  WidgetFont.swift
//  MetraLiveActivity
//

import SwiftUI
import CoreText

enum WidgetFont {
    private static let appPillTimerSize: CGFloat = 46
    private static let appPillTimerTracking: CGFloat = -1.4
    private static let timerWeight: Font.Weight = .medium

    static func timer(_ size: CGFloat) -> Font {
        sans(size, timerWeight)
    }

    static func timerTracking(for size: CGFloat) -> CGFloat {
        appPillTimerTracking * size / appPillTimerSize
    }

    static let hasManrope: Bool = {
        let urls = fontResourceURLs()
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return urls.contains { $0.lastPathComponent.localizedCaseInsensitiveContains("manrope") }
    }()

    private static func fontResourceURLs() -> [URL] {
        let extensions = ["ttf", "otf"]
        let bundledURLs = extensions.flatMap { ext in
            Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: nil) ?? []
        }

        let containingAppURL = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let containingAppBundle = Bundle(url: containingAppURL)
        let appURLs = extensions.flatMap { ext in
            containingAppBundle?.urls(forResourcesWithExtension: ext, subdirectory: nil) ?? []
        }

        return bundledURLs + appURLs
    }

    static func sans(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        guard hasManrope else { return .system(size: size, weight: weight) }

        let name: String
        switch weight {
        case .bold: name = "ManropeVariable-Light_Bold"
        case .semibold: name = "ManropeVariable-Light_SemiBold"
        case .medium: name = "ManropeVariable-Light_Medium"
        case .light: name = "ManropeVariable-Light_Light"
        default: name = "ManropeVariable-Light_Regular"
        }
        return .custom(name, size: size)
    }
}
