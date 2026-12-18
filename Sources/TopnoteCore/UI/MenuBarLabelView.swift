import AppKit
import QuartzCore

public enum MenuBarTextMetrics {
    public static let fontSize: CGFloat = 13
    public static let horizontalPadding: CGFloat = 12
    public static let statusBarHeight: CGFloat = 22
    public static let marqueeGap: CGFloat = 32
    public static let marqueeSpeed: CGFloat = 24 // points per second
    public static let equalizerWidth: CGFloat = 11
    public static let equalizerSpacing: CGFloat = 6
    public static let equalizerSlotWidth: CGFloat = equalizerWidth + equalizerSpacing

    @MainActor
    public static func measuredWidth(for text: String) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let font = NSFont.systemFont(ofSize: fontSize, weight: .medium)
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let size = (text as NSString).size(withAttributes: attributes)
        return ceil(size.width)
    }
}

public struct MenuBarLabelConfig: Equatable, Sendable {
    public let text: String
    public let measuredTextWidth: CGFloat
    public let maxWidth: CGFloat
    public let enableMarquee: Bool
    public let showEqualizer: Bool
    public let isPlaying: Bool
    public let isDimmed: Bool

    public init(
        text: String,
        measuredTextWidth: CGFloat,
        maxWidth: CGFloat,
        enableMarquee: Bool,
        showEqualizer: Bool = false,
        isPlaying: Bool = true,
        isDimmed: Bool = false
    ) {
        self.text = text
        self.measuredTextWidth = measuredTextWidth
        self.maxWidth = maxWidth
        self.enableMarquee = enableMarquee
        self.showEqualizer = showEqualizer
        self.isPlaying = isPlaying
        self.isDimmed = isDimmed
    }

    public var leadingAccessoryWidth: CGFloat {
        showEqualizer ? MenuBarTextMetrics.equalizerSlotWidth : 0
    }

    public var contentWidth: CGFloat {
        max(maxWidth - MenuBarTextMetrics.horizontalPadding - leadingAccessoryWidth, 20)
    }

    public var needsScroll: Bool {
        enableMarquee && isPlaying && measuredTextWidth > contentWidth + 1
    }

    public var cycleDistance: CGFloat {
        measuredTextWidth + MenuBarTextMetrics.marqueeGap
    }

    public var scrollDuration: Double {
        Double(cycleDistance / MenuBarTextMetrics.marqueeSpeed)
    }
}

/// Core Animation-backed menu bar label that renders a seamless dual-copy strip
/// into a Retina CALayer so it loops continuously without clipping or stalling.
@MainActor
public final class MenuBarMarqueeView: NSView {
    private static let marqueeAnimationKey = "topnote.marquee.translation"
    private static let equalizerAnimationKey = "topnote.equalizer.height"

    private let clipLayer = CALayer()
    private let stripLayer = CALayer()
    private let fadeMaskLayer = CAGradientLayer()
    private let equalizerLayer = CALayer()
    private var equalizerBars: [CALayer] = []
    private var isEqualizerAnimating = false

    private var config = MenuBarLabelConfig(text: "", measuredTextWidth: 0, maxWidth: 40, enableMarquee: true)
    private var activeAnimationCycleDistance: CGFloat?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupLayers()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    public func configure(_ newConfig: MenuBarLabelConfig) {
        guard newConfig != config else { return }
        let textChanged = newConfig.text != config.text
        config = newConfig

        if textChanged || !newConfig.needsScroll {
            stopMarqueeAnimation()
        }

        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        needsLayout = true
        if window != nil {
            refreshStripContentsAndLayout()
        }
    }

    public override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshStripContentsAndLayout()
    }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        refreshStripContentsAndLayout()
    }

    public override func layout() {
        super.layout()
        refreshStripContentsAndLayout()
    }

    private func setupLayers() {
        wantsLayer = true
        guard let rootLayer = layer else { return }

        clipLayer.masksToBounds = true
        rootLayer.addSublayer(clipLayer)

        stripLayer.anchorPoint = CGPoint(x: 0, y: 0)
        stripLayer.position = CGPoint(x: 0, y: 0)
        clipLayer.addSublayer(stripLayer)

        equalizerLayer.isHidden = true
        rootLayer.addSublayer(equalizerLayer)
        for _ in 0..<3 {
            let bar = CALayer()
            bar.anchorPoint = CGPoint(x: 0.5, y: 0.0)
            bar.cornerRadius = 1.0
            equalizerLayer.addSublayer(bar)
            equalizerBars.append(bar)
        }

        fadeMaskLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
        fadeMaskLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
        fadeMaskLayer.colors = [
            NSColor.clear.cgColor,
            NSColor.black.cgColor,
            NSColor.black.cgColor,
            NSColor.clear.cgColor
        ]
        fadeMaskLayer.locations = [0.0, 0.05, 0.93, 1.0]
    }

    private func refreshStripContentsAndLayout() {
        let bounds = self.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }

        let inset = MenuBarTextMetrics.horizontalPadding / 2
        let accessoryWidth = config.leadingAccessoryWidth
        let availableWidth = max(bounds.width - MenuBarTextMetrics.horizontalPadding - accessoryWidth, 20)
        let scale = max(window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0, 1.0)

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        layer?.opacity = config.isDimmed ? 0.52 : 1.0
        updateEqualizerLayout(inset: inset, height: bounds.height, scale: scale)

        clipLayer.frame = CGRect(x: inset + accessoryWidth, y: 0, width: availableWidth, height: bounds.height)
        stripLayer.contentsScale = scale

        if config.needsScroll {
            let textWidth = config.measuredTextWidth
            let cycleDistance = config.cycleDistance
            let stripWidth = cycleDistance + textWidth

            stripLayer.bounds = CGRect(x: 0, y: 0, width: stripWidth, height: bounds.height)
            stripLayer.position = CGPoint(x: 0, y: 0)
            stripLayer.contents = renderStripImage(
                text: config.text,
                textWidth: textWidth,
                height: bounds.height,
                scale: scale,
                duplicate: true
            )

            fadeMaskLayer.frame = clipLayer.bounds
            if clipLayer.mask !== fadeMaskLayer {
                clipLayer.mask = fadeMaskLayer
            }
            CATransaction.commit()

            updateMarqueeAnimationIfNeeded(cycleDistance: cycleDistance)
        } else {
            stopMarqueeAnimation()
            stripLayer.bounds = CGRect(x: 0, y: 0, width: availableWidth, height: bounds.height)
            stripLayer.position = CGPoint(x: 0, y: 0)
            stripLayer.contents = renderStripImage(
                text: config.text,
                textWidth: availableWidth,
                height: bounds.height,
                scale: scale,
                duplicate: false
            )
            clipLayer.mask = nil
            CATransaction.commit()
        }
    }

    private func updateMarqueeAnimationIfNeeded(cycleDistance: CGFloat) {
        guard config.needsScroll, cycleDistance > 0 else {
            stopMarqueeAnimation()
            return
        }

        if activeAnimationCycleDistance == cycleDistance,
           stripLayer.animation(forKey: Self.marqueeAnimationKey) != nil {
            return
        }

        stripLayer.removeAnimation(forKey: Self.marqueeAnimationKey)

        let animation = CABasicAnimation(keyPath: "transform.translation.x")
        animation.fromValue = 0.0
        animation.toValue = -cycleDistance
        animation.duration = Double(cycleDistance / MenuBarTextMetrics.marqueeSpeed)
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        animation.isRemovedOnCompletion = false
        animation.fillMode = .forwards

        stripLayer.add(animation, forKey: Self.marqueeAnimationKey)
        activeAnimationCycleDistance = cycleDistance
    }

    private func stopMarqueeAnimation() {
        stripLayer.removeAnimation(forKey: Self.marqueeAnimationKey)
        activeAnimationCycleDistance = nil
    }

    private func updateEqualizerLayout(inset: CGFloat, height: CGFloat, scale: CGFloat) {
        guard config.showEqualizer else {
            equalizerLayer.isHidden = true
            stopEqualizerAnimation()
            return
        }

        equalizerLayer.isHidden = false
        let eqWidth = MenuBarTextMetrics.equalizerWidth
        let eqHeight: CGFloat = 11
        let eqY = floor((height - eqHeight) / 2.0)
        equalizerLayer.frame = CGRect(x: inset, y: eqY, width: eqWidth, height: eqHeight)

        let barWidth: CGFloat = 2.2
        let barSpacing: CGFloat = 2.2
        let restingHeights: [CGFloat] = [3.5, 5.5, 4.0]
        var barColor: CGColor = NSColor.labelColor.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            barColor = NSColor.labelColor.cgColor
        }

        for (idx, bar) in equalizerBars.enumerated() {
            bar.contentsScale = scale
            bar.backgroundColor = barColor
            let centerX = CGFloat(idx) * (barWidth + barSpacing) + barWidth / 2.0
            bar.position = CGPoint(x: centerX, y: 0)
            bar.bounds = CGRect(x: 0, y: 0, width: barWidth, height: restingHeights[idx])
        }

        if config.isPlaying {
            startEqualizerAnimationIfNeeded()
        } else {
            stopEqualizerAnimation()
        }
    }

    private func startEqualizerAnimationIfNeeded() {
        guard !isEqualizerAnimating else { return }
        let keyframes: [[CGFloat]] = [
            [3.0, 10.5, 4.5, 8.5, 3.0],
            [8.5, 3.5, 11.0, 5.0, 8.5],
            [4.5, 9.0, 3.0, 10.0, 4.5]
        ]
        let durations: [CFTimeInterval] = [1.05, 0.88, 1.18]

        for (idx, bar) in equalizerBars.enumerated() {
            let anim = CAKeyframeAnimation(keyPath: "bounds.size.height")
            anim.values = keyframes[idx]
            anim.duration = durations[idx]
            anim.repeatCount = .infinity
            anim.calculationMode = .linear
            anim.isRemovedOnCompletion = false
            bar.add(anim, forKey: Self.equalizerAnimationKey)
        }
        isEqualizerAnimating = true
    }

    private func stopEqualizerAnimation() {
        guard isEqualizerAnimating else { return }
        for bar in equalizerBars {
            bar.removeAnimation(forKey: Self.equalizerAnimationKey)
        }
        isEqualizerAnimating = false
    }

    private func renderStripImage(
        text: String,
        textWidth: CGFloat,
        height: CGFloat,
        scale: CGFloat,
        duplicate: Bool
    ) -> CGImage? {
        guard !text.isEmpty, textWidth > 0, height > 0 else { return nil }

        let totalWidth = duplicate ? (textWidth + MenuBarTextMetrics.marqueeGap + textWidth) : textWidth
        let pixelWidth = max(Int(ceil(totalWidth * scale)), 1)
        let pixelHeight = max(Int(ceil(height * scale)), 1)

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelWidth,
            pixelsHigh: pixelHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }
        rep.size = NSSize(width: totalWidth, height: height)

        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.shouldAntialias = true

        effectiveAppearance.performAsCurrentDrawingAppearance {
            let font = NSFont.systemFont(ofSize: MenuBarTextMetrics.fontSize, weight: .medium)
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineBreakMode = duplicate ? .byClipping : .byTruncatingTail

            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: paragraphStyle
            ]

            let attrString = NSAttributedString(string: text, attributes: attributes)
            let textSize = attrString.size()
            let drawHeight = ceil(textSize.height)
            let y = floor((height - drawHeight) / 2.0)

            attrString.draw(in: NSRect(x: 0, y: y, width: ceil(textWidth), height: drawHeight))

            if duplicate {
                let secondX = textWidth + MenuBarTextMetrics.marqueeGap
                attrString.draw(in: NSRect(x: secondX, y: y, width: ceil(textWidth), height: drawHeight))
            }
        }

        NSGraphicsContext.restoreGraphicsState()
        return rep.cgImage
    }
}
