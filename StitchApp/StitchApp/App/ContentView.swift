
import SwiftUI

struct ContentView: View {
    var body: some View {
        SchemesListView()
    }
}

#Preview {
    ContentView()
        .environmentObject(PatternLibrary())
        .preferredColorScheme(.dark)
}
