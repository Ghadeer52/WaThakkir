//
//  PrayerViewModel.swift
//  WaThakkir
//
//  Created by WajenN on 16/07/1448 AH.
//
 
//  The only object the screens talk to (MVVM).
//  Keeps one PrayerFlow per prayer today, turns time, model and button events into
//  flow events, and carries out what the flow returns: notifications, session, saving.
//
 
import Foundation
import Observation
import WatchKit
 
@Observable
final class PrayerViewModel {
 
    // MARK: - What the screens read
 
    private(set) var screen: WatchScreen = .today
    private(set) var flows: [Prayer: PrayerFlow] = [:]
    private(set) var times: DayPrayerTimes?
 
    /// A prayer was just saved on the watch: show the ✓ screen, then call `dismissFinished()`.
    private(set) var justFinished: Prayer?
 
    /// After "remind me later": show "I'll remind you in X minutes", then call `dismissReminderNotice()`.
    private(set) var reminderNotice: ReminderNotice?
 
    let session = PrayerSessionManager()
 
    /// He answered this prayer on the watch, so the iPhone stops reminding him (WatchSync).
    var onHandled: ((Prayer) -> Void)?
    private(set) var activePrayer: Prayer?
 
    // MARK: - Inside
 
    /// Debug view only: the last 5-second window from the model. Turn the flag off to hide it.
    static let showDetectorDebug = false
 
    /// Identifies our background refresh, so `WaThakkirApp` can handle it with `.appRefresh(_:)`.
    static let refreshID = "PRAYER_TICK"
    private(set) var lastWindow: DetectorWindow?
 
    private let store: PrayerStore
    private var detector: PrayerMotionDetector?
    private var graceTimer: Timer?
    private let walkDetector = WalkDetector()
    private let adhan = AdhanPlayer()

    /// The adhan started on the watch: the iPhone's alarm stops (WatchSync).
    var onAdhanStarted: ((Prayer) -> Void)?
    private var day: Date?
    private var reloadPending = false
 
    init(store: PrayerStore) {
        self.store = store
        session.onEnded = { [weak self] in
            guard let self, let prayer = self.activePrayer else { return }
            self.send(.sessionEnded(.now), to: prayer)
        }
    }
 
    // MARK: - Time
 
    /// Call when the app appears, every minute, and from background refresh.
    func tick(now: Date = .now) {
        let isNewDay = day.map { DayKey.of($0) != DayKey.of(now) } ?? true
        if isNewDay {
            // Yesterday's open prayers (Isha) become "not confirmed" before the new day starts.
            for prayer in Prayer.allCases { send(.nextPrayerStarted(now), to: prayer, now: now) }
            setUpDay(now, keepProgress: false)
        }
 
        guard store.isSetUp(), let times else {
            updateScreen(now)
            return
        }
 
        // Fajr to Isha in order, so Asr's end is handled before Maghrib's adhan.
        for prayer in Prayer.allCases {
            guard let flow = flows[prayer], let start = times.windowStart(prayer) else { continue }
 
            if now >= start, flow.phase == .upcoming {
                send(.adhan(start), to: prayer, now: now)
                // The earlier prayers don't wait anymore.
                for earlier in Prayer.allCases where earlier.rawValue < prayer.rawValue {
                    send(.nextPrayerStarted(now), to: earlier, now: now)
                }
            }
            if now >= flow.windowEnd {
                send(.windowEnded(now), to: prayer, now: now)
            }
            if let askTime = flows[prayer]?.nextAskTime, now >= askTime {
                send(.askTime(now), to: prayer, now: now)
            }
        }
        scheduleNextWake(now)
        updateScreen(now)
    }
 
    /// Builds today's flows. With `keepProgress`, prayers already under way keep
    /// where they are, so new settings never restart a prayer's reminders.
    private func setUpDay(_ now: Date, keepProgress: Bool) {
        day = now
        times = store.times(for: now)
        guard let times else {
            flows = [:]
            return
        }
 
        var settings = FlowSettings()
        settings.reminderInterval = store.reminderInterval()
 
        var fresh: [Prayer: PrayerFlow] = [:]
        for prayer in Prayer.allCases {
            guard let start = times.windowStart(prayer), let end = times.windowEnd(prayer) else { continue }
 
            if keepProgress, let old = flows[prayer], old.phase != .upcoming {
                fresh[prayer] = old
                continue
            }

            var flow = PrayerFlow(prayer: prayer, windowStart: start, windowEnd: end, settings: settings)
            // The app was reopened during the day: put back what was saved.
            if case .completed(let at, let source) = store.status(of: prayer, on: now) {
                flow.restoreCompleted(at: at, source: source)
            }
            fresh[prayer] = flow
        }
        flows = fresh
        scheduleDay(now)
    }

    /// Clears every waiting notification, then schedules today's remaining prayers:
    /// each adhan and its reminders, so they come even if the app is never opened.
    /// Prayers already under way get back the reminders of where they are.
    private func scheduleDay(_ now: Date) {
        PrayerNotifications.removeAllPending()
        for (prayer, flow) in flows where !flow.isFinal {
            if flow.phase == .upcoming, flow.windowStart > now {
                PrayerNotifications.scheduleStart(for: prayer, at: flow.windowStart, day: now)
            }
            PrayerNotifications.scheduleAsks(for: prayer, flow.pendingPlan.filter { $0.date > now }, day: now)
        }

        // Tomorrow's Fajr adhan too, in case the app isn't opened after Isha (61 in all, under 64).
        if let tomorrow = DayKey.calendar.date(byAdding: .day, value: 1, to: now),
           let fajr = store.times(for: tomorrow)?.windowStart(.fajr), fajr > now {
            PrayerNotifications.scheduleStart(for: .fajr, at: fajr, day: tomorrow)
        }
    }
 
    /// Asks for Motion & Fitness once, so walking can be noticed after a prayer.
    func requestMotionPermission() {
        walkDetector.requestPermission()
    }

    // MARK: - Buttons
 
    /// "I'm praying", on the adhan screen or a reminder.
    func tapStart(_ prayer: Prayer) {
        // Outside the 30-minute window nothing starts, so the iPhone keeps its reminders.
        let starts = canStartSession(prayer)
        send(.tappedStart(.now), to: prayer)
        if starts { answered(prayer) }
    }

    /// Whether "بصلي" is offered now: only in the first 30 minutes after the adhan.
    func canStartSession(_ prayer: Prayer, now: Date = .now) -> Bool {
        flows[prayer]?.canStartSession(at: now) ?? false
    }

    func remindLater(_ prayer: Prayer) {
        send(.remindLater(.now), to: prayer)
        answered(prayer)
        reminderNotice = ReminderNotice(prayer: prayer, minutes: Int(store.reminderInterval() / 60))
        updateScreen(.now)
    }
 
    func dismissReminderNotice() {
        reminderNotice = nil
        updateScreen(.now)
    }
 
    /// "Yes" or "no" on any "did you pray?" screen.
    func answer(_ yes: Bool, for prayer: Prayer) {
        send(.answer(yes: yes, .now), to: prayer)
        // "No" is "remind me later": the watch reminds him, so the iPhone doesn't too.
        if !yes { answered(prayer) }
    }

    /// Clears the notification he answered, here and on the iPhone.
    private func answered(_ prayer: Prayer) {
        PrayerNotifications.removeDelivered(prayer, day: day ?? .now)
        onHandled?(prayer)
    }

    /// "بصلي" on the notification: watchOS refuses a session until the app is really on screen.
    private func startWhenActive(_ prayer: Prayer) {
        Task { @MainActor in
            await waitUntilActive()
            tapStart(prayer)
        }
    }

    /// Tapped the first notification: the "حان وقت" screen, with the adhan.
    /// Nothing plays if he taps it late and that screen is already gone.
    private func playAdhanWhenActive(_ prayer: Prayer) {
        Task { @MainActor in
            await waitUntilActive()
            tick()
            guard screen == .prayerTime(prayer) else { return }
            onAdhanStarted?(prayer)
            adhan.play()
        }
    }

    /// 3 seconds at most.
    @MainActor private func waitUntilActive() async {
        for _ in 0..<30 where WKApplication.shared().applicationState != .active {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
 
    /// Tapped a prayer on the home screen.
    func tapInToday(_ prayer: Prayer) {
        send(.tappedInToday(.now), to: prayer)
    }
 
    /// Tapped the ring during a session: asks "did you pray?" without waiting.
    func tapSession(_ prayer: Prayer) {
        send(.tappedSession(.now), to: prayer)
    }

    /// After the ✓ screen.
    func dismissFinished() {
        justFinished = nil
        updateScreen(.now)
    }
 
    // MARK: - From outside
 
    /// A ✓ was added or removed on the iPhone (WatchSync). It's already in the store.
    func changedOnPhone(_ prayer: Prayer, to status: PrayerStatus, now: Date = .now) {
        if status.isCompleted { PrayerNotifications.cancel(prayer, day: now) }

        // Woken in the background with no day set up yet: build it from the store.
        guard flows[prayer] != nil, let day, DayKey.of(day) == DayKey.of(now) else {
            tick(now: now)
            return
        }
        switch status {
        case .completed(let at, _):
            send(.savedOnPhone(at), to: prayer, now: now)
        case .pending:
            if justFinished == prayer { justFinished = nil }
            send(.removedOnPhone(now), to: prayer, now: now)
        case .notConfirmed:
            break
        }
    }

    /// Whether a reminder about this prayer is still useful.
    func shouldShowReminder(_ prayer: Prayer) -> Bool {
        guard let flow = flows[prayer] else { return true }
        return !flow.inSession && !flow.isFinal
    }
 
    /// New settings or times from the iPhone (WatchSync).
    /// Waits for a running session to end, so it never cuts a prayer in the middle.
    func reloadDay() {
        guard activePrayer == nil else {
            reloadPending = true
            return
        }
        reloadPending = false
        setUpDay(.now, keepProgress: true)
        tick()
    }
 
    // MARK: - Test screen
 
    /// The test screen can restart the times only with the fake store (no iPhone).
    var canRestartTimes: Bool { store is MockStore }
 
    /// Test screen: starts again from zero, with the first prayer `seconds` from now.
    func restartTest(firstPrayerIn seconds: TimeInterval) {
        guard let mock = store as? MockStore else { return }
        mock.restart(firstPrayerIn: seconds)
 
        session.stop()
        detector?.stop()
        detector = nil
        activePrayer = nil
        walkDetector.stop()
        graceTimer?.invalidate()
        graceTimer = nil
        justFinished = nil
        reminderNotice = nil
        for prayer in Prayer.allCases { PrayerNotifications.cancel(prayer, day: day ?? .now) }

        setUpDay(.now, keepProgress: false)
        tick()
    }

    /// A notification or one of its buttons was tapped (NotificationActions).
    func handleNotification(_ action: PrayerNotifications.Action, prayer: Prayer) {
        tick()
        switch action {
        case .open:  break   // tick() already shows the right screen
        case .openAdhan: playAdhanWhenActive(prayer)
        case .yes:   answer(true, for: prayer)
        case .no:    answer(false, for: prayer)
        case .start: startWhenActive(prayer)
        case .later:
            // No "I'll remind you" screen: the app isn't open.
            send(.remindLater(.now), to: prayer)
            answered(prayer)
        }
    }
 
    // MARK: - Running the flow
 
    func send(_ event: PrayerEvent, to prayer: Prayer, now: Date = .now) {
        guard var flow = flows[prayer] else { return }
        let wasCompleted = { if case .completed = flow.phase { true } else { false } }()
 
        let effects = flow.handle(event)
        flows[prayer] = flow
        effects.forEach { run($0, for: prayer) }
 
        // Saved on the watch: show the ✓ screen. Not for saves from the iPhone.
        if !wasCompleted, case .completed(_, let source) = flow.phase, source != .fromPhone {
            justFinished = prayer
            WKInterfaceDevice.current().play(.success)
        }
        updateScreen(now)
    }
 
    private func run(_ effect: PrayerEffect, for prayer: Prayer) {
        switch effect {
        case .notifyStart:
            break   // already scheduled in setUpDay
 
        case .scheduleAsk(let at, let reason):
            // This reminder and all the ones after it, in case the app is asleep then.
            // Ones already due were shown by the earlier plan, so they're left out.
            guard let flow = flows[prayer] else { return }
            let plan = flow.reminderPlan(first: at, reason: reason).filter { $0.date > .now }
            PrayerNotifications.scheduleAsks(for: prayer, plan, day: day ?? .now)

        case .cancelAsk:
            PrayerNotifications.cancel(prayer, [.ask], day: day ?? .now)

        case .startSession:
            startSession(for: prayer)
 
        case .stopSession:
            session.stop()
            detector?.stop()
            detector = nil
            activePrayer = nil
            if reloadPending { DispatchQueue.main.async { self.reloadDay() } }
 
        case .scheduleGrace(let at):
            // Walking away ends the wait early.
            walkDetector.onWalking = { [weak self] in self?.send(.walkingDetected(.now), to: prayer) }
            walkDetector.start()
            graceTimer?.invalidate()
            graceTimer = Timer.scheduledTimer(withTimeInterval: max(0, at.timeIntervalSinceNow), repeats: false) { [weak self] _ in
                guard let self else { return }
                let stillPraying = self.detector?.isPrayingNow ?? false
                self.send(.graceElapsed(moreMotion: stillPraying, .now), to: prayer)
            }
 
        case .cancelGrace:
            walkDetector.stop()
            graceTimer?.invalidate()
            graceTimer = nil
 
        case .ask, .askDetected:
            walkDetector.stop()
            WKInterfaceDevice.current().play(.notification)
 
        case .save(let status):
            // `day`, not now: at midnight yesterday's Isha is saved under yesterday.
            store.save(status, for: prayer, on: day ?? .now)   // the store sends it to the iPhone
            if case .completed = status { PrayerNotifications.cancel(prayer, day: day ?? .now) }
        }
    }
 
    private func startSession(for prayer: Prayer) {
        activePrayer = prayer
        session.start()
 
        // Both callbacks already arrive on the main thread.
        let newDetector = PrayerMotionDetector(prayer: prayer)
        newDetector.onPrayerDetected = { [weak self] time in
            self?.send(.liveEndDetected(time), to: prayer)
        }
        newDetector.onWindowResult = { [weak self] label, probability, inPrayer in
            guard let self else { return }
            self.lastWindow = DetectorWindow(label: label, probability: probability, inPrayer: inPrayer,
                                             number: (self.lastWindow?.number ?? 0) + 1)
        }
        lastWindow = nil
        newDetector.start()
        detector = newDetector
    }
 
    // MARK: - Helpers
 
    /// Asks watchOS to wake the app at the next moment something can change.
    private func scheduleNextWake(_ now: Date) {
        var moments: [Date] = []
        for (prayer, flow) in flows {
            if let askTime = flow.nextAskTime { moments.append(askTime) }
            if !flow.isFinal { moments.append(flow.windowEnd) }
            if flow.phase == .upcoming, let start = times?.windowStart(prayer) { moments.append(start) }
        }
        guard let next = moments.filter({ $0 > now }).min() else { return }
        WKApplication.shared().scheduleBackgroundRefresh(withPreferredDate: next,
                                                         userInfo: Self.refreshID as NSString) { _ in }
    }
 
    private func updateScreen(_ now: Date) {
        // He answered, or the screen changed: the adhan stops with it.
        defer { if case .prayerTime = screen {} else { adhan.stop() } }
        guard let times else {
            screen = store.isSetUp() ? .today : .setupOnPhone
            return
        }
        screen = WatchScreenResolver.resolve(isSetUp: store.isSetUp(),
                                             times: times,
                                             flows: flows,
                                             justFinished: justFinished,
                                             reminderNotice: reminderNotice,
                                             now: now)
    }
 
    // MARK: - Home screen and watch-face button
 
    var todayItems: [TodayItem] {
        guard let times else { return [] }
        return TodaySummary.items(times: times, flows: flows, now: .now)
    }
 
    var prayedCount: Int {
        TodaySummary.prayedCount(flows)
    }
 
    func didIPray(now: Date = .now) -> DidIPrayAnswer {
        guard let times else { return .noPrayerYet }
        return TodaySummary.didIPray(times: times, flows: flows, now: now)
    }
}
 
