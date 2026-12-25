
import SwiftUI

@main
struct StitchAppApp: App {
    @StateObject private var library = PatternLibrary()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(library)
                .preferredColorScheme(.dark)
        }
    }
}
