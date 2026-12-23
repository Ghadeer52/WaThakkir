import Foundation

struct City: Identifiable, Hashable {
    let id = UUID()
    let name: String        
    let country: String
    let latitude: Double    // خط العرض
    let longitude: Double   // خط الطول
}
