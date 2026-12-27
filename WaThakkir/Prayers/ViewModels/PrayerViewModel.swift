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

    // MARK: - Initialization

    init(
        now: Date = .now,
        zone: TimeZone = .current,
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
            times: times
        )
    }

    // MARK: - Upcoming Prayer

    var next: PrayerEntry? {
        schedule.today.first { $0.time > now }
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

        case .confirmed:
            pendingRemoval = entry

        case .future, .upcoming:
            break
        }
    }

    // MARK: - Remove Confirmation

    func remove(_ entry: PrayerEntry) {
        log.remove(entry)
        pendingRemoval = nil
    }

    // MARK: - Background Transition

    var sky: (from: Prayer, to: Prayer, amount: Double) {

        let current = schedule.today.last {
            $0.time <= now
        } ?? schedule.yesterday.last

        guard let current,
              let upcoming = next ?? schedule.tomorrow.first
        else {
            return (.isha, .isha, 0)
        }

        let duration = min(
            blendWindow,
            upcoming.time.timeIntervalSince(current.time)
        )

        let t = max(
            0,
            min(
                1,
                1 - upcoming.time.timeIntervalSince(now) / duration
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

        let cal = schedule.calendar

        let h = cal.component(.hour, from: now)
        let m = cal.component(.minute, from: now)

        return Double(h * 60 + m)
            + Double(cal.component(.second, from: now)) / 60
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
                    demo.date.addingTimeInterval(elapsed * 60)
                )

                if elapsed >= demo.duration {
                    return
                }

            } else {
                update(wall)
            }

            let seconds = wall.timeIntervalSinceReferenceDate

            let boundary = 60
                - seconds.truncatingRemainder(dividingBy: 60)

            let target = next ?? schedule.tomorrow.first

            let blending = (
                target?.time.timeIntervalSince(now) ?? .infinity
            ) <= blendWindow

            let wait = demo == nil
                ? min(boundary, blending ? 1 : 60)
                : 0.1

            do {
                try await Task.sleep(for: .seconds(wait))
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

        if zone != schedule.calendar.timeZone ||
            !schedule.calendar.isDate(date, inSameDayAs: now) {

            schedule = PrayerSchedule(
                date: date,
                zone: zone,
                times: times
            )

            tab = .today
            pendingRemoval = nil
        }

        now = date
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

        let cal = schedule.calendar

        guard let day = cal.dateInterval(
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
            zone: cal.timeZone,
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

        // Slow down during the sky transitions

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

            demo = (date, wall, Double(advance))

            update(date)

        } else {

            demo = nil

            log = PrayerLog(defaults: defaults)

            update(wall)
        }

        tab = .today
        pendingRemoval = nil

        resync()
    }

    #endif

    // MARK: - Hijri Date

    private let hijri: DateFormatter = {

        let f = DateFormatter()

        f.locale = Locale(identifier: "ar_SA")
        f.calendar = Calendar(identifier: .islamicUmmAlQura)
        f.dateFormat = "EEEE، d MMMM y"

        return f
    }()

    var dateText: String {

        hijri.timeZone = schedule.calendar.timeZone

        return digits(
            hijri.string(
                from: tab == .today
                    ? schedule.start
                    : schedule.previousStart
            )
        )
    }

    // MARK: - Prayer Time Formatting

    func time(_ entry: PrayerEntry) -> String {
        formattedTime(entry.time)
    }

    private func formattedTime(_ date: Date) -> String {

        let h = schedule.calendar.component(
            .hour,
            from: date
        )

        let m = schedule.calendar.component(
            .minute,
            from: date
        )

        return clock(
            h % 12 == 0 ? 12 : h % 12,
            m
        ) + (h < 12 ? " ص" : " م")
    }

    // MARK: - Arabic Numerals

    private func digits(_ text: String) -> String {

        let numerals = Array("٠١٢٣٤٥٦٧٨٩")

        return String(
            text.map { c in

                guard let n = c.wholeNumberValue,
                      n < 10 else {
                    return c
                }

                return numerals[n]
            }
        )
    }

    // MARK: - Clock Formatting

    private func clock(_ h: Int, _ m: Int) -> String {

        digits(
            "\(h):" + (m < 10 ? "0" : "") + "\(m)"
        )
    }

    // MARK: - Countdown Formatting

    private func countdown(_ m: Int) -> String {

        switch m {

        case 1:
            "دقيقة واحدة"

        case 2:
            "دقيقتان"

        case 3...10:
            digits("\(m) دقائق")

        case 11...59:
            digits("\(m) دقيقة")

        default:
            clock(m / 60, m % 60)
        }
    }
}
