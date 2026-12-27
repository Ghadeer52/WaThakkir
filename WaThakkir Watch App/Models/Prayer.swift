import Foundation

/// A single daily prayer and its current status.
struct Prayer: Identifiable {
    enum Status {
        case done
        case now
        case next
        case upcoming
        case missed
    }

    let id = UUID()
    let name: String
    let time: String
    var status: Status
}
