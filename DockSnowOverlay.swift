import Cocoa
import QuartzCore

final class DockSnowOverlay {
    private var windows: [NSWindow] = []
    private var isEnabled = true
    private var screenObserver: NSObjectProtocol?

    init() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.rebuildOverlays()
        }
        rebuildOverlays()
    }

    deinit {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        closeAll()
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        if enabled {
            rebuildOverlays()
        } else {
            closeAll()
        }
    }

    private func closeAll() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
    }

    func rebuildOverlays() {
        closeAll()
        guard isEnabled else { return }

        for screen in NSScreen.screens {
            let screenRect = screen.frame
            let window = NSWindow(
                contentRect: screenRect,
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            window.isOpaque = false
            window.backgroundColor = .clear
            window.ignoresMouseEvents = true
            window.hasShadow = false
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

            let snowView = DockSnowView(frame: NSRect(origin: .zero, size: screenRect.size))
            window.contentView = snowView
            window.orderFrontRegardless()
            windows.append(window)
        }
    }
}

private final class DockSnowView: NSView {
    private let backEmitter = CAEmitterLayer()
    private let midEmitter = CAEmitterLayer()
    private let frontEmitter = CAEmitterLayer()
    private let sparkleEmitter = CAEmitterLayer()
    private let snowDriftLayer = CAShapeLayer()
    private let twinkleContainer = CALayer()
    private var twinkles: [CAShapeLayer] = []
    private var lastTwinkleCount = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setupEmitters()
        setupSnowDrift()
        layer?.addSublayer(twinkleContainer)
        setupTwinkles()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        guard bounds.width > 0, bounds.height > 0 else { return }

        let sourceY = bounds.maxY - 2
        let sourcePosition = CGPoint(x: bounds.midX, y: sourceY)
        let sourceSize = CGSize(width: bounds.width + 4, height: 1)
        for emitter in [backEmitter, midEmitter, frontEmitter, sparkleEmitter] {
            emitter.frame = bounds
            emitter.emitterPosition = sourcePosition
            emitter.emitterSize = sourceSize
        }

        configureSnowForScreenHeight()
        updateSnowDriftPath()
        rebuildTwinklesIfNeeded()
        layoutTwinkles()
    }

    private func setupEmitters() {
        for emitter in [backEmitter, midEmitter, frontEmitter, sparkleEmitter] {
            emitter.emitterShape = .line
            emitter.emitterMode = .surface
            emitter.renderMode = .unordered
            emitter.masksToBounds = false
            layer?.addSublayer(emitter)
        }

        backEmitter.zPosition = 1
        midEmitter.zPosition = 2
        frontEmitter.zPosition = 3
        sparkleEmitter.zPosition = 4

        // Each layer moves its launch line gently, so the snowfall changes direction over time.
        addWindSway(to: backEmitter, distance: 58, duration: 10)
        addWindSway(to: midEmitter, distance: 76, duration: 13)
        addWindSway(to: frontEmitter, distance: 96, duration: 16)
        addWindSway(to: sparkleEmitter, distance: 110, duration: 12)
    }

    private func configureSnowForScreenHeight() {
        let height = max(bounds.height, 1)
        let width = max(bounds.width, 1)
        let softSnow = makeSoftSnowflakeImage(size: 24)
        let crystal = makeCrystalSnowflakeImage(size: 24)
        let sparkle = makeSparkleImage(size: 24)

        configureEmitter(
            backEmitter,
            image: softSnow,
            birthRate: Float(width * 0.024),
            screenHeight: height,
            velocity: 43,
            velocityRange: 12,
            scale: 0.19,
            scaleRange: 0.12,
            alpha: 0.50,
            xAccel: -1.5,
            spin: 0.12
        )
        configureEmitter(
            midEmitter,
            image: crystal,
            birthRate: Float(width * 0.016),
            screenHeight: height,
            velocity: 78,
            velocityRange: 20,
            scale: 0.32,
            scaleRange: 0.17,
            alpha: 0.78,
            xAccel: 2,
            spin: 0.34
        )
        configureEmitter(
            frontEmitter,
            image: softSnow,
            birthRate: Float(width * 0.009),
            screenHeight: height,
            velocity: 126,
            velocityRange: 30,
            scale: 0.48,
            scaleRange: 0.24,
            alpha: 0.91,
            xAccel: -3,
            spin: 0.53
        )
        configureEmitter(
            sparkleEmitter,
            image: sparkle,
            birthRate: Float(width * 0.0025),
            screenHeight: height,
            velocity: 102,
            velocityRange: 24,
            scale: 0.28,
            scaleRange: 0.16,
            alpha: 0.95,
            xAccel: 1,
            spin: 0.65
        )
    }

    private func configureEmitter(
        _ emitter: CAEmitterLayer,
        image: CGImage?,
        birthRate: Float,
        screenHeight: CGFloat,
        velocity: CGFloat,
        velocityRange: CGFloat,
        scale: CGFloat,
        scaleRange: CGFloat,
        alpha: Float,
        xAccel: CGFloat,
        spin: CGFloat
    ) {
        let effectiveSpeed = max(velocity - velocityRange * 0.45, 24)
        let lifetime = Float((screenHeight + 64) / effectiveSpeed + 6)

        let cell = CAEmitterCell()
        cell.contents = image
        cell.birthRate = birthRate
        cell.lifetime = lifetime
        cell.lifetimeRange = min(lifetime * 0.12, 2.5)
        cell.velocity = velocity
        cell.velocityRange = velocityRange
        cell.emissionLongitude = -.pi / 2
        cell.emissionRange = .pi / 8
        cell.yAcceleration = -3.2
        cell.xAcceleration = xAccel
        cell.spin = spin
        cell.spinRange = spin * 1.8
        cell.scale = scale
        cell.scaleRange = scaleRange
        cell.alphaRange = 0.18
        cell.alphaSpeed = -0.004
        cell.color = NSColor.white.withAlphaComponent(CGFloat(alpha)).cgColor
        emitter.emitterCells = [cell]
    }

    private func addWindSway(to emitter: CAEmitterLayer, distance: CGFloat, duration: CFTimeInterval) {
        let sway = CABasicAnimation(keyPath: "emitterPosition.x")
        sway.fromValue = bounds.midX - distance
        sway.toValue = bounds.midX + distance
        sway.duration = duration
        sway.autoreverses = true
        sway.repeatCount = .infinity
        sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        emitter.add(sway, forKey: "windSway")
    }

    private func setupSnowDrift() {
        snowDriftLayer.fillColor = NSColor.white.withAlphaComponent(0.76).cgColor
        snowDriftLayer.shadowColor = NSColor.white.cgColor
        snowDriftLayer.shadowRadius = 11
        snowDriftLayer.shadowOpacity = 0.52
        snowDriftLayer.shadowOffset = .zero
        snowDriftLayer.zPosition = 5
        layer?.addSublayer(snowDriftLayer)
    }

    private func updateSnowDriftPath() {
        let width = bounds.width
        let baseHeight: CGFloat = min(max(bounds.height * 0.015, 10), 20)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: width, y: 0))
        path.addLine(to: CGPoint(x: width, y: baseHeight * 0.72))

        let segments = max(Int(width / 74), 12)
        let step = width / CGFloat(segments)
        for index in stride(from: segments, through: 1, by: -1) {
            let endX = CGFloat(index - 1) * step
            let midX = CGFloat(index) * step - step / 2
            let phase = CGFloat(index) * 1.71
            let crest = baseHeight * (0.76 + 0.24 * abs(sin(phase)))
            path.addQuadCurve(
                to: CGPoint(x: endX, y: baseHeight * 0.72),
                control: CGPoint(x: midX, y: crest)
            )
        }
        path.closeSubpath()
        snowDriftLayer.path = path

        // A slow breathing glow makes the snowbank feel softly lit by the falling flakes.
        if snowDriftLayer.animation(forKey: "snowGlow") == nil {
            let glow = CABasicAnimation(keyPath: "shadowOpacity")
            glow.fromValue = 0.28
            glow.toValue = 0.68
            glow.duration = 3.2
            glow.autoreverses = true
            glow.repeatCount = .infinity
            glow.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            snowDriftLayer.add(glow, forKey: "snowGlow")
        }
    }

    private func setupTwinkles() {
        twinkleContainer.zPosition = 6
    }

    private func rebuildTwinklesIfNeeded() {
        let count = min(max(Int(bounds.width * bounds.height / 260_000), 8), 30)
        guard count != lastTwinkleCount else { return }
        lastTwinkleCount = count
        twinkleContainer.sublayers?.forEach { $0.removeFromSuperlayer() }
        twinkles.removeAll()

        for index in 0..<count {
            let size: CGFloat = index.isMultiple(of: 4) ? 14 : 10
            let star = CAShapeLayer()
            star.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            star.position = twinklePosition(for: index)
            star.path = makeStarPath(in: star.bounds)
            star.fillColor = NSColor.white.cgColor
            star.shadowColor = NSColor.white.cgColor
            star.shadowRadius = 6
            star.shadowOpacity = 0.7
            star.opacity = 0
            twinkleContainer.addSublayer(star)
            twinkles.append(star)
            animateTwinkle(star, index: index)
        }
    }

    private func layoutTwinkles() {
        for (index, star) in twinkles.enumerated() {
            star.position = twinklePosition(for: index)
        }
    }

    private func twinklePosition(for index: Int) -> CGPoint {
        let horizontalFraction = CGFloat((Double(index) * 0.61803398875 + 0.13).truncatingRemainder(dividingBy: 1))
        let verticalFraction = CGFloat((Double(index) * 0.75487766625 + 0.21).truncatingRemainder(dividingBy: 1))
        let safeWidth = max(bounds.width - 32, 0)
        let safeHeight = max(bounds.height - 72, 0)
        return CGPoint(x: 16 + safeWidth * horizontalFraction, y: 34 + safeHeight * verticalFraction)
    }

    private func animateTwinkle(_ star: CAShapeLayer, index: Int) {
        let duration = 1.8 + Double(index % 5) * 0.42
        let pulse = CAKeyframeAnimation(keyPath: "opacity")
        pulse.values = [0.02, 0.68, 0.12, 0.9, 0.02]
        pulse.keyTimes = [0, 0.22, 0.5, 0.76, 1]
        pulse.duration = duration
        pulse.beginTime = CACurrentMediaTime() + Double(index) * 0.31
        pulse.repeatCount = .infinity
        pulse.isRemovedOnCompletion = false
        pulse.fillMode = .both
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        star.add(pulse, forKey: "twinkle")

        let scale = CAKeyframeAnimation(keyPath: "transform.scale")
        scale.values = [0.55, 1.12, 0.8, 1.2, 0.55]
        scale.keyTimes = pulse.keyTimes
        scale.duration = duration
        scale.beginTime = pulse.beginTime
        scale.repeatCount = .infinity
        scale.isRemovedOnCompletion = false
        scale.fillMode = .both
        star.add(scale, forKey: "twinkleScale")

        let rotation = CABasicAnimation(keyPath: "transform.rotation.z")
        rotation.fromValue = 0
        rotation.toValue = CGFloat.pi * 2
        rotation.duration = 12 + Double(index % 4) * 2
        rotation.repeatCount = .infinity
        rotation.isRemovedOnCompletion = false
        star.add(rotation, forKey: "slowTurn")
    }

    private func makeStarPath(in rect: CGRect) -> CGPath {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) * 0.48
        let inner = outer * 0.24
        let path = CGMutablePath()
        for point in 0..<8 {
            let radius = point.isMultiple(of: 2) ? outer : inner
            let angle = CGFloat(point) * .pi / 4 - .pi / 2
            let position = CGPoint(
                x: center.x + cos(angle) * radius,
                y: center.y + sin(angle) * radius
            )
            if point == 0 {
                path.move(to: position)
            } else {
                path.addLine(to: position)
            }
        }
        path.closeSubpath()
        return path
    }

    private func makeSoftSnowflakeImage(size: CGFloat) -> CGImage? {
        let imageSize = NSSize(width: size, height: size)
        let image = NSImage(size: imageSize)
        image.lockFocus()
        let rect = NSRect(origin: .zero, size: imageSize)
        let gradient = NSGradient(
            colors: [
                NSColor.white,
                NSColor.white.withAlphaComponent(0.88),
                NSColor.white.withAlphaComponent(0.12)
            ]
        )
        gradient?.draw(in: NSBezierPath(ovalIn: rect), relativeCenterPosition: .zero)
        image.unlockFocus()
        var proposedRect = NSRect(origin: .zero, size: imageSize)
        return image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil)
    }

    private func makeCrystalSnowflakeImage(size: CGFloat) -> CGImage? {
        let imageSize = NSSize(width: size, height: size)
        let image = NSImage(size: imageSize)
        image.lockFocus()
        let center = CGPoint(x: size / 2, y: size / 2)
        let radius = size * 0.39
        let path = NSBezierPath()
        path.lineWidth = max(size * 0.055, 0.8)
        path.lineCapStyle = .round

        for arm in 0..<6 {
            let angle = CGFloat(arm) * .pi / 3
            let direction = CGPoint(x: cos(angle), y: sin(angle))
            let tip = CGPoint(x: center.x + direction.x * radius, y: center.y + direction.y * radius)
            path.move(to: center)
            path.line(to: tip)

            let branchBase = CGPoint(
                x: center.x + direction.x * radius * 0.60,
                y: center.y + direction.y * radius * 0.60
            )
            let branchLength = radius * 0.34
            for side: CGFloat in [-1, 1] {
                let branchAngle = angle + side * .pi / 3
                let branchTip = CGPoint(
                    x: branchBase.x + cos(branchAngle) * branchLength,
                    y: branchBase.y + sin(branchAngle) * branchLength
                )
                path.move(to: branchBase)
                path.line(to: branchTip)
            }
        }

        NSColor.white.setStroke()
        path.stroke()
        image.unlockFocus()
        var proposedRect = NSRect(origin: .zero, size: imageSize)
        return image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil)
    }

    private func makeSparkleImage(size: CGFloat) -> CGImage? {
        let imageSize = NSSize(width: size, height: size)
        let image = NSImage(size: imageSize)
        image.lockFocus()
        let center = CGPoint(x: size / 2, y: size / 2)
        let path = NSBezierPath()
        path.lineWidth = max(size * 0.065, 1)
        path.lineCapStyle = .round
        path.move(to: CGPoint(x: center.x, y: size * 0.10))
        path.line(to: CGPoint(x: center.x, y: size * 0.90))
        path.move(to: CGPoint(x: size * 0.10, y: center.y))
        path.line(to: CGPoint(x: size * 0.90, y: center.y))
        path.move(to: CGPoint(x: size * 0.22, y: size * 0.22))
        path.line(to: CGPoint(x: size * 0.78, y: size * 0.78))
        path.move(to: CGPoint(x: size * 0.22, y: size * 0.78))
        path.line(to: CGPoint(x: size * 0.78, y: size * 0.22))
        NSColor.white.setStroke()
        path.stroke()
        image.unlockFocus()
        var proposedRect = NSRect(origin: .zero, size: imageSize)
        return image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil)
    }
}
