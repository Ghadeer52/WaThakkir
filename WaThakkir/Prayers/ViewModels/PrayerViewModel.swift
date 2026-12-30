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
 
    // MARK: - Properties
 
    private let blendWindow: TimeInterval = 30 * 60
 
    private let times: (Date) -> [Double]
    private let defaults: UserDefaults?
 
    private var log: PrayerLog
 
    private var demo: (
        date: Date,
        started: Date,
        duration: Double
    )?
 
    // MARK: - Prayer Schedule Service
 
    private let service = PrayerScheduleService()
 
    // Tells the watch which city to use.
    private(set) var city: PrayerCity? { didSet { PhoneSync.shared.cityChanged(city) } }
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
        zone: TimeZone = TimeZone(identifier: "Asia/Riyadh")!,
        defaults: UserDefaults? = .standard,
        times: @escaping (Date) -> [Double]
    ) {
 
        self.times = times
        self.defaults = defaults
        self.now = now
 
        log = PrayerLog(defaults: defaults)
 
        schedule = PrayerSchedule(
            date: now,
            zone: zone,
            times: { _ in [] }
        )

        // A ✓ arrived from the watch: read the saved log again.
        NotificationCenter.default.addObserver(
            forName: .watchPrayerSaved, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reloadLog() }
        }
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
 
        guard !isDemo else {
            return nil
        }
 
        return days[schedule.start]?.prayerTimes
    }
 
    // MARK: - City Selection
 
    func selectCity(_ selected: PrayerCity?) {
 
        request?.cancel()
        request = nil
 
        loading = false
        loadError = nil
        retryAt = .distantPast
 
        if city?.id != selected?.id {
 
            days.removeAll()
 
            tab = .today
            pendingRemoval = nil
        }
 
        city = selected
 
        guard !isDemo else {
            return
        }
 
        now = .now
 
        rebuild()
 
        refresh()
 
        resync()
    }
 
    // MARK: - Refresh Prayer Times
 
    func refresh() {
 
        guard let city,
              !isDemo,
              !loading else {
            return
        }
 
        let calendar = saudi
 
        let start = calendar.startOfDay(for: now)
 
        loading = true
        loadError = nil
 
        request = Task { [weak self, service] in
 
            var missing = false
 
            // Today, yesterday and tomorrow
 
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
                          let self else {
                        return
                    }
 
                    self.days[day] = response
 
                    if !self.isDemo {
                        self.rebuild()
                    }
 
                } catch {
 
                    guard !Task.isCancelled else {
                        return
                    }
 
                    missing = true
 
                    if offset == 0 {
 
                        self?.loadError =
                            "تعذر تحميل مواقيت اليوم"
 
                        break
                    }
                }
            }
 
            guard !Task.isCancelled,
                  let self else {
                return
            }
 
            self.loading = false
 
            self.retryAt = Date.now.addingTimeInterval(
                missing ? 900 : 3600
            )
 
            // Prepare next year's timetable in December
 
            if !missing {
 
                await service.prepareNextYearIfNeeded(
                    city: city,
                    date: start
                )
            }
        }
    }
 
    // MARK: - Build Live Schedule
 
    private func rebuild() {
 
        let calendar = saudi
 
        schedule = PrayerSchedule(
            date: now,
            zone: calendar.timeZone
        ) { day in
 
            guard let prayerTimes = days[day]?.prayerTimes else {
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
                PrayerScheduleService.minutes(from: $0)
            }
 
            return minutes.count == 5 ? minutes : []
        }
    }
 
    // MARK: - Upcoming Prayer
 
    var next: PrayerEntry? {
 
        schedule.today.first {
            $0.time > now
        }
    }
 
    // MARK: - Prayer State
 
    func state(_ entry: PrayerEntry) -> PrayerState {
 
        if entry.time <= now {
 
            return log.contains(entry)
                ? .confirmed
                : .unconfirmed
        }
 
        guard entry.id == next?.id else {
            return .future
        }
 
        let minutes = Int(
            ceil(entry.time.timeIntervalSince(now) / 60)
        )
 
        return .upcoming(countdown(minutes))
    }
 
    // MARK: - Prayer Confirmation
 
    func tap(_ entry: PrayerEntry) {
 
        switch state(entry) {
 
        case .unconfirmed:
 
            log.confirm(entry, at: now)

            // Demo confirmations stay on the phone.
            if !isDemo && log.contains(entry) {
                PhoneSync.shared.send(SyncRecord(
                    day: DayKey.of(entry.time, calendar: schedule.calendar),
                    prayer: entry.prayer,
                    status: .completed(at: now, source: .fromPhone)
                ))
            }
 
        case .confirmed:
 
            pendingRemoval = entry
 
        case .future, .upcoming:
 
            break
        }
    }
 
    // MARK: - Watch Sync

    private func reloadLog() {
        // Demo mode keeps its own temporary log.
        guard !isDemo else { return }
        log = PrayerLog(defaults: defaults)
    }

    // MARK: - Remove Confirmation
 
    func remove(_ entry: PrayerEntry) {
 
        log.remove(entry)
 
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
 
        guard let upcoming = next ?? schedule.tomorrow.first
        else {
            return (
                current.prayer,
                current.prayer,
                0
            )
        }
 
        let duration = min(
            blendWindow,
            upcoming.time.timeIntervalSince(current.time)
        )
 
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
                        wall.timeIntervalSince(demo.started)
                    )
                )
 
                update(
                    demo.date.addingTimeInterval(
                        elapsed * 60
                    )
                )
 
                if elapsed >= demo.duration {
                    return
                }
 
            } else {
 
                update(wall)
            }
 
            let seconds = wall.timeIntervalSinceReferenceDate
 
            let boundary = 60
                - seconds.truncatingRemainder(
                    dividingBy: 60
                )
 
            let target = next ?? schedule.tomorrow.first
 
            let blending = (
                target?.time.timeIntervalSince(now)
                ?? .infinity
            ) <= blendWindow
 
            let wait = demo == nil
                ? min(boundary, blending ? 1 : 60)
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
 
            // Midnight rollover
 
            request?.cancel()
 
            loading = false
 
            rebuild()
 
            refresh()
 
        } else if date >= retryAt {
 
            refresh()
        }
    }
 
    // MARK: - Demo Mode
 
    #if DEBUG
 
    // MARK: - Interactive Timeline
 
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
 
        return now.timeIntervalSince(timeline.start)
    }
 
    var previewTime: String {
 
        formattedTime(now)
    }
 
    // MARK: - Open Timeline
 
    func openTimeline() {
 
        guard timeline == nil else {
            return
        }
 
        let calendar = schedule.calendar
 
        // Use sample times only during demo mode
 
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
            $0.time.timeIntervalSince(day.start)
        }
 
        let transitions = prayers.map {
            max(0, $0 - blendWindow)
        }
 
        let stops = transitions + prayers.suffix(1)
 
        timeline = Timeline(
            start: day.start,
            zone: calendar.timeZone,
            duration: day.duration,
            stops: stops
        )
 
        demo = nil
 
        // Keep demo confirmations separate
 
        log = PrayerLog(defaults: nil)
 
        seek(to: stops.first ?? 0)
 
        resync()
    }
 
    // MARK: - Drag Timeline
 
    func seek(to seconds: TimeInterval) {
 
        guard let timeline,
              seconds.isFinite else {
            return
        }
 
        isPlaying = false
 
        tab = .today
        pendingRemoval = nil
 
        let target = max(
            0,
            min(timeline.duration, seconds)
        )
 
        update(
            timeline.start.addingTimeInterval(target),
            zone: timeline.zone
        )
    }
 
    // MARK: - Previous and Next Prayer
 
    func skip(forward: Bool) {
 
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
 
            seek(to: timeline.stops.first ?? 0)
        }
 
        tab = .today
 
        isPlaying.toggle()
 
        resync()
    }
 
    // MARK: - Automatic Playback
 
    func advanceTimeline() {
 
        guard let timeline,
              isPlaying else {
            return
        }
 
        guard tab == .today,
              pendingRemoval == nil else {
 
            isPlaying = false
 
            return
        }
 
        let remaining = next?.time.timeIntervalSince(now)
            ?? .infinity
 
        // Slow down during sky transitions
 
        let step = remaining <= blendWindow
            ? min(30, remaining)
            : min(180, remaining - blendWindow)
 
        let target = min(
            timeline.duration,
            position + step
        )
 
        update(
            timeline.start.addingTimeInterval(target),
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
 
            // Restore live prayer times
 
            demo = nil
 
            log = PrayerLog(defaults: defaults)
 
            selectCity(city)
        }
 
        tab = .today
        pendingRemoval = nil
 
        resync()
    }
 
    #endif
 
    // MARK: - Hijri Date
 
    private let hijri: DateFormatter = {
 
        let formatter = DateFormatter()
 
        formatter.locale = Locale(identifier: "ar_SA")
 
        formatter.calendar = Calendar(
            identifier: .islamicUmmAlQura
        )
 
        formatter.dateFormat = "EEEE، d MMMM y"
 
        return formatter
    }()
 
    var dateText: String {
 
        hijri.timeZone = schedule.calendar.timeZone
 
        let day = tab == .today
            ? schedule.start
            : schedule.previousStart
 
        // Follow the phone's calendar: Gregorian if the phone isn't Hijri
 
        let hijriCalendars: [Calendar.Identifier] = [
            .islamic,
            .islamicCivil,
            .islamicTabular,
            .islamicUmmAlQura        ]
 
        if !hijriCalendars.contains(Calendar.current.identifier) {
 
            let gregorian = DateFormatter()
            gregorian.locale = Locale(identifier: "ar")
            gregorian.calendar = Calendar(identifier: .gregorian)
            gregorian.timeZone = schedule.calendar.timeZone
            gregorian.dateFormat = "EEEE، d MMMM y"
 
            return digits(
                gregorian.string(from: day)
            )
        }
 
        // Use API Hijri date in live mode
 
        if !isDemo {
 
            guard let hijriDate = days[day]?.hijriDate else {
                return ""
            }
 
            let weekdayIndex = schedule.calendar.component(
                .weekday,
                from: day
            ) - 1
 
            let weekday = hijri.weekdaySymbols[weekdayIndex]
 
            return digits(
                "\(weekday)، \(hijriDate.day) \(hijriDate.nameAr) \(hijriDate.year)"
            )
        }
 
        // Use local calendar during demo mode
 
        return digits(
            hijri.string(from: day)
        )
    }
 
    // MARK: - Prayer Time Formatting
 
    func time(_ entry: PrayerEntry) -> String {
 
        formattedTime(entry.time)
    }
 
    private func formattedTime(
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
        ) + (hour < 12 ? " ص" : " م")
    }
 
    // MARK: - Arabic Numerals
 
    private func digits(_ text: String) -> String {
 
        let numerals = Array("٠١٢٣٤٥٦٧٨٩")
 
        return String(
            text.map { character in
 
                guard let number = character.wholeNumberValue,
                      number < 10 else {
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
        _ minutes: Int
    ) -> String {
 
        switch minutes {
 
        case 1:
 
            return "دقيقة واحدة"
 
        case 2:
 
            return "دقيقتان"
 
        case 3...10:
 
            return digits("\(minutes) دقائق")
 
        case 11...59:
 
            return digits("\(minutes) دقيقة")
 
        default:
 
            return clock(
                minutes / 60,
                minutes % 60
            )
        }
    }
}
 
