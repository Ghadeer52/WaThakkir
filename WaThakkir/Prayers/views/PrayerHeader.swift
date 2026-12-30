import SwiftUI
import CoreText

// MARK: - Prayer Header

struct PrayerHeader: View {

    let model: PrayerViewModel
    let compact: Bool
    let onSettings: (() -> Void)?

    // MARK: - Uthmanic Quran Font

    private static let titleFont: Font = {

        guard let url = Bundle.main.url(
            forResource: "UthmanicHafs1Ver18",
            withExtension: "ttf"
        ) else {

            print("Missing UthmanicHafs1Ver18.ttf in the WaThakkir app target.")

            return .custom(
                "GeezaPro",
                fixedSize: 30
            )
        }

        CTFontManagerRegisterFontsForURL(
            url as CFURL,
            .process,
            nil
        )

        return .custom(
            "KFGQPCHAFSUthmanicScript-Regula",
            fixedSize: 38
        )
    }()

    // MARK: - Header Layout

    var body: some View {

        VStack(
            alignment: .leading,
            spacing: compact ? 16 : 28
        ) {

            // MARK: - Main Header

            VStack(
                alignment: .leading,
                spacing: 6
            ) {

                HStack(alignment: .center) {

                    // MARK: - App Title

                    Text(verbatim: "وَذَكِّرۡ")
                        .font(Self.titleFont)
                        .fixedSize()
                        .frame(height: 46)
                        .contentShape(Rectangle())
                        .accessibilityLabel("وذكر")
                        #if DEBUG
                        .contextMenu {

                            // Interactive Demo

                            Button(
                                "عرض اليوم",
                                systemImage: "play.rectangle"
                            ) {
                                model.openTimeline()
                            }

                            // Return to Device Time

                            Button("وقت الجهاز") {
                                model.simulate()
                            }

                            // Prayer Presets

                            Menu("أوقات الصلاة") {

                                Button("قبل الفجر") {
                                    model.simulate(4, 58)
                                }

                                Button("قبل الظهر") {
                                    model.simulate(11, 30)
                                }

                                Button("قبل العصر") {
                                    model.simulate(13, 36)
                                }

                                Button("قبل المغرب") {
                                    model.simulate(17, 2)
                                }

                                Button("قبل العشاء") {
                                    model.simulate(18, 31)
                                }

                                Button("بعد العشاء") {
                                    model.simulate(21, 0)
                                }
                            }

                            // Transition Testing

                            Button("الانتقال إلى العصر") {

                                model.simulate(
                                    14, 30,
                                    advance: 30
                                )
                            }

                            // Midnight Testing

                            Button("منتصف الليل") {

                                model.simulate(
                                    23, 57,
                                    advance: 4
                                )
                            }
                        }
                        #endif

                    Spacer()

                    // MARK: - Settings or Demo Clock

                    #if DEBUG

                    if model.timeline != nil {
                        demoClock
                    } else {
                        settings
                    }

                    #else

                    settings

                    #endif
                }

                // MARK: - Hijri Date

                Text(model.dateText)
                    .font(
                        .custom(
                            "GeezaPro",
                            size: 14
                        )
                    )
                    .foregroundStyle(
                        .white.opacity(0.88)
                    )
            }

            // MARK: - Prayer Section

            VStack(
                alignment: .leading,
                spacing: compact ? 6 : 10
            ) {

                // Demo Timeline

                #if DEBUG

                if let timeline = model.timeline {

                    playbackControls(
                        duration: timeline.duration
                    )
                }

                #endif

                // Section Title

                Text(model.tab.title)
                    .font(
                        .custom(
                            "GeezaPro-Bold",
                            size: 20
                        )
                    )
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.top, compact ? 6 : 16)
        .padding(.bottom, compact ? 10 : 18)

        // The header doesn't scroll, so its text stops growing here
        // to leave room for the prayer cards.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    // MARK: - Settings Icon

    private var settingsIcon: some View {

        Image(systemName: "gearshape")
            .font(
                .system(
                    size: 22,
                    weight: .regular
                )
            )
            .foregroundStyle(.white)
            .frame(width: 46, height: 46)
            .background(
                .black.opacity(0.17),
                in: Circle()
            )
            .overlay(
                Circle()
                    .strokeBorder(
                        .white.opacity(0.35)
                    )
            )
    }

    // MARK: - Settings Button

    @ViewBuilder
    private var settings: some View {

        if let onSettings {

            Button(action: onSettings) {
                settingsIcon
            }
            .buttonStyle(.plain)
            .accessibilityLabel("الإعدادات")
            .accessibilityShowsLargeContentViewer {

                Label(
                    "الإعدادات",
                    systemImage: "gearshape"
                )
            }

        } else {

            settingsIcon
                .accessibilityHidden(true)
        }
    }

    // MARK: - Demo Mode

    #if DEBUG

    private var gold: Color {

        Color(
            red: 1,
            green: 0.85,
            blue: 0.52
        )
    }

    // MARK: - Demo Clock

    private var demoClock: some View {

        HStack(spacing: 10) {

            VStack(
                alignment: .trailing,
                spacing: 2
            ) {

                Text("عرض تجريبي")
                    .font(.caption)
                    .opacity(0.9)

                Text(model.previewTime)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(gold)
                    .accessibilityIdentifier("demo.time")
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)

            // Close Demo

            Button {

                model.simulate()

            } label: {

                Image(systemName: "xmark")
                    .font(
                        .system(
                            size: 16,
                            weight: .semibold
                        )
                    )
                    .frame(width: 44, height: 44)
                    .background(
                        .black.opacity(0.2),
                        in: Circle()
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                .white.opacity(0.35)
                            )
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                "إنهاء العرض والعودة إلى وقت الجهاز"
            )
            .accessibilityIdentifier("demo.close")
        }
    }

    // MARK: - Playback Controls

    private func playbackControls(
        duration: TimeInterval
    ) -> some View {

        HStack(spacing: 0) {

            // MARK: - Previous Prayer

            Button {

                model.skip(forward: false)

            } label: {

                Image(systemName: "backward.end.fill")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("المحطة السابقة")
            .accessibilityIdentifier("demo.previous")

            // MARK: - Play and Pause

            Button {

                model.togglePlayback()

            } label: {

                Image(
                    systemName: model.isPlaying
                        ? "pause.fill"
                        : "play.fill"
                )
                .foregroundStyle(.black.opacity(0.8))
                .frame(width: 34, height: 34)
                .background(gold, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(
                model.isPlaying
                    ? "إيقاف مؤقت"
                    : "تشغيل العرض"
            )
            .accessibilityIdentifier("demo.play")

            // MARK: - Next Prayer

            Button {

                model.skip(forward: true)

            } label: {

                Image(systemName: "forward.end.fill")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("المحطة التالية")
            .accessibilityIdentifier("demo.next")

            // MARK: - Interactive Time Slider

            Slider(
                value: Binding(

                    get: {
                        model.position
                    },

                    set: {
                        model.seek(
                            to: ($0 / 60).rounded() * 60
                        )
                    }
                ),

                in: 0...duration,

                onEditingChanged: { editing in

                    if editing && model.isPlaying {
                        model.togglePlayback()
                    }
                }
            )
            .tint(gold)
            .padding(.trailing, 14)
            .accessibilityLabel("وقت العرض")
            .accessibilityValue(
                Text(model.previewTime)
            )
            .accessibilityIdentifier("demo.timeline")
        }
        .buttonStyle(.plain)
        .font(
            .system(
                size: 15,
                weight: .semibold
            )
        )
        .padding(.vertical, 2)
        .background(
            .black.opacity(0.26),
            in: Capsule()
        )
        .overlay(
            Capsule()
                .strokeBorder(.white.opacity(0.22))
        )
        .environment(
            \.layoutDirection,
            .leftToRight
        )
    }

    #endif
}
