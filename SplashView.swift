//
//  SplashView.swift
//  Metra
//

import SwiftUI

struct SplashView: View {
    var onComplete: () -> Void

    @State private var markScale: CGFloat = 1
    @State private var splashOpacity: Double = 1

    private let splashBrown = Color(hex: 0x240B00)
    private let peachGradient = LinearGradient(
        colors: [Color(hex: 0xFFC4A0), Color(hex: 0xFF8360)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    var body: some View {
        GeometryReader { geo in
            let fillScale = ceil(sqrt(geo.size.width * geo.size.width + geo.size.height * geo.size.height) / 35) + 2

            ZStack {
                splashBrown.ignoresSafeArea()

                peachGradient
                    .ignoresSafeArea()
                    .mask {
                        Image("VectorMark")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 90, height: 90)
                            .scaleEffect(markScale)
                    }
            }
            .ignoresSafeArea()
            .onAppear {
                Task { @MainActor in
                    // Hold mark on screen
                    try? await Task.sleep(nanoseconds: 700_000_000)

                    // Spring back (anticipation pull)
                    withAnimation(.spring(response: 0.18, dampingFraction: 0.72)) {
                        markScale = 0.78
                    }
                    try? await Task.sleep(nanoseconds: 140_000_000)

                    // Slam forward — gradient strokes take over the screen
                    withAnimation(.easeIn(duration: 0.18)) {
                        markScale = fillScale
                    }
                    try? await Task.sleep(nanoseconds: 210_000_000)

                    // Fade the entire splash out, revealing the already-rendered UI
                    withAnimation(.easeOut(duration: 0.22)) {
                        splashOpacity = 0
                    }
                    try? await Task.sleep(nanoseconds: 250_000_000)

                    onComplete()
                }
            }
        }
        .opacity(splashOpacity)
        .ignoresSafeArea()
    }
}

#Preview {
    SplashView(onComplete: {})
}
