//
//  ContentView.swift
//  WaThakkir Watch App
//
//  TEMPORARY test screen: plain buttons to try the logic.
//  The UI teammate replaces it with the real designed screens.
//

import SwiftUI

struct ContentView: View {
    @Environment(PrayerViewModel.self) private var viewModel

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                switch viewModel.screen {
                case .setupOnPhone:
                    Text("جهّز التطبيق في جوالك")

                case .prayerTime(let prayer):
                    Text("حان وقت \(prayer.arabicName)")
                    Button("بصلي") { viewModel.tapStart(prayer) }
                    Button("ذكّرني لاحقًا") { viewModel.remindLater(prayer) }

                case .reminderSet(_, let minutes):
                    Text("بذكّرك بعد \(minutes) دقيقة")
                    Button("تمام") { viewModel.dismissReminderNotice() }

                case .inSession(let prayer):
                    Text("جلسة \(prayer.arabicName)")
                    ProgressView(value: viewModel.session.ringProgress())

                case .confirmDetected(let prayer, let at):
                    Text("رصدنا صلاة \(at.formatted(date: .omitted, time: .shortened))")
                    Text("صليت \(prayer.arabicName)؟")
                    yesNo(prayer)

                case .confirm(let prayer, let reason):
                    Text("صليت \(prayer.arabicName)؟")
                    Text(String(describing: reason)).font(.footnote).foregroundStyle(.secondary)
                    if reason == .last { Text(PrayerNotifications.lastReminderLine(for: prayer)).font(.footnote) }
                    yesNo(prayer)

                case .sessionFinished(let prayer):
                    Text("✓ صليت \(prayer.arabicName)، تقبّل الله")
                    Button("تمام") { viewModel.dismissFinished() }

                case .prayed, .next, .today:
                    home
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private func yesNo(_ prayer: Prayer) -> some View {
        HStack {
            Button("نعم") { viewModel.answer(true, for: prayer) }
            Button("لا") { viewModel.answer(false, for: prayer) }
        }
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("صلاتي: \(viewModel.prayedCount) من ٥").font(.headline)
            ForEach(viewModel.todayItems) { item in
                Button { viewModel.tapInToday(item.prayer) } label: {
                    HStack {
                        Text(item.prayer.arabicName)
                        Spacer()
                        Text(markText(item.mark)).font(.footnote)
                    }
                }
            }
        }
    }

    private func markText(_ mark: TodayMark) -> String {
        switch mark {
        case .done(let at): "✓ " + at.formatted(date: .omitted, time: .shortened)
        case .notConfirmed: "غير مؤكدة"
        case .now: "الآن"
        case .next(let at): at.formatted(date: .omitted, time: .shortened)
        case .later: "لاحقًا"
        }
    }
}
