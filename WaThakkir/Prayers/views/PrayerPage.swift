import SwiftUI

// MARK: - Prayer Page

struct PrayerPage: View {

    @Bindable var model: PrayerViewModel

    let compact: Bool

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    // MARK: - Page Layout

    var body: some View {

        VStack(spacing: 0) {

            // MARK: - Swipe Navigation

            TabView(selection: $model.tab) {

                // Yesterday

                cards(model.schedule.yesterday)
                    .accessibilityHidden(
                        model.tab != .yesterday
                    )
                    .tag(PrayerTab.yesterday)

                // Today

                cards(model.schedule.today)
                    .accessibilityHidden(
                        model.tab != .today
                    )
                    .tag(PrayerTab.today)
            }
            .tabViewStyle(
                .page(indexDisplayMode: .never)
            )

            // MARK: - Pagination Dots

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
                            .frame(width: 6, height: 6)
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
                    .accessibilityLabel(Text(tab.title))
                    .accessibilityAddTraits(
                        model.tab == tab ? .isSelected : []
                    )
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    // MARK: - Prayer Cards

    private func cards(
        _ entries: [PrayerEntry]
    ) -> some View {

        ScrollView(.vertical, showsIndicators: false) {

            VStack(spacing: compact ? 8 : 10) {

                ForEach(entries) { entry in

                    PrayerCard(
                        name: entry.prayer.name,
                        time: model.time(entry),
                        state: model.state(entry),
                        compact: compact
                    ) {
                        model.tap(entry)
                    }
                }
            }
            .padding(.horizontal, 20)
            .animation(
                reduceMotion
                    ? nil
                    : .easeInOut(duration: 0.45),
                value: model.next?.id
            )
        }
        .scrollBounceBehavior(.basedOnSize)
        .environment(\.layoutDirection, .rightToLeft)
    }
}
