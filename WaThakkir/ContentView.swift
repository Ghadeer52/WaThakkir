import SwiftUI

struct ContentView: View {
    var body: some View {
        ZStack(alignment: .topTrailing) {
            SkyBackground(palette: .isha)
            SettingsButton().padding()
        }
        
    }
}


#Preview {
    ContentView()
}
