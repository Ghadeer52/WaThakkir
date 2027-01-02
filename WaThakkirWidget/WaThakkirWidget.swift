//
//  WaThakkirWidget.swift
//  WaThakkirWidget
//
//  Home screen widget: the next prayer, a live countdown, and today's five prayers.
//  Reads the snapshot the iPhone app writes (WidgetSnapshot.swift).
//  Uses the same state rules as the app's PrayerViewModel.
//

import WidgetKit
import SwiftUI

// MARK: - Rules

enum PrayerRules {

    // Same as prayerWindow in the app's PrayerViewModel (15 minutes)
    static let prayerWindow: TimeInterval = 15 * 60

    // Arabic name for each prayer index
    static func name(_ index: Int) -> String {
        switch index {
        case 0:
            return "الفجر"
        case 1:
            return "الظهر"
        case 2:
            return "العصر"
        case 3:
            return "المغرب"
        case 4:
            return "العشاء"
        default:
            return ""
        }
    }

    // Prayer time like the app, in Riyadh time
    static func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ar_SA")
        formatter.timeZone = WidgetShared.calendar.timeZone
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }

    // A number in Arabic digits, like 3 -> ٣
    static func digits(_ number: Int) -> String {
        let numerals: [Character] = Array("٠١٢٣٤٥٦٧٨٩")
        var result: String = ""
        for character in String(number) {
            if let value = character.wholeNumberValue {
                result.append(numerals[value])
            }
        }
        return result
    }
}

// MARK: - Colors

enum WidgetColors {

    static let gold = Color(red: 1, green: 0.85, blue: 0.52)

    static let top = Color(red: 0.45, green: 0.36, blue: 0.20)

    static let bottom = Color(red: 0.10, green: 0.09, blue: 0.10)
}

// MARK: - State

// Same four states as the app's PrayerState
enum WidgetPrayerState {
    case confirmed
    case unconfirmed
    case upcoming
    case future
}

// MARK: - Entry

struct PrayerWidgetEntry: TimelineEntry {

    let date: Date

    // Today's prayers. Empty when the app hasn't shared times yet.
    let today: [WidgetPrayer]

    // Tomorrow's Fajr, shown in the header after Isha
    let tomorrowFirst: WidgetPrayer?

    // Calendar chosen in the app's Settings: "hijri", "gregorian" or "system"
    var calendarType: String? = nil

    // Official Hijri date of this day, like "24 رجب 1448"
    var hijri: String? = nil

    // Prayer in its first 15 minutes, like activePrayer in the app
    var active: WidgetPrayer? {
        guard let last = today.last(where: { $0.time <= date }) else {
            return nil
        }
        let elapsed: TimeInterval = date.timeIntervalSince(last.time)
        if elapsed < PrayerRules.prayerWindow {
            return last
        }
        return nil
    }

    // Next prayer today, like next in the app
    var nextToday: WidgetPrayer? {
        today.first(where: { $0.time > date })
    }

    // Header: the current prayer, else the next one, else tomorrow's Fajr
    var headline: WidgetPrayer? {
        if let active {
            return active
        }
        if let nextToday {
            return nextToday
        }
        return tomorrowFirst
    }

    // Same rules as PrayerViewModel.state(_:)
    func state(_ prayer: WidgetPrayer) -> WidgetPrayerState {
        if prayer.time <= date {
            return prayer.confirmed ? .confirmed : .unconfirmed
        }
        if active != nil {
            return .future
        }
        if prayer.index == nextToday?.index {
            return .upcoming
        }
        return .future
    }
}

// MARK: - Timeline

struct Provider: TimelineProvider {

    func placeholder(in context: Context) -> PrayerWidgetEntry {
        PrayerWidgetEntry.sample
    }

    func getSnapshot(in context: Context, completion: @escaping (PrayerWidgetEntry) -> Void) {
        let real: PrayerWidgetEntry = makeEntry(at: Date.now, snapshot: WidgetShared.load())

        // The widget gallery shows the sample only when there is no real data yet
        if context.isPreview && real.today.isEmpty {
            completion(PrayerWidgetEntry.sample)
        } else {
            completion(real)
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerWidgetEntry>) -> Void) {
        let snapshot: WidgetSnapshot? = WidgetShared.load()
        let now: Date = Date.now

        // Moments the widget changes: each adhan, 15 minutes after it, and midnight
        var moments: [Date] = []
        for day in snapshot?.days ?? [] {
            for prayer in day.prayers {
                moments.append(prayer.time)
                moments.append(prayer.time.addingTimeInterval(PrayerRules.prayerWindow))
            }
            if let first = day.prayers.first {
                moments.append(WidgetShared.calendar.startOfDay(for: first.time))
            }
        }

        // The next 24 moments are enough; the widget asks again after the last one
        let upcoming: [Date] = Array(moments.filter { $0 > now }.sorted().prefix(24))

        var entries: [PrayerWidgetEntry] = [makeEntry(at: now, snapshot: snapshot)]
        for moment in upcoming {
            entries.append(makeEntry(at: moment, snapshot: snapshot))
        }

        // No times yet: look again in an hour
        let policy: TimelineReloadPolicy
        if upcoming.isEmpty {
            policy = .after(now.addingTimeInterval(3600))
        } else {
            policy = .atEnd
        }

        completion(Timeline(entries: entries, policy: policy))
    }

    // Finds the day of `date` in the snapshot and builds its entry
    private func makeEntry(at date: Date, snapshot: WidgetSnapshot?) -> PrayerWidgetEntry {
        let days: [WidgetDay] = snapshot?.days ?? []
        let key: String = WidgetShared.dayKey(date)

        guard let index = days.firstIndex(where: { $0.day == key }) else {
            return PrayerWidgetEntry(date: date, today: [], tomorrowFirst: nil)
        }

        var tomorrowFirst: WidgetPrayer? = nil
        if index + 1 < days.count {
            tomorrowFirst = days[index + 1].prayers.first
        }

        return PrayerWidgetEntry(
            date: date,
            today: days[index].prayers,
            tomorrowFirst: tomorrowFirst,
            calendarType: snapshot?.calendarType,
            hijri: days[index].hijri
        )
    }
}

// MARK: - Small Widget

struct SmallPrayerView: View {

    let entry: PrayerWidgetEntry

    var body: some View {
        if entry.today.isEmpty {
            noData
        } else {
            VStack(alignment: .leading, spacing: 0) {
                header
                Spacer(minLength: 4)
                countdown
                Spacer(minLength: 10)
                circles
            }
            // Everything lines up on the right (leading in right-to-left)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // Prayer name and its time on one line
    private var header: some View {
        HStack(spacing: 6) {
            if let prayer = entry.headline {
                Text(PrayerRules.name(prayer.index))
                    .font(.headline.bold())
                    .foregroundStyle(WidgetColors.gold)

                Text(PrayerRules.timeText(prayer.time))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    // The biggest part: live countdown, or the prayer-time message
    @ViewBuilder
    private var countdown: some View {
        if entry.active != nil {
            Text("حان الآن وقت الصلاة")
                .font(.title3.bold())
                .foregroundStyle(WidgetColors.gold)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        } else if let prayer = entry.headline, prayer.time > entry.date {
            VStack(alignment: .leading, spacing: 2) {
                Text(timerInterval: entry.date...prayer.time, countsDown: true)
                    .font(.system(size: 34, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(WidgetColors.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    // Digits read left to right, but the text sits on the right
                    .multilineTextAlignment(.trailing)
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text("باقي على الأذان")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
            }
            .accessibilityElement(children: .combine)
        } else {
            Text("انتهت صلوات اليوم")
                .font(.footnote.bold())
                .foregroundStyle(.white.opacity(0.8))
        }
    }

    // Five circles spread evenly; Fajr on the right
    private var circles: some View {
        HStack(spacing: 0) {
            ForEach(entry.today, id: \.index) { prayer in
                PrayerCircle(
                    name: PrayerRules.name(prayer.index),
                    state: entry.state(prayer)
                )
                .frame(maxWidth: .infinity)
            }
        }
    }

    // Shown until the app shares prayer times
    private var noData: some View {
        VStack(spacing: 8) {
            Image(systemName: "moon.stars")
                .font(.title2)
                .foregroundStyle(WidgetColors.gold)
                .accessibilityHidden(true)

            Text("افتح وذكر لتحديث المواقيت")
                .font(.footnote.bold())
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
        }
    }
}

// MARK: - Status Circle

struct PrayerCircle: View {

    let name: String
    let state: WidgetPrayerState

    var body: some View {
        shape
            .frame(width: 24, height: 24)
            .accessibilityElement()
            .accessibilityLabel(name + "، " + spoken)
    }

    @ViewBuilder
    private var shape: some View {
        switch state {
        case .confirmed:
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.black.opacity(0.8))
                .frame(width: 24, height: 24)
                .background(Circle().fill(.white))

        case .upcoming:
            Image(systemName: "clock")
                .font(.system(size: 23))
                .foregroundStyle(WidgetColors.gold)

        case .unconfirmed:
            Circle()
                .strokeBorder(WidgetColors.gold, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))

        case .future:
            Circle()
                .strokeBorder(.white.opacity(0.55), lineWidth: 1.5)
        }
    }

    // Same words as the app's VoiceOver
    private var spoken: String {
        switch state {
        case .confirmed:
            return "تم تسجيلها"
        case .unconfirmed:
            return "لم تُسجَّل بعد"
        case .upcoming:
            return "الصلاة القادمة"
        case .future:
            return "لم يحن وقتها"
        }
    }
}

// MARK: - Medium Widget

struct MediumPrayerView: View {

    let entry: PrayerWidgetEntry

    var body: some View {
        if entry.today.isEmpty {
            // Same "open the app" message as the small widget
            SmallPrayerView(entry: entry)
        } else {
            VStack(spacing: 10) {
                header
                cards
            }
        }
    }

    // One clear sentence on the right, countdown on the left
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let prayer = entry.headline {
                if entry.active != nil {
                    Text("حان الآن وقت صلاة")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                } else {
                    Text("باقي على أذان")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                }

                Text(PrayerRules.name(prayer.index))
                    .font(.title3.bold())
                    .foregroundStyle(WidgetColors.gold)
            }

            if entry.active == nil, let prayer = entry.headline, prayer.time > entry.date {
                Text(timerInterval: entry.date...prayer.time, countsDown: true)
                    .font(.system(size: 28, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(WidgetColors.gold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    // Digits read left to right, and the countdown sits on the far left
                    .multilineTextAlignment(.leading)
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                Spacer(minLength: 0)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    // Five cards; Fajr on the right
    private var cards: some View {
        HStack(spacing: 6) {
            ForEach(entry.today, id: \.index) { prayer in
                PrayerCard(prayer: prayer, state: entry.state(prayer))
            }
        }
    }
}

// MARK: - Prayer Card (medium widget)

struct PrayerCard: View {

    let prayer: WidgetPrayer
    let state: WidgetPrayerState

    // The next prayer gets a gold frame, like the design
    private var highlighted: Bool {
        state == .upcoming
    }

    var body: some View {
        VStack(spacing: 4) {
            Text(PrayerRules.name(prayer.index))
                .font(.caption.bold())
                .foregroundStyle(highlighted ? WidgetColors.gold : Color.white)

            PrayerCircle(name: PrayerRules.name(prayer.index), state: state)

            Text(PrayerRules.timeText(prayer.time))
                .font(.caption2)
                .foregroundStyle(Color.white.opacity(0.7))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(highlighted ? 0.18 : 0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(highlighted ? WidgetColors.gold : Color.white.opacity(0.15), lineWidth: 1)
        )
    }
}

// MARK: - Large Widget

struct LargePrayerView: View {

    let entry: PrayerWidgetEntry

    var body: some View {
        if entry.today.isEmpty {
            // Same "open the app" message as the small widget
            SmallPrayerView(entry: entry)
        } else {
            VStack(spacing: 8) {
                header

                ForEach(entry.today, id: \.index) { prayer in
                    PrayerRow(
                        prayer: prayer,
                        state: entry.state(prayer),
                        isActive: prayer.index == entry.active?.index,
                        now: entry.date
                    )
                }

                Spacer(minLength: 0)
            }
        }
    }

    // "صلاتي" on the right, today's date on the left
    private var header: some View {
        HStack {
            Text("صلاتي")
                .font(.title3.bold())
                .foregroundStyle(Color.white)

            Spacer(minLength: 8)

            Text(dateText(entry))
                .font(.caption)
                .foregroundStyle(Color.white.opacity(0.7))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    // Same as dateText in the app's PrayerViewModel: follows the calendar chosen in Settings
    private func dateText(_ entry: PrayerWidgetEntry) -> String {
        let zone: TimeZone = WidgetShared.calendar.timeZone

        // Which calendar to show, resolved like PrayerCalendarType.resolved
        let useHijri: Bool
        switch entry.calendarType ?? "hijri" {
        case "gregorian":
            useHijri = false
        case "system":
            switch Calendar.autoupdatingCurrent.identifier {
            case .islamic, .islamicCivil, .islamicTabular, .islamicUmmAlQura:
                useHijri = true
            default:
                useHijri = false
            }
        default:
            useHijri = true
        }

        // Gregorian, like the app
        if !useHijri {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "ar")
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.timeZone = zone
            formatter.dateFormat = "EEEE، d MMMM y"
            return arabicDigits(formatter.string(from: entry.date))
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ar_SA")
        formatter.calendar = Calendar(identifier: .islamicUmmAlQura)
        formatter.timeZone = zone

        // Official Hijri date from the API, like the app
        if let hijri = entry.hijri {
            formatter.dateFormat = "EEEE"
            let weekday: String = formatter.string(from: entry.date)
            return arabicDigits(weekday + "، " + hijri)
        }

        // No API date: the same fallback the app uses
        formatter.dateFormat = "EEEE، d MMMM y"
        return arabicDigits(formatter.string(from: entry.date))
    }

    // Arabic digits, like digits(_:) in the app
    private func arabicDigits(_ text: String) -> String {
        let numerals: [Character] = Array("٠١٢٣٤٥٦٧٨٩")
        var result: String = ""
        for character in text {
            if let number = character.wholeNumberValue, number < 10 {
                result.append(numerals[number])
            } else {
                result.append(character)
            }
        }
        return result
    }
}

// MARK: - Prayer Row (large widget)

struct PrayerRow: View {

    let prayer: WidgetPrayer
    let state: WidgetPrayerState

    // In its first 15 minutes
    let isActive: Bool

    let now: Date

    // The next prayer, or the one whose time just came, gets a bigger gold row
    private var expanded: Bool {
        state == .upcoming || isActive
    }

    private var name: String {
        PrayerRules.name(prayer.index)
    }

    var body: some View {
        VStack(spacing: 6) {
            mainLine

            if expanded {
                Rectangle()
                    .fill(Color.white.opacity(0.2))
                    .frame(height: 0.5)

                secondLine
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(expanded ? 0.18 : 0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(expanded ? WidgetColors.gold : Color.white.opacity(0.15), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    // Name and time on the right, status word and circle on the left
    private var mainLine: some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.headline.bold())
                .foregroundStyle(expanded ? WidgetColors.gold : Color.white)

            Text(PrayerRules.timeText(prayer.time))
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.8))

            Spacer(minLength: 8)

            statusWord

            PrayerCircle(name: name, state: state)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    // Same words as the design and the app
    @ViewBuilder
    private var statusWord: some View {
        switch state {
        case .confirmed:
            Text("تمت")
                .font(.subheadline)
                .foregroundStyle(Color.white)

        case .unconfirmed:
            Text("صليتها؟")
                .font(.subheadline.bold())
                .foregroundStyle(WidgetColors.gold)

        case .upcoming:
            EmptyView()

        case .future:
            Text("لاحقًا")
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.7))
        }
    }

    // Countdown for the next prayer, or the prayer-time message
    @ViewBuilder
    private var secondLine: some View {
        if isActive {
            Text("حان الآن وقت الصلاة")
                .font(.subheadline.bold())
                .foregroundStyle(WidgetColors.gold)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if prayer.time > now {
            HStack {
                Text("باقي على الأذان")
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.85))

                Text(timerInterval: now...prayer.time, countsDown: true)
                    .font(.system(size: 24, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(WidgetColors.gold)
                    .lineLimit(1)
                    // Digits read left to right, and the countdown sits on the far left
                    .multilineTextAlignment(.leading)
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}

// MARK: - Lock Screen: Rectangle

struct RectangularPrayerView: View {

    let entry: PrayerWidgetEntry

    var body: some View {
        if entry.today.isEmpty {
            Text("افتح وذكر لتحديث المواقيت")
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if let prayer = entry.headline {
            VStack(alignment: .leading, spacing: 0) {
                // Prayer name and its time
                HStack(spacing: 6) {
                    Text(PrayerRules.name(prayer.index))
                        .font(.headline.bold())

                    Text(PrayerRules.timeText(prayer.time))
                        .font(.subheadline)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)

                countdown(prayer)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        } else {
            Text("انتهت صلوات اليوم")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // Second line: "باقي" and a big live countdown, or the prayer-time message
    @ViewBuilder
    private func countdown(_ prayer: WidgetPrayer) -> some View {
        if entry.active != nil {
            Text("حان وقت الصلاة")
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        } else if prayer.time > entry.date {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                // Short on screen, full sentence for VoiceOver
                Text("باقي")
                    .font(.subheadline)
                    .accessibilityLabel("باقي على الأذان")

                Text(timerInterval: entry.date...prayer.time, countsDown: true)
                    .font(.system(size: 28, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    // Digits read left to right, next to the word "باقي"
                    .multilineTextAlignment(.trailing)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
    }
}

// MARK: - Lock Screen: Circle

struct CircularPrayerView: View {

    let entry: PrayerWidgetEntry

    // Prayers confirmed today
    private var done: Int {
        entry.today.filter { $0.confirmed }.count
    }

    // Prayers in a day (5)
    private var total: Int {
        entry.today.count
    }

    var body: some View {
        if entry.today.isEmpty {
            Image(systemName: "moon.stars")
                .font(.title2)
                .accessibilityLabel("افتح وذكر لتحديث المواقيت")
        } else {
            Gauge(value: Double(done), in: 0...Double(total)) {
                Text("صلوات اليوم")
            } currentValueLabel: {
                VStack(spacing: 0) {
                    Text(PrayerRules.digits(done))
                        .font(.title3.bold())

                    Text(outOf)
                        .font(.caption2)
                }
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
        }
    }

    // "من ٥"
    private var outOf: String {
        let word: String = "من "
        return word + PrayerRules.digits(total)
    }

    // VoiceOver: "سجّلت ٣ من ٥ صلوات اليوم"
    private var spoken: String {
        let first: String = "سجّلت "
        let middle: String = " من "
        let last: String = " صلوات اليوم"
        return first + PrayerRules.digits(done) + middle + PrayerRules.digits(total) + last
    }
}

// MARK: - Widget

struct WaThakkirWidgetEntryView: View {

    // Which size the user picked
    @Environment(\.widgetFamily) private var family

    var entry: PrayerWidgetEntry

    var body: some View {
        content
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "ar_SA"))
            .containerBackground(for: .widget) {
                background
            }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .systemMedium:
            MediumPrayerView(entry: entry)
        case .systemLarge:
            LargePrayerView(entry: entry)
        case .accessoryRectangular:
            RectangularPrayerView(entry: entry)
        case .accessoryCircular:
            CircularPrayerView(entry: entry)
        default:
            SmallPrayerView(entry: entry)
        }
    }

    // Gold gradient on the home screen; clear on the lock screen
    @ViewBuilder
    private var background: some View {
        switch family {
        case .accessoryRectangular, .accessoryCircular:
            Color.clear
        default:
            LinearGradient(
                colors: [WidgetColors.top, WidgetColors.bottom],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}

struct WaThakkirWidget: Widget {

    let kind: String = WidgetShared.kind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            WaThakkirWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("مواقيت الصلاة")
        .description("الصلاة القادمة وحالة صلوات اليوم")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryRectangular,
            .accessoryCircular
        ])
    }
}

// MARK: - Preview Sample

extension PrayerWidgetEntry {

    // Preview and widget gallery only, never shown over real data
    static var sample: PrayerWidgetEntry {
        let start: Date = WidgetShared.calendar.startOfDay(for: Date.now)

        // Minutes after midnight: 5:15, 11:56, 3:00, 5:17, 6:47
        let minutes: [Int] = [315, 716, 900, 1037, 1127]

        var prayers: [WidgetPrayer] = []
        for index in 0..<minutes.count {
            let time: Date = start.addingTimeInterval(TimeInterval(minutes[index] * 60))
            prayers.append(WidgetPrayer(index: index, time: time, confirmed: index < 2))
        }

        // 1:36 PM
        let now: Date = start.addingTimeInterval(TimeInterval(816 * 60))

        return PrayerWidgetEntry(date: now, today: prayers, tomorrowFirst: nil)
    }
}

#Preview(as: .systemSmall) {
    WaThakkirWidget()
} timeline: {
    PrayerWidgetEntry.sample
}

#Preview("Medium", as: .systemMedium) {
    WaThakkirWidget()
} timeline: {
    PrayerWidgetEntry.sample
}

#Preview("Large", as: .systemLarge) {
    WaThakkirWidget()
} timeline: {
    PrayerWidgetEntry.sample
}

#Preview("Lock Rectangle", as: .accessoryRectangular) {
    WaThakkirWidget()
} timeline: {
    PrayerWidgetEntry.sample
}

#Preview("Lock Circle", as: .accessoryCircular) {
    WaThakkirWidget()
} timeline: {
    PrayerWidgetEntry.sample
}
