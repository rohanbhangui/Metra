//
//  ContentView.swift
//  Metra
//
//  Horizontal, weather-app style pager over the timers plus a trailing
//  "+" add page. Paging tracks the finger 1:1 and settles with a spring.
//  The page dots and the "?" tour button live in a fixed bottom bar that
//  never moves with the pages.
//

import SwiftUI
import WidgetKit

struct ContentView: View {
    @State private var store = TimerStore()
    @State private var currentPage = 0
    @State private var dragX: CGFloat = 0
    @State private var showTour = false
    @State private var showSettings = false
    @State private var showSplash = true
    @State private var showOnboarding = false
    @AppStorage("metra.hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage("metra.appearance", store: UserDefaults(suiteName: "group.com.plaendesignco.Metra")) private var appearanceRaw = MetraAppearance.light.rawValue
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let pageCount = store.timers.count + 1 // + add page

            ZStack {
                Field.appBackground.ignoresSafeArea()

                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        ForEach(Array(store.timers.enumerated()), id: \.element.id) { idx, _ in
                            TimerPageView(
                                store: store,
                                index: idx,
                                currentPage: $currentPage,
                                dragX: $dragX,
                                pageCount: pageCount,
                                screenWidth: width,
                                settle: settle
                            )
                            .frame(width: width)
                        }

                        AddTimerPage(
                            currentPage: $currentPage,
                            dragX: $dragX,
                            pageCount: pageCount,
                            screenWidth: width,
                            settle: settle,
                            onAdd: addTimer,
                            store: store
                        )
                        .frame(width: width)
                    }
                    .frame(width: width * CGFloat(pageCount), alignment: .leading)
                    .offset(x: -CGFloat(currentPage) * width + dragX)
                    .frame(width: width, alignment: .leading)

                    bottomBar(pageCount: pageCount, screenWidth: width)
                }

                if showTour {
                    GuidedTourView {
                        withAnimation(.easeInOut(duration: 0.2)) { showTour = false }
                    }
                }

                if showOnboarding {
                    GuidedTourView {
                        withAnimation(.easeInOut(duration: 0.2)) { showOnboarding = false }
                    }
                }

                if showSplash {
                    SplashView {
                        showSplash = false
                        if !hasCompletedOnboarding {
                            hasCompletedOnboarding = true
                            Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 400_000_000)
                                withAnimation(.easeInOut(duration: 0.2)) { showOnboarding = true }
                            }
                        }
                    }
                }
            }
        }
        .task {
            Notifications.requestAuthorization()
            while !Task.isCancelled {
                store.mergeSharedSnapshots()
                store.tick()
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.mergeSharedSnapshots()
                store.tick()
            }
        }
        .onOpenURL { url in
            openTimer(url)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(appearanceRaw: $appearanceRaw)
                .preferredColorScheme(MetraAppearance(rawValue: appearanceRaw)?.colorScheme)
        }
        .onChange(of: appearanceRaw) { _, _ in
            WidgetCenter.shared.reloadAllTimelines()
            Task { await MetraLiveActivityCoordinator.sync(timers: store.timers) }
        }
        .preferredColorScheme(MetraAppearance(rawValue: appearanceRaw)?.colorScheme)
    }

    /// Fixed bottom bar: page dots centered, "?" tour button bottom-left.
    /// Stays put while the pages slide.
    private func bottomBar(pageCount: Int, screenWidth: CGFloat) -> some View {
        ZStack {
            PageDots(
                currentPage: currentPage,
                dragX: dragX,
                pageCount: pageCount,
                screenWidth: screenWidth
            )

            HStack {
                bottomIconButton(systemName: "questionmark") {
                    withAnimation(.easeInOut(duration: 0.2)) { showTour = true }
                }

                Spacer()

                bottomIconButton(systemName: "gearshape") {
                    showSettings = true
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    private func bottomIconButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Field.resetIcon)
                .frame(width: 32, height: 32)
                .background(Field.ink.opacity(0.07), in: Circle())
        }
    }

    private func settle(_ page: Int) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            currentPage = max(0, min(store.timers.count, page))
            dragX = 0
        }
    }

    private func addTimer() {
        store.addTimer()
        settle(store.timers.count - 1)
        Haptics.impact(.light)
    }

    private func openTimer(_ url: URL) {
        guard url.scheme == "metra",
              url.host == "timer",
              let idString = url.pathComponents.dropFirst().first,
              let id = UUID(uuidString: idString),
              let index = store.timers.firstIndex(where: { $0.id == id }) else {
            return
        }

        showTour = false
        store.mergeSharedSnapshots()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            currentPage = index
            dragX = 0
        }
    }
}

#Preview {
    ContentView()
}
