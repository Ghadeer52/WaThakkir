//
//  TestView.swift
//  WaThakkir Watch App
//
//  Test menu on the watch, opened from the main screen while
//  `PrayerViewModel.showDetectorDebug` is on. English on purpose: it is for us, not for users.
//
//  - Times: restart with the first prayer in 10 seconds or 1 minute (fake store only)
//  - Prayers: tap one to send the adhan, a reminder, the end of the time... right now
//  - Model: run the motion model alone and watch what it says
//

import SwiftUI

// MARK: - Menu

struct TestView: View {
    @Environment(PrayerViewModel.self) private var viewModel
    @Binding var isPresented: Bool

    var body: some View {
        List {
            Section("Model") {
                NavigationLink("Test the model") { ModelTestView() }
            }

            if viewModel.canRestartTimes {
                Section("Times") {
                    Button("Restart: first prayer in 10 s") { restart(in: 10) }
                    Button("Restart: first prayer in 1 min") { restart(in: 60) }
                }
            }

            Section("Prayers") {
                ForEach(Prayer.allCases) { prayer in
                    NavigationLink {
                        PrayerTestView(prayer: prayer, isPresented: $isPresented)
                    } label: {
                        row(prayer)
                    }
                }
            }
        }
        .navigationTitle("Test")
        .environment(\.layoutDirection, .leftToRight)
    }

    private func row(_ prayer: Prayer) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(prayer.arabicName)
            if let window = viewModel.times?.windows[prayer] {
                Text("\(window.start.formatted(date: .omitted, time: .standard)) – \(window.end.formatted(date: .omitted, time: .standard))")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Text(viewModel.flows[prayer]?.phase.testText ?? "no times")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    private func restart(in seconds: TimeInterval) {
        viewModel.restartTest(firstPrayerIn: seconds)
        isPresented = false
    }
}

// MARK: - One prayer

/// Events for one prayer. After each one the menu closes, to show the screen it caused.
struct PrayerTestView: View {
    let prayer: Prayer
    @Binding var isPresented: Bool
    @Environment(PrayerViewModel.self) private var viewModel

    var body: some View {
        List {
            Section(viewModel.flows[prayer]?.phase.testText ?? "no times") {
                action("Adhan now") { viewModel.testAdhan(prayer) }
                action("Ask \"did you pray?\" now") { viewModel.testAskNow(prayer) }
                action("I'm praying (start session)") { viewModel.tapStart(prayer) }
                action("Model saw the prayer end") { viewModel.testPrayerEnded(prayer) }
                action("Skip the 5-minute wait") { viewModel.testSkipWait(prayer) }
                action("He walked away") { viewModel.testWalking(prayer) }
                action("Time is over") { viewModel.testEndOfTime(prayer) }
            }
        }
        .navigationTitle(prayer.arabicName)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func action(_ title: String, _ run: @escaping () -> Void) -> some View {
        Button(title) {
            run()
            isPresented = false
        }
    }
}

// MARK: - The model alone

/// Runs the motion detector by itself, with no prayer and no session.
@Observable
final class ModelTester {
    private(set) var isRunning = false
    private(set) var window: DetectorWindow?
    private(set) var detected: [Date] = []

    /// Which prayer's rule to count with. Change it before Start.
    var prayer: Prayer = .dhuhr

    /// The last windows, oldest first: true = Praying. Shown as a row of dots.
    private(set) var history: [Bool] = []
    static let historyLength = 24

    private var detector: PrayerMotionDetector?

    /// Keeps the app running with the screen off, so you can walk or pray normally.
    private let session = PrayerSessionManager()

    var prayingCount: Int { history.filter { $0 }.count }

    func start() {
        guard !isRunning else { return }
        let newDetector = PrayerMotionDetector(prayer: prayer)
        newDetector.onWindowResult = { [weak self] label, probability, inPrayer in
            guard let self else { return }
            let number = (self.window?.number ?? 0) + 1
            self.window = DetectorWindow(label: label, probability: probability, inPrayer: inPrayer,
                                         number: number)
            self.history.append(label == "Praying")
            if self.history.count > Self.historyLength { self.history.removeFirst() }
            // Also in the Xcode console, when running from the Mac.
            print(String(format: "Model #%d: %@ p=%.2f%@", number, label, probability,
                         inPrayer ? " (counting)" : ""))
        }
        newDetector.onPrayerDetected = { [weak self] end in
            self?.detected.append(end)
            print("Model: prayer counted at \(end.formatted(date: .omitted, time: .standard))")
        }
        window = nil
        detected = []
        history = []
        session.onEnded = { [weak self] in self?.stop() }
        session.start()
        newDetector.start()
        detector = newDetector
        isRunning = true
    }

    func stop() {
        detector?.stop()
        detector = nil
        session.stop()
        isRunning = false
    }
}

struct ModelTestView: View {
    @Environment(PrayerViewModel.self) private var viewModel
    @State private var tester = ModelTester()

    private var sessionRunning: Bool { viewModel.activePrayer != nil }

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Button(tester.isRunning ? "Stop" : "Start") {
                    tester.isRunning ? tester.stop() : tester.start()
                }
                .disabled(sessionRunning)

                if !tester.isRunning {
                    Picker("Prayer", selection: $tester.prayer) {
                        ForEach(Prayer.allCases) { prayer in
                            Text(prayer.arabicName).tag(prayer)
                        }
                    }
                    .pickerStyle(.navigationLink)
                }

                if sessionRunning {
                    Text("A prayer session is running")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else if tester.isRunning {
                    result
                } else {
                    Text("Tap Start, then pray or walk as normal. One answer every 5 seconds.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Model")
        .environment(\.layoutDirection, .leftToRight)
        .onDisappear { tester.stop() }
    }

    @ViewBuilder
    private var result: some View {
        if let window = tester.window {
            Text(window.label)
                .font(.headline)
                .foregroundStyle(window.label == "Praying" ? .green : .primary)
            Text(String(format: "p(Praying) %.2f · #%d", window.probability, window.number))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Text(window.inPrayer ? "counting" : "no movement yet")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            // One dot per 5-second window, oldest on the left: green = Praying.
            HStack(spacing: 3) {
                ForEach(Array(tester.history.enumerated()), id: \.offset) { _, praying in
                    Circle()
                        .fill(praying ? Color.green : Color.gray.opacity(0.5))
                        .frame(width: 6, height: 6)
                }
            }
            Text("Praying \(tester.prayingCount) of \(tester.history.count) windows")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        } else {
            Text("waiting for the first window…")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }

        Text("Prayers counted: \(tester.detected.count)")
            .font(.footnote)
        if let last = tester.detected.last {
            Text("last: \(last.formatted(date: .omitted, time: .standard))")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }
}
