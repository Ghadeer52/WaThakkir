import SwiftUI
import MapKit

struct CityPickerView: View {
    let selectedName: String
    let onSelect: (City) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = CitySearchViewModel()

    var body: some View {
        List(search.results, id: \.self) { result in
            Button {
                Task {
                    if let city = await search.city(from: result) {
                        onSelect(city)
                        dismiss()
                    }
                }
            } label: {
                HStack {
                    VStack(alignment: .leading) {
                        Text(result.title)
                        Text(result.subtitle)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if result.title == selectedName {
                        Image(systemName: "checkmark")
                            .foregroundStyle(Color(.appYellow))
                    }
                }
            }
            .foregroundStyle(.primary)
        }
        .overlay {
            if search.query.isEmpty {
                ContentUnavailableView("ابحث عن مدينتك",
                                       systemImage: "magnifyingglass")
                                       }
            else if search.results.isEmpty {
                ContentUnavailableView.search(text: search.query)
            }
        }
        .scrollContentBackground(.hidden)
        .searchable(text: $search.query,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "ابحث ")
        .navigationTitle("اختيار المدينة")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        CityPickerView(selectedName: "الرياض") { _ in }
    }
    .environment(\.layoutDirection, .rightToLeft)
    .preferredColorScheme(.dark)
}
