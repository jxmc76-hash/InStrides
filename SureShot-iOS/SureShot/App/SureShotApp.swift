import SwiftUI
import SpriteKit

@main
struct SureShotApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .ignoresSafeArea()
                .statusBarHidden(true)
        }
    }
}

struct ContentView: View {
    var body: some View {
        SpriteView(scene: MenuScene.make())
            .ignoresSafeArea()
    }
}
