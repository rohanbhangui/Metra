//
//  Theme.swift
//  Metra
//
//  Design tokens, gradient builders and shared layout math for the
//  Pomodoro gradient timer.
//

import SwiftUI
import CoreText
#if canImport(UIKit)
import UIKit
#endif

// MARK: - App font

/// Manrope (variable font) when bundled, falling back to SF otherwise.
/// Drop `Manrope-VariableFont_wght.ttf` anywhere inside the Metra folder and
/// it registers at launch — `.weight()` resolves against the variable axes.
enum AppFont {
    static let pillTimerSize: CGFloat = 46
    static let pillTimerTracking: CGFloat = -1.4

    static var pillTimer: Font {
        sans(pillTimerSize, .medium)
    }

    /// Lazily registers every bundled font exactly once, first time any view
    /// asks for a font — so previews work without going through MetraApp.
    static let hasManrope: Bool = {
        let urls: [URL] = ["ttf", "otf"].flatMap { ext -> [URL] in
            Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: nil) ?? []
        }
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return urls.contains { $0.lastPathComponent.localizedCaseInsensitiveContains("manrope") }
    }()

    static func registerCustomFonts() {
        _ = hasManrope
    }

    static func sans(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        guard hasManrope else { return .system(size: size, weight: weight) }
        // Address the variable font's named instances by PostScript name —
        // the family's default axis position is Light, so `.weight()` alone
        // can't be trusted to resolve the heavier weights.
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

extension Color {
    /// Convenience initialiser from a 0xRRGGBB hex literal.
    init(hex: UInt, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// A light/dark color that still respects `.preferredColorScheme` in previews and settings.
    static func adaptive(light: UInt, dark: UInt, opacity: Double = 1) -> Color {
        #if canImport(UIKit)
        Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: opacity
            )
        })
        #else
        Color(hex: light, opacity: opacity)
        #endif
    }
}

/// Colors, gradients and layout constants for the timer field.
enum Field {
    // MARK: Static colors
    static let appBackground = Color.adaptive(light: 0xF4F2F0, dark: 0x101012)
    static let headerLabel = Color.adaptive(light: 0x9D9791, dark: 0x8D8782)
    static let hintText = Color.adaptive(light: 0x8A847E, dark: 0xAAA39D)
    static let resetIcon = Color.adaptive(light: 0x6F6B66, dark: 0xC7C1BC)
    static let ink = Color.adaptive(light: 0x1B1B1D, dark: 0xF2F0ED)
    static let nearWhite = Color.adaptive(light: 0xFFFDFC, dark: 0x111113)

    // MARK: Layout
    static let cornerRadius: CGFloat = 30
    static let pillCornerRadius: CGFloat = 22
    /// Pill height plus top/bottom clearance, used by the position formula.
    static let pillClearance: CGFloat = 124

    // MARK: Static gradients
    static let idle = LinearGradient(
        stops: [
            .init(color: Color.adaptive(light: 0xCFCAC5, dark: 0x333236), location: 0),
            .init(color: Color.adaptive(light: 0xE3DFDB, dark: 0x242427), location: 0.45),
            .init(color: Color.adaptive(light: 0xF7F5F3, dark: 0x151517), location: 1),
        ],
        startPoint: .top, endPoint: .bottom
    )

    static let paused = LinearGradient(
        stops: [
            .init(color: Color.adaptive(light: 0xA8A5A2, dark: 0x3A393D), location: 0),
            .init(color: Color.adaptive(light: 0xC4C1BF, dark: 0x302F33), location: 0.20),
            .init(color: Color.adaptive(light: 0xE4E2E1, dark: 0x242428), location: 0.60),
            .init(color: Color.adaptive(light: 0xF6F5F5, dark: 0x161619), location: 0.90),
        ],
        startPoint: .top, endPoint: .bottom
    )

    static let done = LinearGradient(
        stops: [
            .init(color: Color(hex: 0x3FA84F), location: 0),
            .init(color: Color(hex: 0x59BD66), location: 0.55),
            .init(color: Color(hex: 0x7ECF87), location: 1),
        ],
        startPoint: .top, endPoint: .bottom
    )

    static let breakAccent = Color(hex: 0x38C7CF)

    static let addPage = LinearGradient(
        stops: [
            .init(color: Color.adaptive(light: 0xE2DFDC, dark: 0x2E2D31), location: 0),
            .init(color: Color.adaptive(light: 0xEEECEA, dark: 0x222226), location: 0.5),
            .init(color: Color.adaptive(light: 0xF7F5F3, dark: 0x151517), location: 1),
        ],
        startPoint: .top, endPoint: .bottom
    )

    // MARK: Dynamic gradients

    /// Running field: the accent color drains toward white as time elapses.
    static func running(accent: Color, progress: Double) -> LinearGradient {
        let p = max(0, min(1, progress))
        let stop1 = accent.mix(with: nearWhite, by: p * 0.8)
        let stop2 = accent.mix(with: nearWhite, by: 1 - 0.55 * (1 - p * 0.9))
        let loc2 = 0.20 + p * 0.30
        let loc3 = min(0.98, 0.75 + p * 0.20)
        return LinearGradient(
            stops: [
                .init(color: stop1, location: 0),
                .init(color: stop2, location: loc2),
                .init(color: nearWhite, location: loc3),
                .init(color: nearWhite, location: 1),
            ],
            startPoint: .top, endPoint: .bottom
        )
    }

    /// Preview shown while swiping up from `set`: accent bleeds in as the finger climbs.
    static func lifting(accent: Color, lift: Double) -> LinearGradient {
        let l = max(0, min(1, lift))
        return LinearGradient(
            stops: [
                .init(color: accent.mix(with: Color.adaptive(light: 0xCFCAC5, dark: 0x333236), by: 1 - l * 0.7), location: 0),
                .init(color: Color.adaptive(light: 0xE9E5E2, dark: 0x242427), location: 0.45),
                .init(color: Color.adaptive(light: 0xF9F8F7, dark: 0x151517), location: 1),
            ],
            startPoint: .top, endPoint: .bottom
        )
    }
}

// MARK: - Pill position

/// The pill's vertical fraction of the field: 1 = full/top, 0 = floor.
/// In `set` the pill rests on the floor; only a live slide-to-start lifts it.
func timerFraction(_ timer: PomodoroTimer, pullFraction: Double) -> Double {
    switch timer.mode {
    case .set:
        return min(1, max(0, pullFraction))
    case .done:
        return 0
    case .running:
        let total = timer.activeTotalSeconds
        guard total > 0 else { return 0 }
        if let endAt = timer.endAt {
            return max(0, min(1, endAt.timeIntervalSinceNow / Double(total)))
        }
        return Double(timer.remainingSeconds) / Double(total)
    case .paused:
        let total = timer.activeTotalSeconds
        return total > 0 ? Double(timer.remainingSeconds) / Double(total) : 0
    }
}

/// Converts a fraction into the pill's top offset within a field of the given height.
func pillTopOffset(fraction f: Double, height: CGFloat) -> CGFloat {
    (1 - f) * (height - Field.pillClearance) + 14
}

// MARK: - Gesture vocabulary

enum DragAxis { case horizontal, vertical }
enum GestureTarget { case field, pill, deleteZone }
