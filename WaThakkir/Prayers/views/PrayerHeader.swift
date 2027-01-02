import SwiftUI
import CoreText

// MARK: - Prayer Header

@MainActor
struct PrayerHeader: View {

    let model: PrayerViewModel
    let compact: Bool
    let onSettings: (() -> Void)?

    private let language = DemoLanguage.shared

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

    // MARK: - Display Date

    private var displayDate: String {

        guard language.isEnglish else {
            return model.dateText
        }

        let day = model.tab == .today
            ? model.schedule.start
            : model.schedule.previousStart

        let zone = model.schedule.calendar.timeZone

        switch model.calendarType.resolved {

        case .gregorian:

            let formatter = DateFormatter()

            formatter.locale = Locale(
                identifier: "en_US"
            )

            formatter.calendar = Calendar(
                identifier: .gregorian
            )

            formatter.timeZone = zone

            formatter.dateFormat = "EEEE, d MMMM yyyy"

            return formatter.string(from: day)

        case .hijri:

            return englishHijriDate(
                model.dateText
            )

        case .system:

            return model.dateText
        }
    }

    // MARK: - English Hijri Date

    private func englishHijriDate(
        _ value: String
    ) -> String {

        var result = language.digits(value)

        let translations: [(String, String)] = [

            // Weekdays

            ("الأحد", "Sunday"),
            ("الاثنين", "Monday"),
            ("الإثنين", "Monday"),
            ("الثلاثاء", "Tuesday"),
            ("الأربعاء", "Wednesday"),
            ("الخميس", "Thursday"),
            ("الجمعة", "Friday"),
            ("السبت", "Saturday"),

            // Hijri Months

            ("محرم", "Muharram"),
            ("صفر", "Safar"),

            ("ربيع الأول", "Rabi Al-Awwal"),
            ("ربيع الآخر", "Rabi Al-Thani"),
            ("ربيع الثاني", "Rabi Al-Thani"),

            ("جمادى الأولى", "Jumada Al-Awwal"),
            ("جمادى الآخرة", "Jumada Al-Thani"),
            ("جمادى الثانية", "Jumada Al-Thani"),

            ("رجب", "Rajab"),
            ("شعبان", "Sha'ban"),
            ("رمضان", "Ramadan"),
            ("شوال", "Shawwal"),

            ("ذو القعدة", "Dhul Qi'dah"),
            ("ذي القعدة", "Dhul Qi'dah"),

            ("ذو الحجة", "Dhul Hijjah"),
            ("ذي الحجة", "Dhul Hijjah"),

            ("،", ",")
        ]

        for (arabic, english) in translations {

            result = result.replacingOccurrences(
                of: arabic,
                with: english
            )
        }

        return result
    }

    // MARK: - Section Title

    private var sectionTitle: String {

        if language.isEnglish {

            return model.tab == .today
                ? "Today's Prayers"
                : "Yesterday's Prayers"
        }

        return model.tab.title
    }

    // MARK: - Header Layout

    var body: some View {

        VStack(
            alignment: .leading,
            spacing: compact ? 16 : 28
        ) {

            // MARK: Main Header

            VStack(
                alignment: .leading,
                spacing: 6
            ) {

                HStack(alignment: .center) {

                    // MARK: Permanent Arabic App Title

                    Text(verbatim: "وَذَكِّرۡ")
                    .speaks("وَذَكِّرۡ")
                        .font(Self.titleFont)
                        .fixedSize()
                        .frame(height: 46)
                        .contentShape(Rectangle())
                        .accessibilityLabel("وذكر")

                        #if DEBUG

                        .contextMenu {

                            demoMenu
                        }

                        #endif

                    Spacer()

                    // MARK: Settings or Demo Clock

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

                // MARK: Calendar Date

                Text(verbatim: displayDate)
                .speaks(displayDate)
                    .font(
                        language.isEnglish
                        ? .system(size: 14)
                        : .custom(
                            "GeezaPro",
                            size: 14
                        )
                    )
                    .foregroundStyle(
                        .white.opacity(0.88)
                    )
                    .environment(
                        \.layoutDirection,
                        language.layoutDirection
                    )
            }

            // Preserve the original header placement
            // in both Arabic and English.

            .environment(
                \.layoutDirection,
                .rightToLeft
            )

            // MARK: Prayer Section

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

                Text(verbatim: sectionTitle)
                .speaks(sectionTitle)
                    .font(
                        language.isEnglish
                        ? .system(
                            size: 20,
                            weight: .bold
                        )
                        : .custom(
                            "GeezaPro-Bold",
                            size: 20
                        )
                    )
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(
                maxWidth: .infinity,
                alignment: .leading
            )
            .environment(
                \.layoutDirection,
                language.layoutDirection
            )
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.top, compact ? 6 : 16)
        .padding(.bottom, compact ? 10 : 18)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .demoLanguageEnvironment(language)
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

            Button(action: {
                PhoneVoice.play(PhoneVoice.line("الإعدادات") + PhoneVoice.line(language.text(
                        "الإعدادات",
                        "Settings"
                    )))
onSettings()
}) {

                settingsIcon
            }
            .buttonStyle(.plain)
            .tutorialTarget(.settings)
            .accessibilityLabel(
                Text(
                    verbatim: language.text(
                        "الإعدادات",
                        "Settings"
                    )
                )
            )
            .accessibilityShowsLargeContentViewer {

                Label(
                    language.text(
                        "الإعدادات",
                        "Settings"
                    ),
                    systemImage: "gearshape"
                )
            }

        } else {

            settingsIcon
                .accessibilityHidden(true)
        }
    }

    // MARK: - Debug Demo

    #if DEBUG

    private var gold: Color {

        Color(
            red: 1,
            green: 0.85,
            blue: 0.52
        )
    }

    // MARK: - Demo Menu

    @ViewBuilder
    private var demoMenu: some View {

        // Language Selection

        Button {
            PhoneVoice.play(PhoneVoice.line(language.switchTitle))


            language.toggle()

        } label: {

            Label(
                language.switchTitle,
                systemImage: "globe"
            )
        }

        Divider()

        // Interactive Timeline

        Button {
            PhoneVoice.play(PhoneVoice.line(language.text(
                    "عرض اليوم",
                    "Play Through Today"
                )))


            model.openTimeline()

        } label: {

            Label(
                language.text(
                    "عرض اليوم",
                    "Play Through Today"
                ),
                systemImage: "play.rectangle"
            )
        }

        // Return to Device Time

        Button {
            PhoneVoice.play(PhoneVoice.line(language.text(
                    "وقت الجهاز",
                    "Device Time"
                )))


            model.simulate()

        } label: {

            Label(
                language.text(
                    "وقت الجهاز",
                    "Device Time"
                ),
                systemImage: "clock"
            )
        }

        // Prayer Time Presets

        Menu {

            Button {
                PhoneVoice.play(PhoneVoice.line(language.text(
                        "قبل الفجر",
                        "Before Fajr"
                    )))


                model.simulate(4, 58)

            } label: {

                Text(
                    verbatim: language.text(
                        "قبل الفجر",
                        "Before Fajr"
                    )
                )
            }

            Button {
                PhoneVoice.play(PhoneVoice.line(language.text(
                        "قبل الظهر",
                        "Before Dhuhr"
                    )))


                model.simulate(11, 30)

            } label: {

                Text(
                    verbatim: language.text(
                        "قبل الظهر",
                        "Before Dhuhr"
                    )
                )
            }

            Button {
                PhoneVoice.play(PhoneVoice.line(language.text(
                        "قبل العصر",
                        "Before Asr"
                    )))


                model.simulate(13, 36)

            } label: {

                Text(
                    verbatim: language.text(
                        "قبل العصر",
                        "Before Asr"
                    )
                )
            }

            Button {
                PhoneVoice.play(PhoneVoice.line(language.text(
                        "قبل المغرب",
                        "Before Maghrib"
                    )))


                model.simulate(17, 2)

            } label: {

                Text(
                    verbatim: language.text(
                        "قبل المغرب",
                        "Before Maghrib"
                    )
                )
            }

            Button {
                PhoneVoice.play(PhoneVoice.line(language.text(
                        "قبل العشاء",
                        "Before Isha"
                    )))


                model.simulate(18, 31)

            } label: {

                Text(
                    verbatim: language.text(
                        "قبل العشاء",
                        "Before Isha"
                    )
                )
            }

            Button {
                PhoneVoice.play(PhoneVoice.line(language.text(
                        "بعد العشاء",
                        "After Isha"
                    )))


                model.simulate(21, 0)

            } label: {

                Text(
                    verbatim: language.text(
                        "بعد العشاء",
                        "After Isha"
                    )
                )
            }

        } label: {

            Label(
                language.text(
                    "أوقات الصلاة",
                    "Prayer Times"
                ),
                systemImage: "clock"
            )
        }

        Divider()

        // Transition Testing

        Button {
            PhoneVoice.play(PhoneVoice.line(language.text(
                    "الانتقال إلى العصر",
                    "Transition to Asr"
                )))


            model.simulate(
                14, 30,
                advance: 30
            )

        } label: {

            Label(
                language.text(
                    "الانتقال إلى العصر",
                    "Transition to Asr"
                ),
                systemImage: "sun.max"
            )
        }

        // Midnight Testing

        Button {
            PhoneVoice.play(PhoneVoice.line(language.text(
                    "منتصف الليل",
                    "Midnight"
                )))


            model.simulate(
                23, 57,
                advance: 4
            )

        } label: {

            Label(
                language.text(
                    "منتصف الليل",
                    "Midnight"
                ),
                systemImage: "moon.stars"
            )
        }
    }

    // MARK: - Demo Clock

    private var demoClock: some View {

        HStack(spacing: 10) {

            VStack(
                alignment: .trailing,
                spacing: 2
            ) {

                Text(
                    verbatim: language.text(
                        "عرض تجريبي",
                        "Demo Mode"
                    )
                )
                .speaks(language.text(
                        "عرض تجريبي",
                        "Demo Mode"
                    ))
                .font(.caption)
                .opacity(0.9)

                Text(
                    verbatim: language.prayerTime(
                        model.previewTime
                    )
                )
                .speaks(language.prayerTime(
                        model.previewTime
                    ))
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
                Text(
                    verbatim: language.text(
                        "إنهاء العرض والعودة إلى وقت الجهاز",
                        "End demo and return to device time"
                    )
                )
            )
            .accessibilityIdentifier("demo.close")
        }
    }

    // MARK: - Playback Controls

    private func playbackControls(
        duration: TimeInterval
    ) -> some View {

        HStack(spacing: 0) {

            // Previous Prayer

            Button {

                model.skip(forward: false)

            } label: {

                Image(systemName: "backward.end.fill")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(
                Text(
                    verbatim: language.text(
                        "المحطة السابقة",
                        "Previous prayer"
                    )
                )
            )
            .accessibilityIdentifier("demo.previous")

            // Play and Pause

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
                Text(
                    verbatim: model.isPlaying
                        ? language.text(
                            "إيقاف مؤقت",
                            "Pause"
                        )
                        : language.text(
                            "تشغيل العرض",
                            "Play demo"
                        )
                )
            )
            .accessibilityIdentifier("demo.play")

            // Next Prayer

            Button {

                model.skip(forward: true)

            } label: {

                Image(systemName: "forward.end.fill")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(
                Text(
                    verbatim: language.text(
                        "المحطة التالية",
                        "Next prayer"
                    )
                )
            )
            .accessibilityIdentifier("demo.next")

            // Interactive Timeline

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
            .accessibilityLabel(
                Text(
                    verbatim: language.text(
                        "وقت العرض",
                        "Demo time"
                    )
                )
            )
            .accessibilityValue(
                Text(
                    verbatim: language.prayerTime(
                        model.previewTime
                    )
                )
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
