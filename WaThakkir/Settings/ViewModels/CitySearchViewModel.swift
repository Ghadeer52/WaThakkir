import Foundation
import MapKit
import Observation

@Observable
final class CitySearchViewModel: NSObject, MKLocalSearchCompleterDelegate {
    // اللي يكتبه المستخدم. كل ما يتغير نرسله لـ Apple
    var query = "" {
        didSet { completer.queryFragment = query }
    }
    // الاقتراحات اللي ترجع من Apple
    var results: [MKLocalSearchCompletion] = []

    @ObservationIgnored private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = .address
        completer.addressFilter = MKAddressFilter(including: .locality)   // مدن بس
    }

    // Apple ترجّع اقتراحات جديدة
    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        results = completer.results
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        results = []
    }

    // لما يختار مدينة: نسأل Apple عن مكانها بالضبط
    func city(from completion: MKLocalSearchCompletion) async -> City? {
        let request = MKLocalSearch.Request(completion: completion)
        guard let response = try? await MKLocalSearch(request: request).start(),
              let item = response.mapItems.first else { return nil }

        let coordinate = item.location.coordinate
        return City(name: completion.title,
                    country: completion.subtitle,
                    latitude: coordinate.latitude,
                    longitude: coordinate.longitude)
    }
}
