//
//  IntroSplashOverlay.swift
//  BuzzWireMac
//

import SwiftUI

/// Full-screen intro splash. Does not own game state.
struct IntroSplashOverlay: View {
    let onComplete: () -> Void

    @State private var contentOpacity: Double = 0
    @State private var contentScale: CGFloat = 1.04

    private let fadeInDuration: Double = 0.45
    private let visibleHold: Double = 1.1
    private let fadeOutDuration: Double = 0.5

    var body: some View {
        GeometryReader { geo in
            Image("background")
                .resizable()
                .scaledToFill()
                .frame(width: geo.size.width, height: geo.size.height)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
                .clipped()
                .ignoresSafeArea()
        }
        .ignoresSafeArea()
        .background(Color.black)
        .opacity(contentOpacity)
        .scaleEffect(contentScale)
        .onAppear { runSequence() }
    }

    private func runSequence() {
        withAnimation(.easeOut(duration: fadeInDuration)) {
            contentOpacity = 1
            contentScale = 1.0
        }

        let fadeOutStart = fadeInDuration + visibleHold

        DispatchQueue.main.asyncAfter(deadline: .now() + fadeOutStart) {
            withAnimation(.easeIn(duration: fadeOutDuration)) {
                contentOpacity = 0
                contentScale = 1.02
            }
        }

        let total = fadeInDuration + visibleHold + fadeOutDuration
        DispatchQueue.main.asyncAfter(deadline: .now() + total) {
            onComplete()
        }
    }
}

/// Presents ContentView with a brief intro overlay
struct RootView: View {
    @State private var showSplash = true

    var body: some View {
        ZStack {
            ContentView()

            if showSplash {
                IntroSplashOverlay {
                    showSplash = false
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: showSplash)
    }
}
