//
//  BuzzWireMacApp.swift
//  BuzzWireMac
//

import SwiftUI

@main
struct BuzzWireMacApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .frame(minWidth: 900, minHeight: 700)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.automatic)
        .defaultSize(width: 1280, height: 800)
    }
}
