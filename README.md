# 🍩 Candy Hunt (Buzz Wire Mac)

A modern macOS twist on the classic "Buzz Wire" arcade game. Instead of a metal wand, use **real-time hand gestures** via your webcam to navigate a floating donut along a procedurally generated candy cane wire. Touch the wire, and you lose a life!

## 🛠 Tech Stack
* **UI:** SwiftUI
* **Game Engine:** SpriteKit (2D Physics & Particles)
* **Computer Vision:** Vision Framework (`VNDetectHumanHandPoseRequest`)
* **Camera & Audio:** AVFoundation

## 🎮 How to Play
1. Allow camera access when the game launches.
2. Hold your hand up to the camera and **pinch your thumb and index finger together** to "grab" the donut.
3. Move your hand to navigate the donut across the wire. 
4. Reach the candy bag at the end without touching the wire to advance to the next level!

## 🚀 Quick Setup
1. Clone the repository and open `BuzzWireMac.xcodeproj` in Xcode 14+.
2. **Important:** Ensure your `Info.plist` includes the `Privacy - Camera Usage Description` (`NSCameraUsageDescription`) key, or the app will crash upon launching the camera.
3. Build and run on macOS 12.0 or later (requires a Mac with a webcam).
