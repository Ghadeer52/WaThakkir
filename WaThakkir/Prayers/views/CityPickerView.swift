import SwiftUI

// MARK: - City Picker View

@MainActor
struct CityPickerView: View {

    @Environment(\.dismiss)
    private var dismiss

    @State private var searchText = ""

    let selectedCityID: String

    let onSelect: (PrayerCity) -> Void

    // MARK: - Language

    private let language = DemoLanguage.shared

    // MARK: - Colors

    private let gold = Color(
        red: 1,
        green: 0.85,
        blue: 0.52
    )

    // MARK: - Language Helper

    private func t(
        _ arabic: String,
        _ english: String
    ) -> String {

        language.text(arabic, english)
    }

    // MARK: - Major Cities

    private let majorCityIDs = [

        "sa-riyadh",
        "sa-jeddah",
        "sa-makkah",
        "sa-madinah",
        "sa-dammam",
        "sa-locality-31",
        "sa-locality-5",
        "sa-locality-15"
    ]

    // MARK: - Major City Results

    private var majorCities: [PrayerCity.Place] {

        majorCityIDs.compactMap { id in

            PrayerCity.places.first {

                $0.id == id
            }
        }
    }

    // MARK: - Saudi Regions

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

    // MARK: - Search Query

    private var query: String {

        searchText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }

    // MARK: - Search Results

    private var searchResults: [PrayerCity.Place] {

        let normalizedQuery =
            PrayerCity.normalized(query)

        guard !normalizedQuery.isEmpty else {
            return []
        }

        // Preserve existing Arabic and English
        // city search behavior.

        let existingResults =
            PrayerCity.results(for: query)

        let existingIDs = Set(
            existingResults.map(\.id)
        )

        // Include English region names.

        let matchingRegions = Set(

            regions.filter { region in

                let englishRegion =
                    CityDisplay.englishRegion(region)

                return PrayerCity.normalized(
                    englishRegion
                )
                .contains(normalizedQuery)
            }
        )

        let additionalResults =
            PrayerCity.places.filter { place in

                !existingIDs.contains(place.id) &&
                matchingRegions.contains(place.region)
            }

        return existingResults + additionalResults
    }

    // MARK: - Main Interface

    var body: some View {

        NavigationStack {

            List {

                if query.isEmpty {

                    // MARK: Major Cities

                    Section {

                        ForEach(majorCities) { place in

                            cityRow(
                                place,
                                showRegion: false
                            )
                        }

                    } header: {

                        sectionTitle(
                            t(
                                "مدن رئيسية",
                                "Major Cities"
                            )
                        )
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

                            .onAppear { PhoneVoice.play(PhoneVoice.line(CityDisplay.regionName(
                                            region,
                                            english: language.isEnglish
                                        ))) }
} label: {

                                HStack {

                                    Text(
                                        verbatim: CityDisplay.regionName(
                                            region,
                                            english: language.isEnglish
                                        )
                                    )
                                    .font(.body)

                                    Spacer()
                                }
                                .padding(.vertical, 5)
                            }
                        }

                    } header: {

                        sectionTitle(
                            t(
                                "تصفّح حسب المنطقة",
                                "Browse by Region"
                            )
                        )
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

                        sectionTitle(
                            t(
                                "نتائج البحث",
                                "Search Results"
                            )
                        )
                    }
                }
            }
            .listStyle(.insetGrouped)

            .navigationTitle(
                t(
                    "اختيار المدينة",
                    "Choose a City"
                )
            )

            .navigationBarTitleDisplayMode(.inline)

            // MARK: Search Bar

            .searchable(
                text: $searchText,
                placement: .navigationBarDrawer(
                    displayMode: .always
                ),
                prompt: Text(
                    t(
                        "ابحث عن مدينة أو قرية أو منطقة",
                        "Search cities, villages or regions"
                    )
                )
            )

            // MARK: Empty Results

            .overlay {

                if PrayerCity.places.isEmpty {

                    ContentUnavailableView {

                        Label(
                            t(
                                "تعذر تحميل المدن",
                                "Unable to Load Cities"
                            ),
                            systemImage: "map"
                        )
                        .speaks(t(
                                "تعذر تحميل المدن",
                                "Unable to Load Cities"
                            ))

                    } description: {

                        Text(
                            t(
                                "يرجى التحقق من ملف المدن",
                                "Please check the city database."
                            )
                        )
                        .speaks(t(
                                "يرجى التحقق من ملف المدن",
                                "Please check the city database."
                            ))
                    }

                } else if !query.isEmpty &&
                            searchResults.isEmpty {

                    ContentUnavailableView {

                        Label(
                            t(
                                "لا توجد نتائج",
                                "No Results"
                            ),
                            systemImage: "magnifyingglass"
                        )
                        .speaks(t(
                                "لا توجد نتائج",
                                "No Results"
                            ))

                    } description: {

                        Text(
                            t(
                                "جرّب البحث باسم مدينة أخرى",
                                "Try searching for another city."
                            )
                        )
                        .speaks(t(
                                "جرّب البحث باسم مدينة أخرى",
                                "Try searching for another city."
                            ))
                    }
                }
            }

            // MARK: Close Button

            .toolbar {

                ToolbarItem(
                    placement: .cancellationAction
                ) {

                    Button {
                        PhoneVoice.play(PhoneVoice.line("إغلاق"))


                        dismiss()

                    } label: {

                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(
                        Text(
                            t(
                                "إغلاق",
                                "Close"
                            )
                        )
                    )
                }
            }
        }
        .demoLanguageEnvironment(language)
        .preferredColorScheme(.dark)
    }

    // MARK: - City Row

    private func cityRow(
        _ place: PrayerCity.Place,
        showRegion: Bool
    ) -> some View {

        Button {
            PhoneVoice.play(PhoneVoice.line(CityDisplay.cityName(
                            place.city,
                            english: language.isEnglish
                        )) + PhoneVoice.line(CityDisplay.detail(
                                place,
                                english: language.isEnglish
                            )))


            onSelect(place.city)

            dismiss()

        } label: {

            HStack {

                VStack(
                    alignment: .leading,
                    spacing: 4
                ) {

                    Text(
                        verbatim: CityDisplay.cityName(
                            place.city,
                            english: language.isEnglish
                        )
                    )
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)

                    if showRegion {

                        Text(
                            verbatim: CityDisplay.detail(
                                place,
                                english: language.isEnglish
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if selectedCityID == place.id {

                    Image(systemName: "checkmark")
                        .accessibilityHidden(true)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(gold)
                }
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        .accessibilityAddTraits(
            selectedCityID == place.id
                ? .isSelected
                : []
        )
    }

    // MARK: - Section Title

    private func sectionTitle(
        _ title: String
    ) -> some View {

        Text(verbatim: title)
        .speaks(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(gold)
            .textCase(nil)
            .frame(
                maxWidth: .infinity,
                alignment: .leading
            )
    }
}

// MARK: - City Display Helpers

private enum CityDisplay {

    // MARK: City Name

    static func cityName(
        _ city: PrayerCity,
        english: Bool
    ) -> String {

        guard english else {
            return city.nameAr
        }

        let name = city.nameEn.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        return name.isEmpty
            ? city.nameAr
            : name
    }

    // MARK: Region Name

    static func regionName(
        _ region: String,
        english: Bool
    ) -> String {

        english
            ? englishRegion(region)
            : region
    }

    // MARK: English Region Names

    static func englishRegion(
        _ region: String
    ) -> String {

        switch region {

        case "منطقة الرياض":

            return "Riyadh Region"

        case "منطقة مكة المكرمة":

            return "Makkah Region"

        case "منطقة المدينة المنورة":

            return "Madinah Region"

        case "المنطقة الشرقية":

            return "Eastern Province"

        case "منطقة القصيم":

            return "Qassim Region"

        case "منطقة عسير":

            return "Asir Region"

        case "منطقة تبوك":

            return "Tabuk Region"

        case "منطقة حائل":

            return "Hail Region"

        case "منطقة الحدود الشمالية":

            return "Northern Borders Region"

        case "منطقة جازان":

            return "Jazan Region"

        case "منطقة نجران":

            return "Najran Region"

        case "منطقة الباحة":

            return "Al Bahah Region"

        case "منطقة الجوف":

            return "Al Jawf Region"

        default:

            return region
        }
    }

    // MARK: City Details

    static func detail(
        _ place: PrayerCity.Place,
        english: Bool
    ) -> String {

        guard english else {
            return place.detail
        }

        return place.detail.replacingOccurrences(
            of: place.region,
            with: englishRegion(place.region)
        )
    }
}

// MARK: - Region Cities View

@MainActor
private struct RegionCitiesView: View {

    @State private var searchText = ""

    let region: String

    let selectedCityID: String

    let onSelect: (PrayerCity) -> Void

    // MARK: - Language

    private let language = DemoLanguage.shared

    // MARK: - Colors

    private let gold = Color(
        red: 1,
        green: 0.85,
        blue: 0.52
    )

    // MARK: - Language Helper

    private func t(
        _ arabic: String,
        _ english: String
    ) -> String {

        language.text(arabic, english)
    }

    // MARK: - Search Query

    private var query: String {

        searchText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }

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

    // MARK: - Regional Cities

    private var cities: [PrayerCity.Place] {

        let normalizedQuery =
            PrayerCity.normalized(query)

        let filtered = PrayerCity.places.filter { place in

            guard place.region == region else {
                return false
            }

            guard !normalizedQuery.isEmpty else {
                return true
            }

            let fields = place.searchKey.components(
                separatedBy: "|"
            )

            return fields.prefix(2).contains {

                $0.contains(normalizedQuery)
            }
        }

        guard language.isEnglish else {
            return filtered
        }

        // Alphabetical English ordering

        return filtered.sorted { first, second in

            let firstName = CityDisplay.cityName(
                first.city,
                english: true
            )

            let secondName = CityDisplay.cityName(
                second.city,
                english: true
            )

            return firstName.compare(
                secondName,
                options: [
                    .caseInsensitive,
                    .diacriticInsensitive
                ],
                locale: Locale(identifier: "en_US")
            ) == .orderedAscending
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

            if query.isEmpty {

                // Major Cities

                if !majorCities.isEmpty {

                    Section {

                        ForEach(majorCities) { place in

                            cityRow(place)
                        }

                    } header: {

                        sectionTitle(
                            t(
                                "مدن رئيسية",
                                "Major Cities"
                            )
                        )
                    }
                }

                // Cities and Villages

                if !remainingCities.isEmpty {

                    Section {

                        ForEach(remainingCities) { place in

                            cityRow(place)
                        }

                    } header: {

                        sectionTitle(
                            t(
                                "المدن والقرى",
                                "Cities and Villages"
                            )
                        )
                    }
                }

            } else {

                // Search Results

                Section {

                    ForEach(cities) { place in

                        cityRow(place)
                    }

                } header: {

                    sectionTitle(
                        t(
                            "نتائج البحث",
                            "Search Results"
                        )
                    )
                }
            }
        }
        .listStyle(.insetGrouped)

        .navigationTitle(
            CityDisplay.regionName(
                region,
                english: language.isEnglish
            )
        )
        .navigationBarTitleDisplayMode(.inline)

        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(
                displayMode: .always
            ),
            prompt: Text(
                t(
                    "ابحث داخل المنطقة",
                    "Search this region"
                )
            )
        )

        .overlay {

            if cities.isEmpty {

                ContentUnavailableView {

                    Label(
                        t(
                            "لا توجد نتائج",
                            "No Results"
                        ),
                        systemImage: "magnifyingglass"
                    )
                    .speaks(t(
                            "لا توجد نتائج",
                            "No Results"
                        ))

                } description: {

                    Text(
                        t(
                            "جرّب البحث باسم آخر",
                            "Try searching for another name."
                        )
                    )
                    .speaks(t(
                            "جرّب البحث باسم آخر",
                            "Try searching for another name."
                        ))
                }
            }
        }
        .demoLanguageEnvironment(language)
        .tint(gold)
    }

    // MARK: - Regional City Row

    private func cityRow(
        _ place: PrayerCity.Place
    ) -> some View {

        Button {
            PhoneVoice.play(PhoneVoice.line(CityDisplay.cityName(
                            place.city,
                            english: language.isEnglish
                        )) + PhoneVoice.line(CityDisplay.detail(
                                place,
                                english: language.isEnglish
                            )))


            onSelect(place.city)

        } label: {

            HStack {

                VStack(
                    alignment: .leading,
                    spacing: 4
                ) {

                    Text(
                        verbatim: CityDisplay.cityName(
                            place.city,
                            english: language.isEnglish
                        )
                    )
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)

                    // Preserve details for cities
                    // that share the same name.

                    if place.detail != place.region {

                        Text(
                            verbatim: CityDisplay.detail(
                                place,
                                english: language.isEnglish
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if selectedCityID == place.id {

                    Image(systemName: "checkmark")
                        .accessibilityHidden(true)
                        .foregroundStyle(gold)
                }
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        .accessibilityAddTraits(
            selectedCityID == place.id
                ? .isSelected
                : []
        )
    }

    // MARK: - Section Title

    private func sectionTitle(
        _ title: String
    ) -> some View {

        Text(verbatim: title)
        .speaks(title)
            .font(.subheadline.weight(.semibold))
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
