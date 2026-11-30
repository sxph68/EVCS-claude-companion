import AppKit
import EVCSCore
import QuartzCore

/// What the status bubble says.
struct StatusInfo: Equatable {
    var project: String
    var state: String
    var activity: String
    var since: String
}

/// Shows one robot with Core Animation layers: shadow, voxel sprite, particles, the emoji bubble
/// and the status bubble. Every image is rendered once and cached; each frame only moves layers,
/// so the GPU does the work and the CPU stays near idle.
final class RobotView: NSView {
    var frameData: RobotFrame?
    /// The robot pre-rendered for the current pose (see `RobotView.render`).
    var sprite: CGImage?
    var onFloor = true
    var status: StatusInfo?

    var onMouseDown: ((NSEvent) -> Void)?
    var onMouseDragged: ((NSEvent) -> Void)?
    var onMouseUp: ((NSEvent) -> Void)?
    var onRightClick: ((NSEvent) -> Void)?

    private static let bubbleFont = NSFont.systemFont(ofSize: 15, weight: .semibold)
    private static let dark = NSColor(srgbRed: 0x23 / 255.0, green: 0x26 / 255.0, blue: 0x2d / 255.0, alpha: 1)
    private static let zzzColor = NSColor(srgbRed: 0x8a / 255.0, green: 0x8f / 255.0, blue: 0x99 / 255.0, alpha: 1)

    private let root = CALayer()
    private let shadowLayer = CAShapeLayer()
    private let robotLayer = CALayer()
    private let bubbleLayer = CALayer()
    private let statusLayer = CALayer()
    private var particleLayers: [CALayer] = []

    private var imageCache: [String: (image: CGImage, anchor: CGPoint, size: CGSize)] = [:]
    private var cacheScale: CGFloat = 0
    private var shownStatus: StatusInfo?

    override init(frame: NSRect) {
        super.init(frame: frame)
        root.isGeometryFlipped = true
        root.frame = bounds
        layer = root          // layer-hosting: we manage the layers ourselves
        wantsLayer = true
        for l in [shadowLayer, robotLayer, bubbleLayer, statusLayer] as [CALayer] {
            l.actions = Self.noAnimations
            root.addSublayer(l)
        }
        shadowLayer.fillColor = NSColor.black.cgColor
        robotLayer.bounds = CGRect(origin: .zero, size: Self.spriteRect.size)
        robotLayer.anchorPoint = CGPoint(x: -Self.spriteRect.minX / Self.spriteRect.width,
                                         y: -Self.spriteRect.minY / Self.spriteRect.height)
        robotLayer.magnificationFilter = .linear
        statusLayer.anchorPoint = .zero
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) { onMouseDown?(event) }
    override func mouseDragged(with event: NSEvent) { onMouseDragged?(event) }
    override func mouseUp(with event: NSEvent) { onMouseUp?(event) }
    override func rightMouseDown(with event: NSEvent) { onRightClick?(event) }

    private static let noAnimations: [String: CAAction] = [
        "position": NSNull(), "bounds": NSNull(), "transform": NSNull(), "contents": NSNull(),
        "opacity": NSNull(), "hidden": NSNull(), "path": NSNull(), "fillColor": NSNull(),
        "backgroundColor": NSNull(), "anchorPoint": NSNull(), "contentsScale": NSNull(),
    ]

    /// The transform from robot space (feet at 0,0) to view space for a frame.
    static func transform(_ f: RobotFrame) -> CGAffineTransform {
        CGAffineTransform(translationX: RobotPanel.feet.x + f.dx, y: RobotPanel.feet.y - f.lift)
            .rotated(by: f.rotation)
            .scaledBy(x: f.scaleX, y: f.scaleY)
    }

    /// Where the status bubble is drawn, in view coordinates.
    static func statusRect(_ info: StatusInfo, _ f: RobotFrame) -> CGRect {
        let lines = statusLines(info)
        let width = min(244, max(140, lines.map { $0.size().width }.max() ?? 0) + 24)
        let height = CGFloat(lines.count) * 18 + 14
        let cx = RobotPanel.feet.x + f.dx
        let bottom = RobotPanel.feet.y - f.lift - 102
        let x = min(max(cx - width / 2, 8), RobotPanel.size.width - 8 - width)
        return CGRect(x: x, y: max(4, bottom - height), width: width, height: height)
    }

    /// The area around the feet (robot space, y down) that any pose fits in.
    static let spriteRect = CGRect(x: -48, y: -106, width: 112, height: 116)

    /// Draws the voxel faces once into an image, at the screen's pixel density.
    static func render(_ quads: [Quad], pixelScale: CGFloat) -> CGImage? {
        draw(size: spriteRect.size, pixelScale: pixelScale) { ctx in
            ctx.translateBy(x: -spriteRect.minX, y: -spriteRect.minY)
            ctx.setLineWidth(0.6)
            ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.07))
            ctx.setLineJoin(.round)
            for q in quads {
                ctx.beginPath()
                ctx.addLines(between: q.points)
                ctx.closePath()
                ctx.setFillColor(CGColor(srgbRed: q.color.r, green: q.color.g, blue: q.color.b, alpha: 1))
                ctx.drawPath(using: .fillStroke)
            }
        }
    }

    /// Renders into a bitmap whose coordinates are points with y growing downward.
    private static func draw(size: CGSize, pixelScale: CGFloat, _ body: (CGContext) -> Void) -> CGImage? {
        let w = max(1, Int((size.width * pixelScale).rounded(.up)))
        let h = max(1, Int((size.height * pixelScale).rounded(.up)))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: pixelScale, y: -pixelScale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        body(ctx)
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }

    // MARK: - Per-frame update

    /// Moves the layers to match `frameData`. Cheap: no pixels are redrawn unless a new image is needed.
    func apply(pixelScale: CGFloat) {
        guard let f = frameData else { return }
        if pixelScale != cacheScale {
            imageCache.removeAll()
            cacheScale = pixelScale
            shownStatus = nil
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let feetX = RobotPanel.feet.x + f.dx
        let feetY = RobotPanel.feet.y - f.lift

        // Ground shadow stays on the floor.
        shadowLayer.isHidden = !onFloor
        if onFloor {
            let lift = max(0, f.lift)
            let rx = max(8, 40 - lift * 0.3)
            shadowLayer.path = CGPath(ellipseIn: CGRect(x: feetX - rx, y: RobotPanel.feet.y + 2 - 9, width: rx * 2, height: 18), transform: nil)
            shadowLayer.opacity = Float(0.1 - min(lift, 50) / 700)
        }

        // Robot sprite.
        robotLayer.contents = sprite
        robotLayer.contentsScale = pixelScale
        robotLayer.position = CGPoint(x: feetX, y: feetY)
        robotLayer.setAffineTransform(CGAffineTransform(rotationAngle: f.rotation).scaledBy(x: f.scaleX, y: f.scaleY))

        // Particles.
        while particleLayers.count < f.particles.count {
            let l = CALayer()
            l.actions = Self.noAnimations
            root.insertSublayer(l, below: bubbleLayer)
            particleLayers.append(l)
        }
        for (i, l) in particleLayers.enumerated() {
            guard i < f.particles.count else { l.isHidden = true; continue }
            let p = f.particles[i]
            l.isHidden = false
            l.opacity = Float(max(0, min(1, p.alpha)))
            let x = feetX + p.dx, y = feetY + p.dy
            switch p.kind {
            case .confetti(let c):
                l.contents = nil
                l.backgroundColor = CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1)
                l.anchorPoint = .zero
                l.bounds = CGRect(x: 0, y: 0, width: p.size, height: p.size)
                l.position = CGPoint(x: x, y: y)
            case .emoji(let e):
                place(l, text(e, font: .systemFont(ofSize: p.size.rounded()), color: .black), at: CGPoint(x: x, y: y))
            case .zzz:
                place(l, text("z", font: .boldSystemFont(ofSize: p.size.rounded()), color: Self.zzzColor), at: CGPoint(x: x, y: y))
            }
        }

        // Bubbles.
        if let status {
            bubbleLayer.isHidden = true
            let rect = Self.statusRect(status, f)
            let tail = tailX(rect, f) - rect.minX
            // Re-render only when the words change or the tail has to move to keep pointing at the robot.
            if status != shownStatus || abs(tail - (shownTail ?? -100)) > 1, let img = statusImage(status, tail: tail) {
                statusLayer.contents = img
                statusLayer.contentsScale = pixelScale
                shownStatus = status
                shownTail = tail
            }
            statusLayer.isHidden = false
            statusLayer.bounds = CGRect(x: 0, y: 0, width: rect.width + 2, height: rect.height + 10)
            statusLayer.position = CGPoint(x: rect.minX - 1, y: rect.minY - 1)
        } else {
            statusLayer.isHidden = true
            shownStatus = nil
            shownTail = nil
            if let t = f.bubble, let b = bubble(t) {
                bubbleLayer.isHidden = false
                bubbleLayer.contents = b.image
                bubbleLayer.contentsScale = pixelScale
                bubbleLayer.bounds = CGRect(origin: .zero, size: b.size)
                bubbleLayer.anchorPoint = CGPoint(x: b.anchor.x / b.size.width, y: b.anchor.y / b.size.height)
                bubbleLayer.position = CGPoint(x: feetX + f.bubbleShakeX, y: feetY - 100)
                bubbleLayer.setAffineTransform(CGAffineTransform(scaleX: f.bubbleScale, y: f.bubbleScale))
            } else {
                bubbleLayer.isHidden = true
            }
        }
    }

    private var shownTail: CGFloat?

    private func tailX(_ rect: CGRect, _ f: RobotFrame) -> CGFloat {
        min(max(RobotPanel.feet.x + f.dx, rect.minX + 14), rect.maxX - 14)
    }

    private func place(_ l: CALayer, _ img: (image: CGImage, anchor: CGPoint, size: CGSize)?, at p: CGPoint) {
        guard let img else { l.isHidden = true; return }
        l.backgroundColor = nil
        l.contents = img.image
        l.contentsScale = cacheScale
        l.bounds = CGRect(origin: .zero, size: img.size)
        l.anchorPoint = CGPoint(x: img.anchor.x / img.size.width, y: img.anchor.y / img.size.height)
        l.position = p
    }

    // MARK: - Cached images

    /// Canvas-style text: the anchor is the horizontal center on the baseline.
    private func text(_ s: String, font: NSFont, color: NSColor) -> (image: CGImage, anchor: CGPoint, size: CGSize)? {
        let key = "t|\(s)|\(font.fontName)|\(font.pointSize)|\(color.description)"
        if let c = imageCache[key] { return c }
        let str = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
        let size = CGSize(width: ceil(str.size().width) + 2, height: ceil(font.ascender - font.descender) + 2)
        guard let img = Self.draw(size: size, pixelScale: cacheScale, { _ in str.draw(at: CGPoint(x: 1, y: 1)) }) else { return nil }
        let entry = (img, CGPoint(x: size.width / 2, y: 1 + font.ascender), size)
        imageCache[key] = entry
        return entry
    }

    /// The mockup's `bubble()`: white rounded box, tail pointing down at the robot. Anchor = (x, y) of the mockup call.
    private func bubble(_ text: String) -> (image: CGImage, anchor: CGPoint, size: CGSize)? {
        let key = "b|\(text)"
        if let c = imageCache[key] { return c }
        let str = NSAttributedString(string: text, attributes: [.font: Self.bubbleFont, .foregroundColor: Self.dark])
        let w = ceil(str.size().width) + 22, h: CGFloat = 30
        let size = CGSize(width: w + 2, height: h + 10)
        let anchor = CGPoint(x: size.width / 2, y: h + 1)
        let img = Self.draw(size: size, pixelScale: cacheScale) { ctx in
            ctx.translateBy(x: anchor.x, y: anchor.y)
            ctx.addPath(CGPath(roundedRect: CGRect(x: -w / 2, y: -h, width: w, height: h), cornerWidth: 10, cornerHeight: 10, transform: nil))
            ctx.setFillColor(.white)
            ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.12))
            ctx.setLineWidth(1)
            ctx.drawPath(using: .fillStroke)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -6, y: -1))
            ctx.addLine(to: CGPoint(x: 0, y: 7))
            ctx.addLine(to: CGPoint(x: 6, y: -1))
            ctx.closePath()
            ctx.fillPath()
            let s = str.size()
            str.draw(at: CGPoint(x: -s.width / 2, y: -h / 2 + 1 - s.height / 2))
        }
        guard let img else { return nil }
        let entry = (img, anchor, size)
        imageCache[key] = entry
        return entry
    }

    private static func statusLines(_ info: StatusInfo) -> [NSAttributedString] {
        let gray = NSColor(srgbRed: 0x6b / 255.0, green: 0x70 / 255.0, blue: 0x78 / 255.0, alpha: 1)
        func line(_ s: String, _ font: NSFont, _ color: NSColor) -> NSAttributedString {
            let p = NSMutableParagraphStyle()
            p.lineBreakMode = .byTruncatingTail
            return NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: p])
        }
        return [
            line(info.project, .systemFont(ofSize: 14, weight: .bold), dark),
            line(info.state, .systemFont(ofSize: 13, weight: .semibold), dark),
            line(info.activity, .systemFont(ofSize: 12.5), dark),
            line(info.since, .systemFont(ofSize: 12), gray),
        ]
    }

    /// The status card with its tail at `tail` points from the card's left edge.
    private func statusImage(_ info: StatusInfo, tail: CGFloat? = nil) -> CGImage? {
        let lines = Self.statusLines(info)
        let width = min(244, max(140, lines.map { $0.size().width }.max() ?? 0) + 24)
        let height = CGFloat(lines.count) * 18 + 14
        let tipX = tail ?? width / 2
        return Self.draw(size: CGSize(width: width + 2, height: height + 10), pixelScale: cacheScale) { ctx in
            ctx.translateBy(x: 1, y: 1)
            let rect = CGRect(x: 0, y: 0, width: width, height: height)
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil))
            ctx.setFillColor(.white)
            ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.12))
            ctx.setLineWidth(1)
            ctx.drawPath(using: .fillStroke)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: tipX - 6, y: height - 1))
            ctx.addLine(to: CGPoint(x: tipX, y: height + 7))
            ctx.addLine(to: CGPoint(x: tipX + 6, y: height - 1))
            ctx.closePath()
            ctx.fillPath()
            for (i, line) in lines.enumerated() {
                line.draw(in: CGRect(x: 12, y: 7 + CGFloat(i) * 18, width: width - 24, height: 18))
            }
        }
    }
}
