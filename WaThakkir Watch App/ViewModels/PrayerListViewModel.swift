import SwiftUI

/// Holds the five daily prayers and updates their statuses.
@Observable
final class PrayerListViewModel {
    // Mock data. TODO: replace with real prayer times and the prayer log.
    var prayers = [
        Prayer(name: "الفجر", time: "٥:١٥", status: .done),
        Prayer(name: "الظهر", time: "١١:٥٦", status: .done),
        Prayer(name: "العصر", time: "٢:٤٩", status: .now),
        Prayer(name: "المغرب", time: "٥:١٢", status: .upcoming),
        Prayer(name: "العشاء", time: "٦:٤٢", status: .upcoming)
    ]

    func markCurrentPrayed() {
        guard let index = prayers.firstIndex(where: { $0.status == .now }) else { return }
        prayers[index].status = .done
        if index + 1 < prayers.count {
            prayers[index + 1].status = .next
        }
    }

    func beginNextPrayer() {
        let current = prayers.firstIndex { $0.status == .now }
        let following = current.map { $0 + 1 } ?? prayers.firstIndex { $0.status == .next }
        guard let following, following < prayers.count else { return }
        if let current {
            prayers[current].status = .missed
        }
        prayers[following].status = .now
    }

    var title: String {
        let arabic = Locale(identifier: "ar_SA")
        let done = prayers.filter { $0.status == .done }.count
        return "صلاتي \(done.formatted(.number.locale(arabic))) من \(prayers.count.formatted(.number.locale(arabic)))"
    }
}
