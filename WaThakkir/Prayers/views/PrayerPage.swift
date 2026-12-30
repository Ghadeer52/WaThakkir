import SwiftUI
import UIKit

// MARK: - Prayer Page

@MainActor
struct PrayerPage: View {

    @Bindable var model: PrayerViewModel

    let compact: Bool

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    @Environment(\.scenePhase)
    private var phase

    @State private var showWatchSettings = false

    private let sync = PhoneSync.shared

    // MARK: - Watch Indicator Visibility

    private var showWatchIndicator: Bool {

        guard !model.isDemo else {
            return false
        }

        return !sync.isPaired ||
            !sync.isWatchAppInstalled
    }

    // MARK: - Page Layout

    var body: some View {

        VStack(spacing: 0) {

            // MARK: - Swipe Navigation

            TabView(selection: $model.tab) {

                // Yesterday

                cards(
                    model.schedule.yesterday,
                    isToday: false
                )
                .accessibilityHidden(
                    model.tab != .yesterday
                )
                .tag(PrayerTab.yesterday)

                // Today

                cards(
                    model.schedule.today,
                    isToday: true
                )
                .accessibilityHidden(
                    model.tab != .today
                )
                .tag(PrayerTab.today)
            }

            .tabViewStyle(
                .page(indexDisplayMode: .never)
            )

            // MARK: - Bottom Navigation

            bottomNavigation
        }

        .environment(
            \.layoutDirection,
            .leftToRight
        )

        // MARK: - Watch Status

        .onAppear {

            sync.refreshState()
        }

        .onChange(of: phase) { _, newPhase in

            if newPhase == .active {

                sync.refreshState()
            }
        }

        // MARK: - Open Settings

        .sheet(isPresented: $showWatchSettings) {

            SettingsSheet(focusWatch: true)
                .environment(
                    \.layoutDirection,
                    .rightToLeft
                )
                .environment(
                    \.locale,
                    Locale(identifier: "ar_SA")
                )
                .preferredColorScheme(.dark)
        }
    }

    // MARK: - Bottom Navigation

    private var bottomNavigation: some View {

        ZStack {

            // Centered pagination dots

            paginationDots

            // Watch indicator on the physical left

            HStack(spacing: 0) {

                if showWatchIndicator {

                    watchButton
                        .transition(.opacity)
                }

                Spacer()
            }
            .padding(.horizontal, 20)
        }

        .frame(maxWidth: .infinity)
        .frame(height: 44)

        .animation(
            reduceMotion
                ? nil
                : .easeInOut(duration: 0.25),
            value: showWatchIndicator
        )

        .environment(
            \.layoutDirection,
            .leftToRight
        )
    }

    // MARK: - Pagination Dots

    private var paginationDots: some View {

        HStack(spacing: 0) {

            ForEach(
                PrayerTab.allCases,
                id: \.self
            ) { tab in

                Button {

                    withAnimation(
                        reduceMotion
                            ? nil
                            : .easeInOut(duration: 0.25)
                    ) {

                        model.tab = tab
                    }

                } label: {

                    Circle()
                        .fill(
                            .white.opacity(
                                model.tab == tab ? 1 : 0.36
                            )
                        )
                        .frame(
                            width: 6,
                            height: 6
                        )
                        .padding(.horizontal, 5)
                        .frame(
                            width: 44,
                            height: 44,
                            alignment: tab == .today
                                ? .leading
                                : .trailing
                        )
                        .contentShape(Rectangle())
                }

                .buttonStyle(.plain)

                .accessibilityLabel(
                    Text(tab.title)
                )

                .accessibilityAddTraits(
                    model.tab == tab
                        ? .isSelected
                        : []
                )
            }
        }
    }

    // MARK: - Apple Watch Button

    private var watchButton: some View {

        Button {

            showWatchSettings = true

        } label: {

            watchIcon

                .font(
                    .system(
                        size: 22,
                        weight: .regular
                    )
                )

                .foregroundStyle(
                    .white.opacity(0.65)
                )

                .frame(
                    width: 44,
                    height: 44
                )

                .contentShape(Rectangle())
        }

        .buttonStyle(.plain)

        .accessibilityLabel(
            sync.isPaired
                ? "تطبيق الساعة غير مثبت"
                : "الساعة غير مقترنة"
        )

        .accessibilityHint(
            "يفتح الإعدادات"
        )

        .accessibilityShowsLargeContentViewer {

            Label(
                "الساعة",
                systemImage: "applewatch"
            )
        }
    }

    // MARK: - Watch Icon

    @ViewBuilder
    private var watchIcon: some View {

        if UIImage(
            systemName: "applewatch.slash"
        ) != nil {

            Image(systemName: "applewatch.slash")

        } else {

            ZStack {

                Image(systemName: "applewatch")

                Rectangle()
                    .frame(
                        width: 1.7,
                        height: 27
                    )
                    .rotationEffect(.degrees(-40))
            }
        }
    }

    // MARK: - Prayer Cards

    private func cards(
        _ entries: [PrayerEntry],
        isToday: Bool
    ) -> some View {

        GeometryReader { proxy in

            // Responsive design scale

            let scale = min(
                max(proxy.size.width, 308),
                440
            ) / 440

            ScrollView(
                .vertical,
                showsIndicators: false
            ) {

                VStack(
                    spacing: (compact ? 9 : 10.5) * scale
                ) {

                    ForEach(entries) { entry in

                        PrayerCard(

                            name: entry.prayer.name,

                            time: model.time(entry),

                            state: model.state(entry),

                            scale: scale,

                            isPrayerTime: isToday &&
                                model.isPrayerTime(entry),

                            spokenTime: model.spokenTime(entry),

                            spokenCountdown:
                                model.spokenCountdown(entry)

                        ) {

                            model.tap(entry)
                        }
                    }
                }

                // MARK: - Card Width

                .frame(width: 396 * scale)

                .frame(maxWidth: .infinity)

                // MARK: - Card Expansion Animation

                .animation(
                    reduceMotion
                        ? nil
                        : .easeInOut(duration: 0.45),
                    value: isToday
                        ? model.expandedPrayerID
                        : nil
                )

                // MARK: - Prayer Time Transition

                .animation(
                    reduceMotion
                        ? nil
                        : .easeInOut(duration: 0.3),
                    value: isToday
                        ? model.activePrayer?.id
                        : nil
                )
            }

            .scrollBounceBehavior(.basedOnSize)

            .environment(
                \.layoutDirection,
                .rightToLeft
            )
        }
    }
}
