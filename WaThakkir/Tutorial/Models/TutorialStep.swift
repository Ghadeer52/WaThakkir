import Foundation

// MARK: - Tutorial Step

enum TutorialStep: String, CaseIterable, Identifiable {

    // MARK: - Home Screen

    case prayerConfirmation
    case prayerRemoval
    case prayerCountdown
    case yesterday
    case watchIndicator
    case settings

    // MARK: - Settings

    case automaticLocation
    case manualLocation
    case refreshLocation
    case prayerPosture
    case calendarType
    case reminders
    case watchConnection
    case saveSettings

    var id: String {

        rawValue
    }

    // MARK: - Default Instructions

    @MainActor
    var message: String {

        let language = DemoLanguage.shared

        switch self {

        // MARK: Prayer Confirmation

        case .prayerConfirmation:

            return language.text(
                "صلّيت؟ اضغط هنا لتسجيل صلاتك",
                "Finished praying? Tap here to record it."
            )

        // MARK: Prayer Removal

        case .prayerRemoval:

            return language.text(
                "سجّلت بالغلط؟ اضغط هنا للتراجع",
                "Recorded it by mistake? Tap here to undo."
            )

        // MARK: Prayer Countdown

        case .prayerCountdown:

            return language.text(
                "هنا تشوف كم باقي على الصلاة القادمة",
                "Here's how long until your next prayer."
            )

        // MARK: Yesterday

        case .yesterday:

            return language.text(
                "اسحب لليمين لعرض صلوات أمس",
                "Swipe right to see yesterday's prayers."
            )

        // MARK: Watch Indicator

        case .watchIndicator:

            return language.text(
                "إذا ظهرت هذه العلامة، اضغط هنا للتحقق من ساعتك",
                "If this icon appears, tap here to check your watch."
            )

        // MARK: Settings

        case .settings:

            return language.text(
                "اضغط هنا لاستكشاف الإعدادات",
                "Tap here to explore Settings."
            )

        // MARK: Automatic Location

        case .automaticLocation:

            return language.text(
                "من هنا تقدر تفعّل تحديد موقعك تلقائياً",
                "Turn this on to detect your location."
            )

        // MARK: Manual Location

        case .manualLocation:

            return language.text(
                "اضغط هنا لاختيار مدينتك",
                "Tap here to choose your city."
            )

        // MARK: Refresh Location

        case .refreshLocation:

            return language.text(
                "انتقلت لمدينة ثانية؟ حدّث موقعك من هنا",
                "Moved to another city? Update your location here."
            )

        // MARK: Prayer Posture

        case .prayerPosture:

            return language.text(
                "اختر طريقة صلاتك، واقف أو جالس",
                "Choose whether you pray standing or sitting."
            )

        // MARK: Calendar Type

        case .calendarType:

            return language.text(
                "اختر التاريخ الهجري أو الميلادي أو حسب إعدادات جهازك",
                "Choose Hijri, Gregorian, or your device's calendar."
            )

        // MARK: Reminders

        case .reminders:

            return language.text(
                "حدّد متى نذكّرك بعد الأذان",
                "Choose how soon to be reminded after the Adhan."
            )

        // MARK: Watch Connection

        case .watchConnection:

            return language.text(
                "من هنا تقدر تتحقق من اتصال ساعتك",
                "Check your Apple Watch connection here."
            )

        // MARK: Save Settings

        case .saveSettings:

            return language.text(
                "اضغط هنا لحفظ تغييراتك",
                "Tap here to save your changes."
            )
        }
    }

    // MARK: - Interactive Instructions

    @MainActor
    func interactiveMessage(
        practice: TutorialPractice?,
        useAutoLocation: Bool = false
    ) -> String {

        let language = DemoLanguage.shared

        switch self {

        // MARK: Successful Practice Confirmation

        case .prayerConfirmation:

            if practice?.didConfirm == true {

                return language.text(
                    "أحسنت! كذا تسجّل صلاتك",
                    "Well done! That's how you record a prayer."
                )
            }

            return message

        // MARK: Successful Practice Removal

        case .prayerRemoval:

            if practice?.didRemove == true {

                return language.text(
                    "تم التراجع عن التسجيل",
                    "The prayer record has been removed."
                )
            }

            return message

        // MARK: Yesterday Navigation

        case .yesterday:

            if practice?.returnedToToday == true {

                return language.text(
                    "ممتاز! رجعت لصلوات اليوم",
                    "Great! You're back to today's prayers."
                )
            }

            if practice?.visitedYesterday == true {

                return language.text(
                    "اسحب لليسار للعودة لليوم",
                    "Swipe left to return to today."
                )
            }

            return message

        // MARK: Location Explanation

        case .automaticLocation:

            if useAutoLocation {

                return language.text(
                    "لاختيار مدينتك يدوياً، أوقف هذا الخيار",
                    "Turn this off to choose your city manually."
                )
            }

            return language.text(
                "فعّل هذا الخيار لتحديد مدينتك تلقائياً",
                "Turn this on to detect your city automatically."
            )

        default:

            return message
        }
    }

    // MARK: - Practice Interaction Type

    var supportsPractice: Bool {

        switch self {

        case .prayerConfirmation,
             .prayerRemoval,
             .yesterday:

            return true

        default:

            return false
        }
    }

    // MARK: - Practice Completion

    @MainActor
    func practiceCompleted(
        practice: TutorialPractice?
    ) -> Bool {

        guard let practice else {
            return false
        }

        switch self {

        case .prayerConfirmation:

            return practice.didConfirm

        case .prayerRemoval:

            return practice.didRemove

        case .yesterday:

            return practice.returnedToToday

        default:

            return false
        }
    }

    // MARK: - Home Tutorial Sequence

    static let homeSteps: [TutorialStep] = [

        .prayerConfirmation,

        .prayerRemoval,

        .prayerCountdown,

        .yesterday,

        .watchIndicator,

        .settings
    ]

    // MARK: - Settings Tutorial Sequence

    static func settingsSteps(
        useAutoLocation: Bool
    ) -> [TutorialStep] {

        [

            .automaticLocation,

            useAutoLocation
                ? .refreshLocation
                : .manualLocation,

            .prayerPosture,

            .calendarType,

            .reminders,

            .watchConnection,

            .saveSettings
        ]
    }
}
