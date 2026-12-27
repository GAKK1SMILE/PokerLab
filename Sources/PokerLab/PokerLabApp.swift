import SwiftUI
import PokerLabUI

@main
struct PokerLabApp: App {
    var body: some Scene {
        Window("PokerLab",id:"main") {
            PokerLabWindow()
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width:1232,height:800)
        .windowResizability(.contentMinSize)
        .commands { CommandGroup(replacing:.newItem) {} }
    }
}
