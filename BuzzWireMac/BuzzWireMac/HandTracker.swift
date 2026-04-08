//
//  HandTracker.swift
//  BuzzWireMac
//

import AVFoundation
import Vision
import Combine
import SwiftUI

class HandTracker: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    
    @Published var handLocation: CGPoint = .zero
    @Published var isPinching: Bool = false
    @Published var isCameraAuthorized: Bool = false
    @Published var hasDetectedHand: Bool = false
    @Published var handDistanceLevel: CGFloat = 0
    
    private let captureSession = AVCaptureSession()
    private let videoDataOutput = AVCaptureVideoDataOutput()
    private var handPoseRequest = VNDetectHumanHandPoseRequest()
    
    override init() {
        super.init()
        handPoseRequest.maximumHandCount = 1
        checkCameraPermissions()
    }
    
    private func checkCameraPermissions() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            isCameraAuthorized = true
            setupCamera()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.isCameraAuthorized = granted
                    if granted {
                        self?.setupCamera()
                    }
                }
            }
        default:
            isCameraAuthorized = false
        }
    }
    
    private func setupCamera() {
        guard isCameraAuthorized else { return }
        
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .high
        
        guard let videoDevice = AVCaptureDevice.default(for: .video),
              let deviceInput = try? AVCaptureDeviceInput(device: videoDevice),
              captureSession.canAddInput(deviceInput) else { return }
        
        captureSession.addInput(deviceInput)
        
        if captureSession.canAddOutput(videoDataOutput) {
            videoDataOutput.alwaysDiscardsLateVideoFrames = true
            videoDataOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "videoQueue"))
            captureSession.addOutput(videoDataOutput)
        }
        
        captureSession.commitConfiguration()
        captureSession.startRunning()
    }
    
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let handler = VNImageRequestHandler(cmSampleBuffer: sampleBuffer, orientation: .up, options: [:])
        
        do {
            try handler.perform([handPoseRequest])
            guard let observation = handPoseRequest.results?.first else {
                DispatchQueue.main.async {
                    self.isPinching = false
                    self.hasDetectedHand = false
                }
                return
            }
            
            let indexPoints = try observation.recognizedPoints(.indexFinger)
            let thumbPoints = try observation.recognizedPoints(.thumb)
            
            guard let indexTip = indexPoints[.indexTip],
                  let thumbTip = thumbPoints[.thumbTip],
                  indexTip.confidence > 0.5,
                  thumbTip.confidence > 0.5 else { return }
            
            let distance = hypot(indexTip.location.x - thumbTip.location.x, indexTip.location.y - thumbTip.location.y)
            let pinchThreshold: CGFloat = 0.06
            let pinching = distance < pinchThreshold
            
            let midX = (indexTip.location.x + thumbTip.location.x) / 2
            let midY = (indexTip.location.y + thumbTip.location.y) / 2
            
            let allPointGroups: [VNHumanHandPoseObservation.JointsGroupName] = [
                .thumb, .indexFinger, .middleFinger, .ringFinger, .littleFinger
            ]
            var trackedPoints: [VNRecognizedPoint] = []
            for group in allPointGroups {
                if let points = try? observation.recognizedPoints(group) {
                    trackedPoints.append(contentsOf: points.values.filter { $0.confidence > 0.35 })
                }
            }

            let normalizedDistance: CGFloat
            if trackedPoints.count >= 2 {
                let xs = trackedPoints.map { CGFloat($0.location.x) }
                let ys = trackedPoints.map { CGFloat($0.location.y) }
                let minX = xs.min() ?? 0
                let maxX = xs.max() ?? 0
                let minY = ys.min() ?? 0
                let maxY = ys.max() ?? 0
                let handSpan = max(maxX - minX, maxY - minY)
                normalizedDistance = max(0, min(1, (handSpan - 0.12) / (0.55 - 0.12)))
            } else {
                normalizedDistance = 0
            }
            
            DispatchQueue.main.async {
                self.hasDetectedHand = true
                self.handDistanceLevel = normalizedDistance
                self.isPinching = pinching
                if pinching {
                    self.handLocation = CGPoint(x: midX, y: midY)
                }
            }
            
        } catch {
            print("Vision request failed: \(error)")
        }
    }
}
