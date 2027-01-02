import Foundation
import Observation

// MARK: - Prayer View Model

@MainActor
@Observable
final class PrayerViewModel {

    // MARK: - Screen State

    var tab = PrayerTab.today
    var pendingRemoval: PrayerEntry?

    private(set) var clockID = 0
    private(set) var now: Date
    private(set) var schedule: PrayerSchedule

    // MARK: - Timing Configuration

    private let blendWindow: TimeInterval = 30 * 60
    private let prayerWindow: TimeInterval = 15 * 60

    // MARK: - Properties

    private let times: (Date) -> [Double]
    private let defaults: UserDefaults?

    private var log: PrayerLog

    private var demo: (
        date: Date,
        started: Date,
        duration: Double
    )?

    // MARK: - Calendar Preference

    private(set) var calendarType: PrayerCalendarType

    // MARK: - Prayer Schedule Service

    private let service = PrayerScheduleService()

    private(set) var city: PrayerCity? {

        didSet {

            PhoneSync.shared.cityChanged(city)
        }
    }

    private(set) var loading = false
    private(set) var loadError: String?

    private var days: [Date: PrayerAPIResponse] = [:]

    @ObservationIgnored
    private var request: Task<Void, Never>?

    @ObservationIgnored
    private var retryAt = Date.distantPast

    // MARK: - Saudi Calendar

    private var saudi: Calendar {

        var calendar = Calendar(identifier: .gregorian)

        calendar.timeZone =
            TimeZone(identifier: "Asia/Riyadh")
            ?? TimeZone(secondsFromGMT: 10800)!

        return calendar
    }

    // MARK: - Initialization

    init(
        now: Date = .now,
        zone: TimeZone = TimeZone(
            identifier: "Asia/Riyadh"
        )!,
        defaults: UserDefaults? = .standard,
        times: @escaping (Date) -> [Double]
    ) {

        self.times = times
        self.defaults = defaults
        self.now = now

        log = PrayerLog(defaults: defaults)

        let savedCalendar = defaults?.string(
            forKey: SettingsKeys.calendarType
        ) ?? ""

        calendarType = PrayerCalendarType(
            rawValue: savedCalendar
        ) ?? .defaultType

        schedule = PrayerSchedule(
            date: now,
            zone: zone,
            times: { _ in [] }
        )

        // MARK: - Prayer Log Updates

        _ = NotificationCenter.default.addObserver(
            forName: .prayerLogChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in

            MainActor.assumeIsolated {

                self?.reloadLog()
            }
        }

        // MARK: - Settings Updates

        _ = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in

            MainActor.assumeIsolated {

                self?.reloadCalendarPreference()
            }
        }

        // MARK: - Device Calendar Changes

        _ = NotificationCenter.default.addObserver(
            forName: NSLocale.currentLocaleDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in

            MainActor.assumeIsolated {

                self?.reloadCalendarPreference()
                self?.resync()
            }
        }
    }

    // MARK: - Reload Calendar Preference

    private func reloadCalendarPreference() {

        let saved = defaults?.string(
            forKey: SettingsKeys.calendarType
        ) ?? ""

        let preference = PrayerCalendarType(
            rawValue: saved
        ) ?? .defaultType

        if preference != calendarType {

            calendarType = preference
        }
    }

    // MARK: - Watch and Notification Updates

    func reloadLog() {

        guard !isDemo else { return }

        log = PrayerLog(defaults: defaults)
    }

    // MARK: - Demo Status

    var isDemo: Bool {

        #if DEBUG

        return timeline != nil || demo != nil

        #else

        return false

        #endif
    }

    // MARK: - Today's API Prayer Times

    var todayTimes: APIPrayerTimes? {

        guard !isDemo else { return nil }

        return days[schedule.start]?.prayerTimes
    }

    // MARK: - City Selection

    func selectCity(_ selected: PrayerCity?) {

        let changed = city?.id != selected?.id

        if !changed,
           !isDemo,
           !schedule.today.isEmpty,
           saudi.isDate(now, inSameDayAs: .now) {

            return
        }

        request?.cancel()
        request = nil

        loading = false
        loadError = nil
        retryAt = .distantPast

        if changed {

            days.removeAll()
            tab = .today
            pendingRemoval = nil
        }

        city = selected

        guard !isDemo else { return }

        now = .now

        rebuild()

        if city != nil {

            refresh()
        }

        resync()
    }

    // MARK: - Load and Refresh Prayer Times

    func refresh() {

        guard let city,
              !isDemo,
              !loading
        else {
            return
        }

        let calendar = saudi

        let start = calendar.startOfDay(
            for: now
        )

        loading = true
        loadError = nil

        request = Task { [weak self, service] in

            var missing = false
            var loadedDates: [Date] = []

            // MARK: - Load Saved Prayer Times

            for offset in [0, -1, 1] {

                guard !Task.isCancelled,

                      let day = calendar.date(
                        byAdding: .day,
                        value: offset,
                        to: start
                      )

                else {
                    return
                }

                do {

                    let response = try await service.prayerTimes(
                        for: day,
                        city: city
                    )

                    guard !Task.isCancelled,
                          let self,
                          self.city?.id == city.id
                    else {
                        return
                    }

                    self.days[day] = response

                    loadedDates.append(day)

                    if !self.isDemo {

                        self.rebuild()

                        // Restart clock as soon as today's
                        // prayer times become available.

                        if offset == 0 {

                            self.resync()
                        }
                    }

                } catch {

                    guard !Task.isCancelled else {
                        return
                    }

                    missing = true

                    if offset == 0 {

                        self?.loadError =
                            String(localized: "تعذر تحميل مواقيت اليوم")

                        break
                    }
                }
            }

            guard !Task.isCancelled,
                  let self,
                  self.city?.id == city.id
            else {
                return
            }

            self.loading = false

            self.retryAt = Date.now.addingTimeInterval(
                missing ? 900 : 3600
            )

            // MARK: - Background API Refresh

            for day in loadedDates {

                guard !Task.isCancelled,
                      self.city?.id == city.id
                else {
                    return
                }

                do {

                    let updated = try await service.prayerTimes(
                        for: day,
                        city: city,
                        waitForRefresh: true
                    )

                    guard !Task.isCancelled,
                          self.city?.id == city.id
                    else {
                        return
                    }

                    self.days[day] = updated

                } catch {

                    continue
                }
            }

            guard !Task.isCancelled,
                  self.city?.id == city.id
            else {
                return
            }

            if !self.isDemo {

                self.rebuild()

                self.resync()
            }

            if !missing {

                await service.prepareNextYearIfNeeded(
                    city: city,
                    date: start
                )
            }
        }
    }

    // MARK: - Build Prayer Schedule

    private func rebuild() {

        let calendar = saudi

        schedule = PrayerSchedule(
            date: now,
            zone: calendar.timeZone
        ) { day in

            guard let prayerTimes =
                    days[day]?.prayerTimes
            else {
                return []
            }

            let values = [

                prayerTimes.fajr,
                prayerTimes.dhuhr,
                prayerTimes.asr,
                prayerTimes.maghrib,
                prayerTimes.isha
            ]

            let minutes = values.compactMap {

                PrayerScheduleService.minutes(
                    from: $0
                )
            }

            return minutes.count == 5
                ? minutes
                : []
        }
    }

    // MARK: - Next Prayer

    var next: PrayerEntry? {

        schedule.today.first {

            $0.time > now
        }
    }

    // MARK: - Current Prayer Window

    var activePrayer: PrayerEntry? {

        guard let entry = schedule.today.last(
            where: {
                $0.time <= now
            }
        ) else {
            return nil
        }

        let elapsed = now.timeIntervalSince(
            entry.time
        )

        guard elapsed >= 0,
              elapsed < prayerWindow
        else {
            return nil
        }

        return entry
    }

    // MARK: - Expanded Card

    var expandedPrayerID: String? {

        activePrayer?.id ?? next?.id
    }

    func isPrayerTime(
        _ entry: PrayerEntry
    ) -> Bool {

        guard tab == .today else {
            return false
        }

        return activePrayer?.id == entry.id
    }

    // MARK: - Prayer State

    func state(
        _ entry: PrayerEntry
    ) -> PrayerState {

        if entry.time <= now {

            return log.contains(entry)
                ? .confirmed
                : .unconfirmed
        }

        guard activePrayer == nil else {

            return .future
        }

        guard entry.id == next?.id else {

            return .future
        }

        let remaining = entry.time.timeIntervalSince(
            now
        )

        return .upcoming(
            countdown(remaining)
        )
    }

    // MARK: - Prayer Confirmation

    func tap(
        _ entry: PrayerEntry
    ) {

        switch state(entry) {

        case .unconfirmed:

            log.confirm(
                entry,
                at: now
            )

            if !isDemo {

                PhoneSync.shared.prayedOnPhone(entry)
            }

        case .confirmed:

            pendingRemoval = entry

        case .future, .upcoming:

            break
        }
    }

    // MARK: - Remove Confirmation

    func remove(
        _ entry: PrayerEntry
    ) {

        log.remove(entry)

        if !isDemo {

            PhoneSync.shared.removedOnPhone(entry)
        }

        pendingRemoval = nil
    }

    // MARK: - Background Transition

    var sky: (
        from: Prayer,
        to: Prayer,
        amount: Double
    ) {

        let current = schedule.today.last {

            $0.time <= now

        } ?? schedule.yesterday.last

        guard let current else {

            guard let next else {

                return (.isha, .isha, 0)
            }

            let t = max(
                0,
                min(
                    1,
                    1 - next.time.timeIntervalSince(now)
                    / blendWindow
                )
            )

            return (
                .isha,
                next.prayer,
                t * t * (3 - 2 * t)
            )
        }

        guard let upcoming =
                next ?? schedule.tomorrow.first
        else {

            return (
                current.prayer,
                current.prayer,
                0
            )
        }

        let duration = min(
            blendWindow,
            upcoming.time.timeIntervalSince(
                current.time
            )
        )

        guard duration > 0 else {

            return (
                current.prayer,
                current.prayer,
                0
            )
        }

        let t = max(
            0,
            min(
                1,
                1 - upcoming.time.timeIntervalSince(now)
                / duration
            )
        )

        return (
            current.prayer,
            upcoming.prayer,
            t * t * (3 - 2 * t)
        )
    }

    // MARK: - Current Minute

    var minuteOfDay: Double {

        let calendar = schedule.calendar

        let hour = calendar.component(
            .hour,
            from: now
        )

        let minute = calendar.component(
            .minute,
            from: now
        )

        let second = calendar.component(
            .second,
            from: now
        )

        return Double(hour * 60 + minute)
            + Double(second) / 60
    }

    // MARK: - Clock Synchronization

    func resync() {

        clockID += 1
    }

    // MARK: - Live Clock

    func runClock() async {

        reloadCalendarPreference()

        while !Task.isCancelled {

            #if DEBUG

            if timeline != nil {

                guard isPlaying else {
                    return
                }

                do {

                    try await Task.sleep(
                        for: .milliseconds(50)
                    )

                } catch {

                    return
                }

                guard !Task.isCancelled else {
                    return
                }

                advanceTimeline()

                continue
            }

            #endif

            let wall = Date.now

            if let demo {

                let elapsed = min(
                    demo.duration,
                    max(
                        0,
                        wall.timeIntervalSince(
                            demo.started
                        )
                    )
                )

                update(
                    demo.date.addingTimeInterval(
                        elapsed * 60
                    ),
                    zone: schedule.calendar.timeZone
                )

                if elapsed >= demo.duration {

                    return
                }

            } else {

                update(
                    wall,
                    zone: saudi.timeZone
                )
            }

            // MARK: - Accurate Clock Updates

            let seconds =
                Date.now.timeIntervalSinceReferenceDate

            let target = next ?? schedule.tomorrow.first

            let remaining =
                target?.time.timeIntervalSince(now)
                ?? .infinity

            let needsSeconds =
                next != nil &&
                activePrayer == nil &&
                remaining.rounded(.up) >= 3600

            let blending =
                remaining <= blendWindow

            let waitingForSchedule =
                city != nil &&
                schedule.today.isEmpty &&
                loading

            let interval: TimeInterval =
                needsSeconds ||
                blending ||
                waitingForSchedule
                ? 1
                : 60

            let boundary = interval
                - seconds.truncatingRemainder(
                    dividingBy: interval
                )

            let wait: TimeInterval =
                demo == nil
                ? max(0.01, boundary)
                : 0.1

            do {

                try await Task.sleep(
                    for: .seconds(wait)
                )

            } catch {

                return
            }
        }
    }

    // MARK: - Date and Time Updates

    func update(
        _ date: Date,
        zone: TimeZone = .current
    ) {

        let changed = !schedule.calendar.isDate(
            date,
            inSameDayAs: now
        )

        now = date

        if changed {

            tab = .today

            pendingRemoval = nil
        }

        if isDemo {

            if changed ||
                zone != schedule.calendar.timeZone {

                schedule = PrayerSchedule(
                    date: date,
                    zone: zone,
                    times: times
                )
            }

        } else if changed {

            request?.cancel()

            loading = false

            rebuild()

            refresh()

        } else if date >= retryAt && city != nil {

            refresh()
        }
    }

    // MARK: - Demo Mode

    #if DEBUG

    struct Timeline {

        let start: Date
        let zone: TimeZone
        let duration: TimeInterval
        let stops: [TimeInterval]
    }

    private(set) var timeline: Timeline?

    private(set) var isPlaying = false

    var position: TimeInterval {

        guard let timeline else {
            return 0
        }

        return now.timeIntervalSince(
            timeline.start
        )
    }

    var previewTime: String {

        formattedTime(now)
    }

    // MARK: - Open Interactive Timeline

    func openTimeline() {

        guard timeline == nil else {
            return
        }

        let calendar = schedule.calendar

        schedule = PrayerSchedule(
            date: now,
            zone: calendar.timeZone,
            times: times
        )

        guard let day = calendar.dateInterval(
            of: .day,
            for: now
        ) else {
            return
        }

        let prayers = schedule.today.map {

            $0.time.timeIntervalSince(
                day.start
            )
        }

        let transitions = prayers.map {

            max(0, $0 - blendWindow)
        }

        let prayerEnds = prayers.map {

            min(
                day.duration,
                $0 + prayerWindow
            )
        }

        let stops = Array(
            Set(
                transitions + prayers + prayerEnds
            )
        ).sorted()

        timeline = Timeline(
            start: day.start,
            zone: calendar.timeZone,
            duration: day.duration,
            stops: stops
        )

        demo = nil

        log = PrayerLog(defaults: nil)

        seek(to: stops.first ?? 0)

        resync()
    }

    // MARK: - Drag Timeline

    func seek(
        to seconds: TimeInterval
    ) {

        guard let timeline,
              seconds.isFinite
        else {
            return
        }

        isPlaying = false

        tab = .today

        pendingRemoval = nil

        let target = max(
            0,
            min(
                timeline.duration,
                seconds
            )
        )

        update(
            timeline.start.addingTimeInterval(
                target
            ),
            zone: timeline.zone
        )
    }

    // MARK: - Skip Forward and Backward

    func skip(
        forward: Bool
    ) {

        guard let timeline else {
            return
        }

        let current = position

        if forward {

            seek(
                to: timeline.stops.first {

                    $0 > current

                } ?? timeline.duration
            )

        } else {

            seek(
                to: timeline.stops.last {

                    $0 < current

                } ?? 0
            )
        }
    }

    // MARK: - Play and Pause

    func togglePlayback() {

        guard let timeline else {
            return
        }

        if position >= timeline.duration {

            seek(
                to: timeline.stops.first ?? 0
            )
        }

        tab = .today

        isPlaying.toggle()

        resync()
    }

    // MARK: - Automatic Playback

    func advanceTimeline() {

        guard let timeline,
              isPlaying
        else {
            return
        }

        guard tab == .today,
              pendingRemoval == nil
        else {

            isPlaying = false

            return
        }

        let remaining =
            next?.time.timeIntervalSince(now)
            ?? .infinity

        let step: TimeInterval

        if let active = activePrayer {

            let end = active.time.addingTimeInterval(
                prayerWindow
            )

            step = min(
                15,
                end.timeIntervalSince(now)
            )

        } else if remaining <= blendWindow {

            step = min(30, remaining)

        } else {

            step = min(
                180,
                remaining - blendWindow
            )
        }

        let target = min(
            timeline.duration,
            position + step
        )

        update(
            timeline.start.addingTimeInterval(
                target
            ),
            zone: timeline.zone
        )

        if target >= timeline.duration {

            isPlaying = false
        }
    }

    // MARK: - Preset Testing Times

    func simulate(
        _ hour: Int? = nil,
        _ minute: Int = 0,
        advance: Int = 0
    ) {

        timeline = nil

        isPlaying = false

        let wall = Date.now

        if let hour,

           let date = Calendar.current.date(
                bySettingHour: hour,
                minute: minute,
                second: 0,
                of: wall
           ) {

            if demo == nil {

                log = PrayerLog(defaults: nil)
            }

            demo = (
                date,
                wall,
                Double(advance)
            )

            now = date

            schedule = PrayerSchedule(
                date: date,
                zone: .current,
                times: times
            )

        } else {

            demo = nil

            log = PrayerLog(defaults: defaults)

            now = wall

            request?.cancel()

            loading = false

            rebuild()

            if city != nil {

                refresh()
            }
        }

        tab = .today

        pendingRemoval = nil

        resync()
    }

    #endif

    // MARK: - Hijri Date Formatter

    private let hijri: DateFormatter = {

        let formatter = DateFormatter()

        formatter.locale = Locale(
            identifier: "ar_SA"
        )

        formatter.calendar = Calendar(
            identifier: .islamicUmmAlQura
        )

        formatter.dateFormat = "EEEE، d MMMM y"

        return formatter
    }()

    // MARK: - Gregorian Date Formatter

    private let gregorian: DateFormatter = {

        let formatter = DateFormatter()

        formatter.locale = Locale(
            identifier: "ar"
        )

        formatter.calendar = Calendar(
            identifier: .gregorian
        )

        formatter.dateFormat = "EEEE، d MMMM y"

        return formatter
    }()

    // MARK: - Display Date

    var dateText: String {

        let day = tab == .today
            ? schedule.start
            : schedule.previousStart

        let zone = schedule.calendar.timeZone

        hijri.timeZone = zone

        gregorian.timeZone = zone

        // Follow saved calendar preference

        switch calendarType.resolved {

        case .gregorian:

            return digits(
                gregorian.string(from: day)
            )

        case .hijri:

            // Use the official API Hijri date when available

            if !isDemo,
               let hijriDate = days[day]?.hijriDate {

                let weekdayIndex =
                    schedule.calendar.component(
                        .weekday,
                        from: day
                    ) - 1

                let weekday = hijri.weekdaySymbols[
                    weekdayIndex
                ]

                return digits(
                    "\(weekday)، \(hijriDate.day) \(hijriDate.nameAr) \(hijriDate.year)"
                )
            }

            // Local fallback for demo or unavailable data

            return digits(
                hijri.string(from: day)
            )

        case .system:

            return digits(
                gregorian.string(from: day)
            )
        }
    }

    // MARK: - Prayer Time

    func time(
        _ entry: PrayerEntry
    ) -> String {

        formattedTime(entry.time)
    }

    // MARK: - Spoken Time (VoiceOver)

    /// "٥:١٥ صباحاً" instead of "٥:١٥ ص".
    func spokenTime(
        _ entry: PrayerEntry
    ) -> String {

        let hour = schedule.calendar.component(
            .hour,
            from: entry.time
        )

        let time = clockText(entry.time)

        return hour < 12
            ? String(localized: "\(time) صباحاً")
            : String(localized: "\(time) مساءً")
    }

    /// "ساعة و١٧ دقيقة" instead of "١:١٧:٠٠", without the seconds.
    func spokenCountdown(
        _ entry: PrayerEntry
    ) -> String? {

        guard case .upcoming = state(entry) else {
            return nil
        }

        let remaining = max(
            1,
            entry.time.timeIntervalSince(now)
        )

        let minutes = Int((remaining / 60).rounded(.up))

        return Duration.seconds(minutes * 60).formatted(
            .units(
                allowed: [.hours, .minutes],
                width: .wide
            )
            .locale(Locale(identifier: "ar_SA"))
        )
    }

    private func formattedTime(
        _ date: Date
    ) -> String {

        let hour = schedule.calendar.component(
            .hour,
            from: date
        )

        return hour < 12
            ? String(localized: "\(clockText(date)) ص")
            : String(localized: "\(clockText(date)) م")
    }

    /// "٥:١٥", without ص or م.
    private func clockText(
        _ date: Date
    ) -> String {

        let hour = schedule.calendar.component(
            .hour,
            from: date
        )

        let minute = schedule.calendar.component(
            .minute,
            from: date
        )

        return clock(
            hour % 12 == 0 ? 12 : hour % 12,
            minute
        )
    }

    // MARK: - Arabic Numerals

    private func digits(
        _ text: String
    ) -> String {

        let numerals = Array("٠١٢٣٤٥٦٧٨٩")

        return String(

            text.map { character in

                guard let number =
                        character.wholeNumberValue,
                      number < 10
                else {
                    return character
                }

                return numerals[number]
            }
        )
    }

    // MARK: - Clock Formatting

    private func clock(
        _ hour: Int,
        _ minute: Int
    ) -> String {

        digits(
            "\(hour):"
            + (minute < 10 ? "0" : "")
            + "\(minute)"
        )
    }

    // MARK: - Countdown Formatting

    private func countdown(
        _ remaining: TimeInterval
    ) -> String {

        let seconds = max(
            1,
            Int(remaining.rounded(.up))
        )

        // One hour or more

        if seconds >= 3600 {

            let hours = seconds / 3600

            let minutes = (seconds % 3600) / 60

            let remainingSeconds = seconds % 60

            return digits(

                String(
                    format: "%d:%02d:%02d",
                    hours,
                    minutes,
                    remainingSeconds
                )
            )
        }

        // Less than one hour

        let minutes = min(
            59,
            (seconds + 59) / 60
        )

        // The Arabic plural forms (دقيقة، دقيقتان، دقائق) are in Localizable.xcstrings.

        return digits(
            String(
                localized: "\(minutes) دقيقة",
                locale: Locale(identifier: "ar_SA")
            )
        )
    }
}
