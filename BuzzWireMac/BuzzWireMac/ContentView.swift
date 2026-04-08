//
//  ContentView.swift
//  BuzzWireMac
//

import SwiftUI
import SpriteKit
import CoreText
import AVFoundation
#if os(macOS)
import AppKit
#endif

/// Short beep when a life is lost.
private enum HeartLossFeedbackSound {
    private static var lastFire: TimeInterval = 0
    private static let minInterval: TimeInterval = 0.18
    private static var retainedPlayback: PlaybackRetention?

    static func play() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastFire >= minInterval else { return }
        lastFire = now

        let engine = AVAudioEngine()
        let playerNode = AVAudioPlayerNode()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        let sampleRate = format.sampleRate
        let duration = 0.055
        let frequency = 820.0
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount

        guard let channels = buffer.floatChannelData else { return }
        let amplitude: Float = 0.09
        for frame in 0..<Int(frameCount) {
            let t = Double(frame) / sampleRate
            let envelope = exp(-t * 24)
            let sample = Float(sin(2 * Double.pi * frequency * t)) * Float(envelope) * amplitude
            channels[0][frame] = sample
            channels[1][frame] = sample
        }

        engine.attach(playerNode)
        engine.connect(playerNode, to: engine.mainMixerNode, format: format)

        do {
            try engine.start()
            retainedPlayback = PlaybackRetention(engine: engine, player: playerNode)
            let finishedEngine = engine
            playerNode.scheduleBuffer(buffer) {
                DispatchQueue.main.async {
                    playerNode.stop()
                    finishedEngine.stop()
                    if retainedPlayback?.engine === finishedEngine {
                        retainedPlayback = nil
                    }
                }
            }
            playerNode.play()
        } catch {
            retainedPlayback = nil
        }
    }

    private final class PlaybackRetention {
        let engine: AVAudioEngine
        let player: AVAudioPlayerNode
        init(engine: AVAudioEngine, player: AVAudioPlayerNode) {
            self.engine = engine
            self.player = player
        }
    }
}

struct ContentView: View {
    @State private var isGameStarted = false
    @State private var showIntroLayer = true
    private let gameBoxInsets = EdgeInsets(top: 0.035, leading: 0.03, bottom: 0.035, trailing: 0.03)

    var body: some View {
        GeometryReader { geo in
            let artworkFrame = fittedArtworkFrame(in: geo.size)
            let gameFrame = playableFrame(in: artworkFrame)
            
            ZStack {
                // FIXED: Single clean background to prevent overlapping issues
                Image("back--game")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    .ignoresSafeArea()
                    .clipped()

                Color.black.opacity(0.12)
                    .ignoresSafeArea()

                if isGameStarted {
                    GameContainerView(isGameStarted: $isGameStarted)
                        .frame(width: gameFrame.width, height: gameFrame.height)
                        .position(x: gameFrame.midX, y: gameFrame.midY)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }

                if showIntroLayer {
                    WelcomeView(
                        onHandoffToGame: {
                            withAnimation(.easeInOut(duration: 0.45)) {
                                isGameStarted = true
                            }
                        },
                        onIntroRemovedFromHierarchy: {
                            showIntroLayer = false
                        }
                    )
                    .zIndex(1)
                }
            }
        }
        .onChange(of: isGameStarted) { _, isPlaying in
            if !isPlaying {
                showIntroLayer = true
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func fittedArtworkFrame(in viewport: CGSize) -> CGRect {
        let imageSize = CGSize(width: 1024, height: 576)
        let scale = min(viewport.width / imageSize.width, viewport.height / imageSize.height)
        let displayedSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: (viewport.width - displayedSize.width) * 0.5,
            y: (viewport.height - displayedSize.height) * 0.5,
            width: displayedSize.width,
            height: displayedSize.height
        )
    }

    private func playableFrame(in artworkFrame: CGRect) -> CGRect {
        CGRect(
            x: artworkFrame.minX + artworkFrame.width * gameBoxInsets.leading,
            y: artworkFrame.minY + artworkFrame.height * gameBoxInsets.top,
            width: artworkFrame.width * (1 - gameBoxInsets.leading - gameBoxInsets.trailing),
            height: artworkFrame.height * (1 - gameBoxInsets.top - gameBoxInsets.bottom)
        )
    }
}

struct WelcomeView: View {
    let onHandoffToGame: () -> Void
    let onIntroRemovedFromHierarchy: () -> Void

    @State private var welcomeOpacity: Double = 0
    @State private var welcomeScale: CGFloat = 0.95
    @State private var didRunWelcomeSequence = false
    @State private var handoffStarted = false

    private let entranceDuration: Double = 1.2
    private let exitDuration: Double = 0.45

    var body: some View {
        GeometryReader { geo in
            let joinFontSize: CGFloat = 60
            let titleSize: CGFloat = min(132, geo.size.width * 0.10)
            let titleY = geo.size.height * 0.50
            let joinY = geo.size.height * 0.63
            let joinWidth = max(210, min(280, geo.size.width * 0.21))
            let joinHeight = max(54, min(72, geo.size.height * 0.12))

            ZStack {
                Image("welcome_page")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()

                Text("CANDY HUNT")
                    .font(PhosphateFont.font(size: titleSize))
                    .foregroundStyle(Color(red: 0.82, green: 0.22, blue: 0.2))
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.35)
                    .shadow(color: .black.opacity(0.12), radius: 2, x: 0, y: 1)
                    .frame(maxWidth: geo.size.width * 0.92, alignment: .center)
                    .position(x: geo.size.width * 0.5, y: titleY)

                Button(action: beginHandoffToGame) {
                    Text("JOIN IN")
                        .font(PopupFontLoader.pinkendFont(size: joinFontSize))
                        .foregroundStyle(.white)
                        .frame(width: joinWidth, height: joinHeight)
                        .background(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.52, green: 0.62, blue: 0.72),
                                    Color(red: 0.42, green: 0.52, blue: 0.64)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .cornerRadius(16)
                        .shadow(color: .black.opacity(0.28), radius: 8, x: 0, y: 5)
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(handoffStarted)
                .position(x: geo.size.width * 0.5, y: joinY)
            }
            .opacity(welcomeOpacity)
            .scaleEffect(welcomeScale)
            .frame(width: geo.size.width, height: geo.size.height)
            .onAppear {
                PopupFontLoader.registerPinkendIfNeeded()
                guard !didRunWelcomeSequence else { return }
                didRunWelcomeSequence = true
                withAnimation(.easeOut(duration: entranceDuration)) {
                    welcomeOpacity = 1
                    welcomeScale = 1.0
                }
            }
        }
        .ignoresSafeArea()
    }

    private func beginHandoffToGame() {
        guard !handoffStarted else { return }
        handoffStarted = true
        onHandoffToGame()
        withAnimation(.easeInOut(duration: exitDuration)) {
            welcomeOpacity = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + exitDuration) {
            onIntroRemovedFromHierarchy()
        }
    }
}

private enum PhosphateFont {
    static func font(size: CGFloat) -> Font {
        #if os(macOS)
        let candidates = [
            "Phosphate", "PhosphateSolid", "Phosphate Solid", "PhosphateInline", "Phosphate Inline",
            "PhosphatePro", "Phosphate Pro", "PhosphateSolid-Regular"
        ]
        for name in candidates {
            if NSFont(name: name, size: size) != nil {
                return Font.custom(name, size: size)
            }
        }
        #endif
        return Font.system(size: size, weight: .heavy, design: .default)
    }
}

struct GameContainerView: View {
    @Binding var isGameStarted: Bool
    @StateObject private var tracker = HandTracker()

    @State private var level: Int = 1
    @State private var lives: Int = 3
    @State private var showGameOver = false
    @State private var showLevelUp = false
    @State private var showStartPlacementAlert = false
    @State private var isStartPlacementValid = false

    @State private var gameScene: GameScene = {
        let scene = GameScene(size: CGSize(width: 1280, height: 800))
        scene.scaleMode = .resizeFill
        return scene
    }()

    var body: some View {
        GeometryReader { geo in
            let hudScale = max(0.8, min(2.4, min(geo.size.width / 1280, geo.size.height / 800)))
            let horizontalPadding = 40 * hudScale
            let topPadding = 24 * hudScale
            let levelTitleColor = Color(red: 0.82, green: 0.22, blue: 0.2)
            let heartWidth = 30 * hudScale
            let heartHeight = 24 * hudScale
            let heartSide = min(heartWidth, heartHeight)

            ZStack {
                SpriteView(scene: gameScene, options: [.allowsTransparency])
                    .frame(width: geo.size.width, height: geo.size.height)

                VStack(alignment: .leading, spacing: 10 * hudScale) {
                    HStack(alignment: .top) {
                        Button("Quit") { isGameStarted = false }
                            .buttonStyle(BorderedButtonStyle())
                            .tint(.red)
                        Spacer(minLength: 0)
                    }
                    ZStack {
                        HStack(spacing: 8 * hudScale) {
                            ForEach(0..<3, id: \.self) { index in
                                Image(index < lives ? "red_heart" : "black_heart")
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: heartSide, height: heartSide)
                            }
                            Spacer(minLength: 0)
                        }
                        Text("LEVEL \(level)")
                            .font(LevelTitleFont.font(size: max(22, 28 * hudScale)))
                            .foregroundStyle(levelTitleColor)
                            .multilineTextAlignment(.center)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .shadow(color: .black.opacity(0.12), radius: 2, x: 0, y: 1)
                            .frame(maxWidth: .infinity)
                            .allowsHitTesting(false)
                    }
                }
                .padding(.leading, horizontalPadding)
                .padding(.trailing, horizontalPadding)
                .padding(.top, topPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                VStack {
                    if !tracker.isCameraAuthorized {
                        Text("Camera access is required to play.")
                            .foregroundColor(.red)
                            .padding()
                    }
                    Spacer()
                }

                if showGameOver {
                    GameOverPopupView {
                        resetGame()
                    }
                }

                if showLevelUp {
                    LevelCompletePopupView {
                        advanceLevel()
                    }
                }

            }
            .onChange(of: geo.size) { _, newSize in
                gameScene.size = newSize
            }
            .onAppear {
                LevelTitleFont.registerIfNeeded()
                gameScene.size = geo.size
                setupSceneCallbacks()
                validateStartPlacement()
            }
        }
        .onChange(of: tracker.handLocation) { _, newLocation in
            if tracker.isPinching && isStartPlacementValid && !showGameOver && !showLevelUp {
                gameScene.updateRingPositionRelatively(currentHandPoint: newLocation)
            }
        }
        .onChange(of: tracker.isPinching) { _, isPinching in
            gameScene.handlePinch(isPinching: isPinching, handPoint: tracker.handLocation)
        }
        .alert("Place the donut on the line to start.", isPresented: $showStartPlacementAlert) {
            Button("OK", role: .cancel) {
                gameScene.resetRingPosition()
                isStartPlacementValid = gameScene.isDonutPositionedOnLine()
                if !isStartPlacementValid {
                    showStartPlacementAlert = true
                }
            }
        }
    }

    private func setupSceneCallbacks() {
        // FIXED: Classic Buzz Wire Logic - Instant fail on touch
        gameScene.onHitWire = {
            DispatchQueue.main.async {
                guard !self.showGameOver && !self.showLevelUp else { return }
                if self.lives > 0 {
                    self.lives -= 1
                    HeartLossFeedbackSound.play()
                    self.gameScene.resetRingPosition()
                }
                if self.lives == 0 {
                    self.showGameOver = true
                }
            }
        }

        gameScene.onLevelComplete = {
            DispatchQueue.main.async {
                self.showLevelUp = true
            }
        }
    }

    private func resetGame() {
        lives = 3
        level = 1
        gameScene.currentLevel = 1
        showGameOver = false
        gameScene.resetRingPosition()
        validateStartPlacement()
    }

    private func advanceLevel() {
        level += 1
        lives = 3
        gameScene.currentLevel = level
        showLevelUp = false
        gameScene.resetRingPosition()
        validateStartPlacement()
    }

    private func validateStartPlacement() {
        if gameScene.isDonutPositionedOnLine() {
            isStartPlacementValid = true
            return
        }

        isStartPlacementValid = false
        showStartPlacementAlert = true
    }
}

struct LevelCompletePopupView: View {
    let action: () -> Void

    var body: some View {
        GeometryReader { geo in
            let shortSide = min(geo.size.width, geo.size.height)
            let popupWidth = min(shortSide * 0.72, 460)

            ZStack {
                Color.black.opacity(0.5)
                    .ignoresSafeArea()

                ZStack(alignment: .bottom) {
                    Image("level_win_popup")
                        .resizable()
                        .scaledToFit()
                        .frame(width: popupWidth)

                    Button(action: action) {
                        Color.clear
                            .frame(width: popupWidth * 0.58, height: popupWidth * 0.12)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PlainButtonStyle())
                    .padding(.bottom, popupWidth * 0.078)
                }
                .shadow(color: .black.opacity(0.2), radius: 26, x: 0, y: 14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }
}

struct GameOverPopupView: View {
    let action: () -> Void

    var body: some View {
        GeometryReader { geo in
            let shortSide = min(geo.size.width, geo.size.height)
            let popupWidth = min(shortSide * 0.62, 430)
            let horizontalMargin = max(24, geo.size.width * 0.06)

            ZStack(alignment: .bottom) {
                Image("game_over_popup")
                    .resizable()
                    .scaledToFit()
                    .frame(width: popupWidth)

                Button(action: action) {
                    Color.clear
                        .frame(width: popupWidth * 0.48, height: popupWidth * 0.13)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())
                .padding(.bottom, popupWidth * 0.092)
            }
            .padding(.horizontal, horizontalMargin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .onAppear {
                PopupFontLoader.registerPinkendIfNeeded()
            }
        }
    }
}

private enum LevelTitleFont {
    private static var didRegister = false

    static func registerIfNeeded() {
        guard !didRegister else { return }
        let base = "/Users/mahna/Documents/Academy/CH6/assets/215000E"
        let urls = [URL(fileURLWithPath: base + ".otf"), URL(fileURLWithPath: base + ".ttf")]
        for url in urls {
            if FileManager.default.fileExists(atPath: url.path) {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
                didRegister = true
                return
            }
        }
        didRegister = true
    }

    static func font(size: CGFloat) -> Font {
        registerIfNeeded()
        #if os(macOS)
        let candidates = [
            "215000E", "215000 E", "215000E-Regular", "215000E Bold", "215000EBold"
        ]
        for name in candidates {
            if NSFont(name: name, size: size) != nil {
                return Font.custom(name, size: size)
            }
        }
        #endif
        return Font.system(size: size, weight: .black, design: .rounded)
    }
}

private enum PopupFontLoader {
    private static var hasRegistered = false

    static func registerPinkendIfNeeded() {
        guard !hasRegistered else { return }
        let fontPath = "/Users/mahna/Documents/Academy/CH6/assets/Pinkend.otf"
        let url = URL(fileURLWithPath: fontPath)
        guard FileManager.default.fileExists(atPath: fontPath) else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        hasRegistered = true
    }

    static func pinkendFont(size: CGFloat) -> Font {
        registerPinkendIfNeeded()
        #if os(macOS)
        let candidates = ["Pinkend", "PINKED", "Pinked"]
        for name in candidates {
            if NSFont(name: name, size: size) != nil {
                return Font.custom(name, size: size)
            }
        }
        #endif
        return Font.system(size: size, weight: .bold, design: .rounded)
    }
}
