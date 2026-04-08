//
//  GameScene.swift
//  BuzzWireMac
//

import SpriteKit

class GameScene: SKScene, SKPhysicsContactDelegate {

    private var ringNode: SKSpriteNode!
    private var wireNode: SKShapeNode!
    private var candyCaneSegments: [SKSpriteNode] = []
    private var startZone: SKSpriteNode!
    private var finishZone: SKSpriteNode!
    private var trailEmitter: SKEmitterNode?

    // Callbacks
    var onHitWire: (() -> Void)?
    var onLevelComplete: (() -> Void)?

    private let ringCategory: UInt32 = 0x1 << 0
    private let wireCategory: UInt32 = 0x1 << 1
    private let finishCategory: UInt32 = 0x1 << 2

    private var handReferencePoint: CGPoint?
    private var ringReferencePoint: CGPoint?
    private var isPinchActive = false
    private var lastHandPoint: CGPoint?
    
    // Support for user changing the donut texture
    private var currentDonutTextureName: String = "donut"

    private let textureGenerator = ParticleTextureGenerator()
    private var wireCenterlinePoints: [CGPoint] = []

    private var donutSize: CGFloat {
        return size.height * 0.14
    }

    private var wireThickness: CGFloat {
        return size.height * 0.055
    }

    private var horizontalPlayableInset: CGFloat {
        let donutRadius = donutSize * 0.5
        return max(90, donutRadius + 28)
    }

    private var basketSize: CGSize {
        let h = max(92, size.height * 0.155)
        let w = h * 1.3
        return CGSize(width: w, height: h)
    }

    var currentLevel: Int = 1 {
        didSet { setupLevel() }
    }

    private var startPosition: CGPoint {
        if let startZone {
            let mouthX = startZone.position.x + (startZone.size.width * 0.28)
            return CGPoint(x: mouthX, y: startZone.position.y)
        }
        return CGPoint(x: horizontalPlayableInset, y: size.height / 2)
    }

    override func didMove(to view: SKView) {
        self.backgroundColor = .clear
        physicsWorld.gravity = .zero
        physicsWorld.contactDelegate = self

        setupZones()
        setupLevel()
        setupRing()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let previousRingPosition = ringNode?.position

        startZone?.removeFromParent()
        finishZone?.removeFromParent()
        setupZones()

        setupLevel()

        ringNode?.removeFromParent()
        setupRing()
        restoreRingPositionAfterResize(previousPosition: previousRingPosition, oldSize: oldSize)
    }

    private func restoreRingPositionAfterResize(previousPosition: CGPoint?, oldSize: CGSize) {
        guard let previousPosition, oldSize.width > 0, oldSize.height > 0 else { return }

        let normalizedX = previousPosition.x / oldSize.width
        let normalizedY = previousPosition.y / oldSize.height
        let ringRadius = donutSize * 0.5
        let target = CGPoint(
            x: clampToVisibleX(normalizedX * size.width, halfWidth: ringRadius),
            y: clampToVisibleY(normalizedY * size.height, halfHeight: ringRadius)
        )
        ringNode.position = target

        if isPinchActive, let handPoint = lastHandPoint {
            handReferencePoint = handPoint
            ringReferencePoint = target
        } else {
            handReferencePoint = nil
            ringReferencePoint = nil
        }
    }

    private func setupZones() {
        startZone?.removeFromParent()
        finishZone?.removeFromParent()
        childNode(withName: "startBasket")?.removeFromParent()
        childNode(withName: "finishBasket")?.removeFromParent()

        startZone = SKSpriteNode(imageNamed: "candy_bag_left")
        startZone.name = "startBasket"
        startZone.size = basketSize
        let startHalfWidth = startZone.size.width * 0.5
        let startHalfHeight = startZone.size.height * 0.5
        let leftPadding = max(startHalfWidth + 12, size.width * 0.085)
        startZone.position = CGPoint(
            x: clampToVisibleX(leftPadding, halfWidth: startHalfWidth),
            y: clampToVisibleY(size.height / 2, halfHeight: startHalfHeight)
        )
        startZone.zPosition = 3
        addChild(startZone)

        finishZone = SKSpriteNode(imageNamed: "candy_bag_right")
        finishZone.name = "finishBasket"
        finishZone.size = basketSize
        let finishHalfWidth = finishZone.size.width * 0.5
        let finishHalfHeight = finishZone.size.height * 0.5
        let rightPadding = max(finishHalfWidth + 12, size.width * 0.085)
        let targetX = size.width - rightPadding
        finishZone.position = CGPoint(
            x: clampToVisibleX(targetX, halfWidth: finishHalfWidth),
            y: clampToVisibleY(size.height / 2, halfHeight: finishHalfHeight)
        )
        finishZone.zPosition = 3

        finishZone.physicsBody = SKPhysicsBody(rectangleOf: CGSize(width: 90, height: 130))
        finishZone.physicsBody?.isDynamic = false
        finishZone.physicsBody?.categoryBitMask = finishCategory
        finishZone.physicsBody?.contactTestBitMask = ringCategory
        addChild(finishZone)
    }

    private func setupLevel() {
        wireNode?.removeFromParent()
        candyCaneSegments.forEach { $0.removeFromParent() }
        candyCaneSegments.removeAll()

        let levelPath = getLevelPath(level: currentLevel)
        wireCenterlinePoints = samplePoints(from: levelPath, spacing: max(8, wireThickness * 0.45))

        wireNode = SKShapeNode(path: levelPath)
        wireNode.strokeColor = .clear
        wireNode.lineWidth = wireThickness
        wireNode.zPosition = 1

        wireNode.physicsBody = SKPhysicsBody(edgeChainFrom: levelPath)
        wireNode.physicsBody?.isDynamic = false
        wireNode.physicsBody?.categoryBitMask = wireCategory
        wireNode.physicsBody?.contactTestBitMask = ringCategory
        addChild(wireNode)

        buildCandyCaneWire(path: levelPath)
    }

    override func update(_ currentTime: TimeInterval) {
        guard ringNode != nil, !wireCenterlinePoints.isEmpty else { return }
        
        let distanceToWire = minimumDistanceToWire(from: ringNode.position)
        let maxAllowedEscapeDistance = donutSize * 0.75
        
        if distanceToWire > maxAllowedEscapeDistance {
            triggerZapEffect(at: ringNode.position)
            onHitWire?()
        }
    }
    
    // Call this from ContentView if you build UI to change the donut
    func changeDonutSkin(to imageName: String) {
        currentDonutTextureName = imageName
        ringNode?.texture = SKTexture(imageNamed: imageName)
    }

    // MARK: - Procedural Path Generator
    private func getLevelPath(level: Int) -> CGPath {
        let path = CGMutablePath()
        let startX: CGFloat = startPosition.x
        let endX: CGFloat = finishZone != nil
            ? (finishZone.position.x - finishZone.size.width * 0.26)
            : (size.width - horizontalPlayableInset)
        let midY: CGFloat = size.height / 2
        let finishLineY: CGFloat = finishZone != nil ? finishZone.position.y : midY
        let height = size.height

        path.move(to: CGPoint(x: startX, y: midY))

        // Level 1 is always a straight, easy line
        if level == 1 {
            path.addLine(to: CGPoint(x: endX, y: finishLineY))
            return path
        }

        // Loop levels beyond 20 seamlessly
        let actualLevel = CGFloat(((level - 1) % 20) + 1)
        
        // 120 steps guarantees ultra-smooth curves instead of sharp angles
        let steps = 120
        let type = level % 4

        // Difficulty modifiers based on level
        let frequency = 1.0 + (actualLevel * 0.2) // Higher levels = more waves
        let maxAmplitude = height * 0.38
        let amplitude = min(maxAmplitude, height * 0.08 + (actualLevel * 12)) // Higher levels = taller waves

        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let x = startX + t * (endX - startX)
            
            // Linearly interpolate base Y to smoothly connect to the finish basket
            let baseY = midY + t * (finishLineY - midY)

            // Envelope forces the wave to start at 0 and end at 0 so it aligns perfectly with baskets
            let envelope = sin(t * .pi)
            var yOffset: CGFloat = 0

            switch type {
            case 1:
                // Type 1: Smooth continuous Sine Wave
                yOffset = sin(t * .pi * 2 * frequency) * amplitude * envelope
            case 2:
                // Type 2: Bouncing wave (arches mostly up or down)
                let direction: CGFloat = (level % 8 < 4) ? 1.0 : -1.0
                yOffset = abs(sin(t * .pi * frequency)) * amplitude * envelope * direction
            case 3:
                // Type 3: Modulated complex wave (unpredictable but smooth highs and lows)
                yOffset = sin(t * .pi * 2 * frequency) * cos(t * .pi * frequency * 0.5) * amplitude * envelope
            case 0:
                // Type 4: Asymmetric smooth curve
                yOffset = (sin(t * .pi * 2 * frequency) + cos(t * .pi * frequency)) * 0.5 * amplitude * envelope
            default:
                yOffset = 0
            }

            // Using addLine with 120 dense points creates a perfectly smooth curve for physics
            path.addLine(to: CGPoint(x: x, y: baseY + yOffset))
        }

        return path
    }

    private func buildCandyCaneWire(path: CGPath) {
        let segmentSpacing: CGFloat = wireThickness * 0.85
        let segmentHeight: CGFloat = wireThickness

        let points = samplePoints(from: path, spacing: segmentSpacing)

        for i in 0..<points.count - 1 {
            let p1 = points[i]
            let p2 = points[i + 1]

            let dx = p2.x - p1.x
            let dy = p2.y - p1.y
            let length = hypot(dx, dy)
            let angle = atan2(dy, dx)

            let midX = (p1.x + p2.x) / 2
            let midY = (p1.y + p2.y) / 2

            let segment = SKSpriteNode(imageNamed: "candycane")
            segment.size = CGSize(width: length + 2, height: segmentHeight)
            segment.position = CGPoint(x: midX, y: midY)
            segment.zRotation = angle
            segment.zPosition = 2
            addChild(segment)
            candyCaneSegments.append(segment)
        }
    }

    private func samplePoints(from path: CGPath, spacing: CGFloat) -> [CGPoint] {
        let flatPath = path.copy(dashingWithPhase: 0, lengths: [spacing, 0.001])
        var points: [CGPoint] = []

        flatPath.applyWithBlock { elementPtr in
            let element = elementPtr.pointee
            switch element.type {
            case .moveToPoint:
                points.append(element.points[0])
            case .addLineToPoint:
                points.append(element.points[0])
            default:
                break
            }
        }
        return points
    }

    private func setupRing() {
        ringNode?.removeFromParent()

        ringNode = SKSpriteNode(imageNamed: currentDonutTextureName)
        ringNode.size = CGSize(width: donutSize, height: donutSize)
        ringNode.zPosition = 5
        addChild(ringNode)

        let sensorRadius = donutSize * 0.48
        let topSensor = createSensorNode(yOffset: sensorRadius - 6)
        ringNode.addChild(topSensor)

        let bottomSensor = createSensorNode(yOffset: -(sensorRadius - 6))
        ringNode.addChild(bottomSensor)

        setupTrailEffect()
        resetRingPosition()
        setRingState(isGrabbed: false)
    }

    private func createSensorNode(yOffset: CGFloat) -> SKNode {
        let sensor = SKNode()
        sensor.position = CGPoint(x: 0, y: yOffset)
        sensor.physicsBody = SKPhysicsBody(circleOfRadius: 8)
        sensor.physicsBody?.isDynamic = true
        sensor.physicsBody?.categoryBitMask = ringCategory
        sensor.physicsBody?.contactTestBitMask = wireCategory | finishCategory
        sensor.physicsBody?.collisionBitMask = 0
        return sensor
    }

    func handlePinch(isPinching: Bool, handPoint: CGPoint) {
        isPinchActive = isPinching
        lastHandPoint = handPoint
        if isPinching {
            handReferencePoint = handPoint
            ringReferencePoint = ringNode.position
            setRingState(isGrabbed: true)
        } else {
            handReferencePoint = nil
            ringReferencePoint = nil
            setRingState(isGrabbed: false)
        }
    }

    func updateRingPositionRelatively(currentHandPoint: CGPoint) {
        lastHandPoint = currentHandPoint
        guard let handRef = handReferencePoint, let ringRef = ringReferencePoint else { return }

        let sensitivityX: CGFloat = 1.5
        let sensitivityY: CGFloat = 1.5

        let deltaX = -(currentHandPoint.x - handRef.x) * size.width * sensitivityX
        let deltaY = (currentHandPoint.y - handRef.y) * size.height * sensitivityY

        let targetX = ringRef.x + deltaX
        let targetY = ringRef.y + deltaY

        let ringRadius = donutSize * 0.5
        let clampedX = max(ringRadius, min(size.width - ringRadius, targetX))
        let clampedY = max(ringRadius, min(size.height - ringRadius, targetY))

        let smoothFactor: CGFloat = 0.15
        ringNode.position = CGPoint(
            x: ringNode.position.x + (clampedX - ringNode.position.x) * smoothFactor,
            y: ringNode.position.y + (clampedY - ringNode.position.y) * smoothFactor
        )
    }

    func setRingState(isGrabbed: Bool) {
        guard let ring = ringNode else { return }

        if isGrabbed {
            ring.run(SKAction.scale(to: 1.12, duration: 0.12))
            ring.alpha = 1.0
            trailEmitter?.particleBirthRate = 50
        } else {
            ring.run(SKAction.scale(to: 1.0, duration: 0.12))
            ring.alpha = 0.85
            trailEmitter?.particleBirthRate = 0
        }
    }

    func resetRingPosition() {
        let desired = startPosition
        let ringRadius = donutSize * 0.5
        ringNode.position = CGPoint(
            x: clampToVisibleX(desired.x, halfWidth: ringRadius),
            y: clampToVisibleY(desired.y, halfHeight: ringRadius)
        )

        if isPinchActive, let handPoint = lastHandPoint {
            handReferencePoint = handPoint
            ringReferencePoint = ringNode.position
        } else {
            handReferencePoint = nil
            ringReferencePoint = nil
        }
    }

    func isDonutPositionedOnLine() -> Bool {
        guard ringNode != nil, !wireCenterlinePoints.isEmpty else { return false }
        return minimumDistanceToWire(from: ringNode.position) <= max(2, wireThickness * 0.12)
    }

    private func minimumDistanceToWire(from point: CGPoint) -> CGFloat {
        guard wireCenterlinePoints.count > 1 else { return .greatestFiniteMagnitude }

        var minDistanceSquared = CGFloat.greatestFiniteMagnitude
        for i in 0..<(wireCenterlinePoints.count - 1) {
            let p1 = wireCenterlinePoints[i]
            let p2 = wireCenterlinePoints[i + 1]
            let distanceSquared = distanceSquaredToSegment(point: point, segmentStart: p1, segmentEnd: p2)
            if distanceSquared < minDistanceSquared {
                minDistanceSquared = distanceSquared
            }
        }
        return sqrt(minDistanceSquared)
    }

    private func distanceSquaredToSegment(point: CGPoint, segmentStart: CGPoint, segmentEnd: CGPoint) -> CGFloat {
        let dx = segmentEnd.x - segmentStart.x
        let dy = segmentEnd.y - segmentStart.y
        let segmentLengthSquared = dx * dx + dy * dy

        if segmentLengthSquared == 0 {
            let px = point.x - segmentStart.x
            let py = point.y - segmentStart.y
            return px * px + py * py
        }

        let t = max(0, min(1, ((point.x - segmentStart.x) * dx + (point.y - segmentStart.y) * dy) / segmentLengthSquared))
        let projectionX = segmentStart.x + t * dx
        let projectionY = segmentStart.y + t * dy
        let distX = point.x - projectionX
        let distY = point.y - projectionY
        return distX * distX + distY * distY
    }

    private func clampToVisibleX(_ x: CGFloat, halfWidth: CGFloat) -> CGFloat {
        max(halfWidth, min(size.width - halfWidth, x))
    }

    private func clampToVisibleY(_ y: CGFloat, halfHeight: CGFloat) -> CGFloat {
        max(halfHeight, min(size.height - halfHeight, y))
    }

    func didBegin(_ contact: SKPhysicsContact) {
        let bodyA = contact.bodyA.categoryBitMask
        let bodyB = contact.bodyB.categoryBitMask

        if (bodyA == ringCategory && bodyB == finishCategory) ||
           (bodyB == ringCategory && bodyA == finishCategory) {
            triggerConfetti()
            onLevelComplete?()
            return
        }

        if (bodyA == ringCategory && bodyB == wireCategory) ||
           (bodyB == ringCategory && bodyA == wireCategory) {
            
            triggerZapEffect(at: contact.contactPoint)
            
            ringNode.run(SKAction.sequence([
                SKAction.colorize(with: .red, colorBlendFactor: 0.8, duration: 0.05),
                SKAction.wait(forDuration: 0.3),
                SKAction.colorize(withColorBlendFactor: 0.0, duration: 0.15)
            ]))

            onHitWire?()
        }
    }

    // MARK: - Particle Effects

    private func setupTrailEffect() {
        trailEmitter = SKEmitterNode()
        guard let emitter = trailEmitter else { return }

        emitter.particleTexture = textureGenerator.createCircleTexture(size: 10, color: .white)
        emitter.particleBirthRate = 0
        emitter.particleLifetime = 0.5
        emitter.particleLifetimeRange = 0.2
        emitter.particlePositionRange = CGVector(dx: 5, dy: 5)

        emitter.particleSpeed = 20
        emitter.particleSpeedRange = 10
        emitter.emissionAngle = .pi
        emitter.emissionAngleRange = .pi / 4

        emitter.particleAlpha = 0.8
        emitter.particleAlphaSpeed = -1.5
        emitter.particleScale = 0.5
        emitter.particleScaleSpeed = -0.5

        emitter.particleColorSequence = SKKeyframeSequence(
            keyframeValues: [NSColor.systemPink, NSColor.systemYellow],
            times: [0.0, 1.0]
        )
        emitter.particleColorBlendFactor = 1.0

        emitter.targetNode = self
        ringNode.addChild(emitter)
    }

    private func triggerZapEffect(at point: CGPoint) {
        let emitter = SKEmitterNode()
        emitter.position = point
        emitter.particleTexture = textureGenerator.createCircleTexture(size: 8, color: .white)
        emitter.numParticlesToEmit = 50

        emitter.particleBirthRate = 500
        emitter.particleLifetime = 0.3
        emitter.particleLifetimeRange = 0.2

        emitter.particleSpeed = 150
        emitter.particleSpeedRange = 100
        emitter.emissionAngleRange = 2 * .pi

        emitter.particleAlpha = 1.0
        emitter.particleAlphaSpeed = -3.0
        emitter.particleScale = 0.3
        emitter.particleScaleRange = 0.2
        emitter.particleScaleSpeed = -1.0

        emitter.particleColorSequence = SKKeyframeSequence(
            keyframeValues: [NSColor.yellow, NSColor.orange, NSColor.red],
            times: [0.0, 0.5, 1.0]
        )
        emitter.particleColorBlendFactor = 1.0

        addChild(emitter)

        let wait = SKAction.wait(forDuration: 1.0)
        let remove = SKAction.removeFromParent()
        emitter.run(SKAction.sequence([wait, remove]))
    }

    private func triggerConfetti() {
        let emitter = SKEmitterNode()
        emitter.position = CGPoint(x: size.width / 2, y: size.height + 10)
        emitter.particleTexture = textureGenerator.createConfettiTexture()

        emitter.particleBirthRate = 150
        emitter.particleLifetime = 4.0
        emitter.particlePositionRange = CGVector(dx: size.width, dy: 0)

        emitter.particleSpeed = 100
        emitter.particleSpeedRange = 50
        emitter.emissionAngle = -(.pi / 2)
        emitter.emissionAngleRange = .pi / 8

        emitter.xAcceleration = 0
        emitter.yAcceleration = -150

        emitter.particleAlpha = 1.0
        emitter.particleAlphaSpeed = -0.2
        emitter.particleScale = 0.8
        emitter.particleScaleRange = 0.4
        emitter.particleRotation = 0
        emitter.particleRotationRange = 2 * .pi
        emitter.particleRotationSpeed = .pi

        emitter.particleColorBlendFactor = 1.0

        addChild(emitter)

        let wait = SKAction.wait(forDuration: 2.0)
        let stop = SKAction.run { emitter.particleBirthRate = 0 }
        let waitOut = SKAction.wait(forDuration: 4.0)
        let remove = SKAction.removeFromParent()
        emitter.run(SKAction.sequence([wait, stop, waitOut, remove]))
    }
}

// MARK: - Particle Texture Generator
class ParticleTextureGenerator {
    func createCircleTexture(size: CGFloat, color: NSColor) -> SKTexture {
        let shape = SKShapeNode(circleOfRadius: size / 2)
        shape.fillColor = color
        shape.strokeColor = .clear
        return SKView().texture(from: shape) ?? SKTexture()
    }

    func createConfettiTexture() -> SKTexture {
        let colors: [NSColor] = [
            .systemRed, .systemGreen, .systemBlue,
            .systemYellow, .systemPurple, .systemOrange
        ]
        let shape = SKShapeNode(rectOf: CGSize(width: 10, height: 6), cornerRadius: 1)
        shape.fillColor = colors.randomElement() ?? .white
        shape.strokeColor = .clear
        return SKView().texture(from: shape) ?? SKTexture()
    }
}
