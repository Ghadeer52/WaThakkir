import SwiftUI

// MARK: - City Picker View

struct CityPickerView: View {

    @Environment(\.dismiss)
    private var dismiss

    @State private var searchText = ""

    let selectedCityID: String

    let onSelect: (PrayerCity) -> Void

    // MARK: - Colors

    private let gold = Color(
        red: 1,
        green: 0.85,
        blue: 0.52
    )

    // MARK: - Major Cities

    private let majorCityIDs = [

        "sa-riyadh",

        "sa-jeddah",

        "sa-makkah",

        "sa-madinah",

        "sa-dammam",

        "sa-locality-31", // الخبر

        "sa-locality-5",  // الطائف

        "sa-locality-15"  // أبها
    ]

    // MARK: - Major City Results

    private var majorCities: [PrayerCity.Place] {

        majorCityIDs.compactMap { id in

            PrayerCity.places.first {

                $0.id == id
            }
        }
    }

    // MARK: - Administrative Regions

    private let regions = [

        "منطقة الرياض",

        "منطقة مكة المكرمة",

        "منطقة المدينة المنورة",

        "المنطقة الشرقية",

        "منطقة القصيم",

        "منطقة عسير",

        "منطقة تبوك",

        "منطقة حائل",

        "منطقة الحدود الشمالية",

        "منطقة جازان",

        "منطقة نجران",

        "منطقة الباحة",

        "منطقة الجوف"
    ]

    // MARK: - Search Results

    private var searchResults: [PrayerCity.Place] {

        PrayerCity.results(for: searchText)
    }

    // MARK: - Main Interface

    var body: some View {

        NavigationStack {

            List {

                if searchText.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty {

                    // MARK: Major Cities

                    Section {

                        ForEach(majorCities) { place in

                            cityRow(
                                place,
                                showRegion: false
                            )
                        }

                    } header: {

                        sectionTitle("مدن رئيسية")
                    }

                    // MARK: Browse Regions

                    Section {

                        ForEach(
                            regions,
                            id: \.self
                        ) { region in

                            NavigationLink {

                                RegionCitiesView(

                                    region: region,

                                    selectedCityID: selectedCityID

                                ) { city in

                                    onSelect(city)

                                    dismiss()
                                }

                            } label: {

                                HStack {

                                    Text(region)

                                        .font(
                                            .system(size: 17)
                                        )

                                    Spacer()
                                }

                                .padding(.vertical, 5)
                            }
                        }

                    } header: {

                        sectionTitle("تصفّح حسب المنطقة")
                    }

                } else {

                    // MARK: Search Results

                    Section {

                        ForEach(searchResults) { place in

                            cityRow(
                                place,
                                showRegion: true
                            )
                        }

                    } header: {

                        sectionTitle("نتائج البحث")
                    }
                }
            }

            .listStyle(.insetGrouped)

            .navigationTitle("اختيار المدينة")

            .navigationBarTitleDisplayMode(.inline)

            // MARK: - Search Bar

            .searchable(

                text: $searchText,

                placement: .navigationBarDrawer(
                    displayMode: .always
                ),

                prompt: "ابحث عن مدينة أو قرية أو منطقة"
            )

            // MARK: - Empty Results

            .overlay {

                if PrayerCity.places.isEmpty {

                    ContentUnavailableView(

                        "تعذر تحميل المدن",

                        systemImage: "map",

                        description: Text(
                            "يرجى التحقق من ملف المدن"
                        )
                    )

                } else if !searchText.isEmpty &&
                            searchResults.isEmpty {

                    ContentUnavailableView(

                        "لا توجد نتائج",

                        systemImage: "magnifyingglass",

                        description: Text(
                            "جرّب البحث باسم مدينة أخرى"
                        )
                    )
                }
            }

            // MARK: - Close Button

            .toolbar {

                ToolbarItem(
                    placement: .cancellationAction
                ) {

                    Button("إغلاق") {

                        dismiss()
                    }

                    .foregroundStyle(gold)
                }
            }
        }

        .environment(
            \.layoutDirection,
            .rightToLeft
        )

        .environment(
            \.locale,
            Locale(identifier: "ar_SA")
        )

        .preferredColorScheme(.dark)

        .tint(gold)
    }

    // MARK: - City Row

    private func cityRow(
        _ place: PrayerCity.Place,
        showRegion: Bool
    ) -> some View {

        Button {

            onSelect(place.city)

            dismiss()

        } label: {

            HStack {

                VStack(
                    alignment: .leading,
                    spacing: 4
                ) {

                    Text(place.city.nameAr)

                        .font(
                            .system(
                                size: 17,
                                weight: .medium
                            )
                        )

                        .foregroundStyle(.primary)

                    if showRegion {

                        Text(place.detail)

                            .font(.caption)

                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if selectedCityID == place.id {

                    Image(systemName: "checkmark")

                        .font(
                            .system(
                                size: 16,
                                weight: .semibold
                            )
                        )

                        .foregroundStyle(gold)
                }
            }

            .padding(.vertical, 5)

            .contentShape(Rectangle())
        }

        .buttonStyle(.plain)
    }

    // MARK: - Section Title

    private func sectionTitle(
        _ title: String
    ) -> some View {

        Text(title)

            .font(
                .system(
                    size: 15,
                    weight: .semibold
                )
            )

            .foregroundStyle(gold)

            .textCase(nil)

            .frame(
                maxWidth: .infinity,
                alignment: .leading
            )
    }
}

// MARK: - Region Cities View

private struct RegionCitiesView: View {

    @State private var searchText = ""

    let region: String

    let selectedCityID: String

    let onSelect: (PrayerCity) -> Void

    // MARK: - Colors

    private let gold = Color(
        red: 1,
        green: 0.85,
        blue: 0.52
    )

    // MARK: - Prominent Regional Cities

    private var prominentIDs: [String] {

        switch region {

        case "منطقة الرياض":

            return [
                "sa-riyadh",
                "sa-locality-24"
            ]

        case "منطقة مكة المكرمة":

            return [
                "sa-makkah",
                "sa-jeddah",
                "sa-locality-5"
            ]

        case "منطقة المدينة المنورة":

            return [
                "sa-madinah"
            ]

        case "المنطقة الشرقية":

            return [
                "sa-dammam",
                "sa-locality-31",
                "sa-locality-12",
                "sa-locality-47"
            ]

        case "منطقة القصيم":

            return [
                "sa-locality-11"
            ]

        case "منطقة عسير":

            return [
                "sa-locality-15",
                "sa-locality-62"
            ]

        case "منطقة تبوك":

            return [
                "sa-locality-1"
            ]

        case "منطقة حائل":

            return [
                "sa-locality-10"
            ]

        case "منطقة الحدود الشمالية":

            return [
                "sa-locality-2213"
            ]

        case "منطقة جازان":

            return [
                "sa-locality-17"
            ]

        case "منطقة نجران":

            return [
                "sa-locality-3417"
            ]

        case "منطقة الباحة":

            return [
                "sa-locality-1542"
            ]

        case "منطقة الجوف":

            return [
                "sa-locality-2237"
            ]

        default:

            return []
        }
    }

    // MARK: - Region Cities

    private var cities: [PrayerCity.Place] {

        let query = PrayerCity.normalized(searchText)

        return PrayerCity.places.filter { place in

            guard place.region == region else {

                return false
            }

            if query.isEmpty {

                return true
            }

            return PrayerCity.normalized(
                place.city.nameAr
            ).contains(query)

            || PrayerCity.normalized(
                place.city.nameEn
            ).contains(query)
        }
    }

    // MARK: - Major Cities

    private var majorCities: [PrayerCity.Place] {

        let available = cities

        return prominentIDs.compactMap { id in

            available.first {

                $0.id == id
            }
        }
    }

    // MARK: - Remaining Cities and Villages

    private var remainingCities: [PrayerCity.Place] {

        let prominent = Set(prominentIDs)

        return cities.filter {

            !prominent.contains($0.id)
        }
    }

    // MARK: - Regional Interface

    var body: some View {

        List {

            if searchText.isEmpty {

                if !majorCities.isEmpty {

                    Section {

                        ForEach(majorCities) { place in

                            cityRow(place)
                        }

                    } header: {

                        sectionTitle("مدن رئيسية")
                    }
                }

                if !remainingCities.isEmpty {

                    Section {

                        ForEach(remainingCities) { place in

                            cityRow(place)
                        }

                    } header: {

                        sectionTitle("المدن والقرى")
                    }
                }

            } else {

                Section {

                    ForEach(cities) { place in

                        cityRow(place)
                    }

                } header: {

                    sectionTitle("نتائج البحث")
                }
            }
        }

        .listStyle(.insetGrouped)

        .navigationTitle(region)

        .navigationBarTitleDisplayMode(.inline)

        .searchable(

            text: $searchText,

            placement: .navigationBarDrawer(
                displayMode: .always
            ),

            prompt: "ابحث داخل المنطقة"
        )

        .overlay {

            if cities.isEmpty {

                ContentUnavailableView(

                    "لا توجد نتائج",

                    systemImage: "magnifyingglass",

                    description: Text(
                        "جرّب البحث باسم آخر"
                    )
                )
            }
        }

        .environment(
            \.layoutDirection,
            .rightToLeft
        )

        .tint(gold)
    }

    // MARK: - Regional City Row

    private func cityRow(
        _ place: PrayerCity.Place
    ) -> some View {

        Button {

            onSelect(place.city)

        } label: {

            HStack {

                VStack(
                    alignment: .leading,
                    spacing: 4
                ) {

                    Text(place.city.nameAr)

                        .font(
                            .system(
                                size: 17,
                                weight: .medium
                            )
                        )

                        .foregroundStyle(.primary)

                    if place.detail != place.region {

                        Text(place.detail)

                            .font(.caption)

                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if selectedCityID == place.id {

                    Image(systemName: "checkmark")

                        .foregroundStyle(gold)
                }
            }

            .padding(.vertical, 5)

            .contentShape(Rectangle())
        }

        .buttonStyle(.plain)
    }

    // MARK: - Section Title

    private func sectionTitle(
        _ title: String
    ) -> some View {

        Text(title)

            .font(
                .system(
                    size: 15,
                    weight: .semibold
                )
            )

            .foregroundStyle(gold)

            .textCase(nil)

            .frame(
                maxWidth: .infinity,
                alignment: .leading
            )
    }
}

// MARK: - Preview

#Preview {

    CityPickerView(

        selectedCityID: "sa-riyadh"

    ) { city in

        print(city.nameAr)
    }
}
