import AppKit
import EVCSCore

/// What the status bubble says.
struct StatusInfo {
    var project: String
    var state: String
    var activity: String
    var since: String
}

/// Draws one robot: shadow, voxels, particles, the emoji bubble and the status bubble.
final class RobotView: NSView {
    var frameData: RobotFrame?
    var quads: [Quad] = []
    var onFloor = true
    var status: StatusInfo?

    var onMouseDown: ((NSEvent) -> Void)?
    var onMouseDragged: ((NSEvent) -> Void)?
    var onMouseUp: ((NSEvent) -> Void)?

    private static let bubbleFont = NSFont.systemFont(ofSize: 15, weight: .semibold)
    private static let dark = NSColor(srgbRed: 0x23 / 255.0, green: 0x26 / 255.0, blue: 0x2d / 255.0, alpha: 1)

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) { onMouseDown?(event) }
    override func mouseDragged(with event: NSEvent) { onMouseDragged?(event) }
    override func mouseUp(with event: NSEvent) { onMouseUp?(event) }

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

    override func draw(_ dirtyRect: NSRect) {
        guard let f = frameData, let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        let feetX = RobotPanel.feet.x + f.dx
        let feetY = RobotPanel.feet.y - f.lift

        // Ground shadow stays on the floor.
        if onFloor {
            let lift = max(0, f.lift)
            let alpha = 0.1 - min(lift, 50) / 700
            let rx = max(8, 40 - lift * 0.3)
            ctx.setFillColor(NSColor(white: 0, alpha: alpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: feetX - rx, y: RobotPanel.feet.y + 2 - 9, width: rx * 2, height: 18))
        }

        // Voxels.
        ctx.saveGState()
        ctx.concatenate(Self.transform(f))
        ctx.setLineWidth(0.6)
        ctx.setStrokeColor(NSColor(white: 0, alpha: 0.07).cgColor)
        ctx.setLineJoin(.round)
        for q in quads {
            ctx.beginPath()
            ctx.addLines(between: q.points)
            ctx.closePath()
            ctx.setFillColor(CGColor(srgbRed: q.color.r, green: q.color.g, blue: q.color.b, alpha: 1))
            ctx.drawPath(using: .fillStroke)
        }
        ctx.restoreGState()

        // Particles.
        for p in f.particles {
            let x = feetX + p.dx, y = feetY + p.dy
            ctx.saveGState()
            ctx.setAlpha(max(0, min(1, p.alpha)))
            switch p.kind {
            case .emoji(let e):
                drawText(e, font: .systemFont(ofSize: p.size), color: .black, centerX: x, baseline: y)
            case .confetti(let c):
                ctx.setFillColor(CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1))
                ctx.fill(CGRect(x: x, y: y, width: p.size, height: p.size))
            case .zzz:
                drawText("z", font: .boldSystemFont(ofSize: p.size),
                         color: NSColor(srgbRed: 0x8a / 255.0, green: 0x8f / 255.0, blue: 0x99 / 255.0, alpha: 1),
                         centerX: x, baseline: y)
            }
            ctx.restoreGState()
        }

        if let status {
            drawStatus(status, f, ctx)
        } else if let text = f.bubble {
            drawBubble(text, x: feetX + f.bubbleShakeX, y: feetY - 100, scale: f.bubbleScale, ctx)
        }
    }

    // MARK: - Pieces

    /// The mockup's `bubble()`: white rounded box, tail pointing down at the robot.
    private func drawBubble(_ text: String, x: CGFloat, y: CGFloat, scale: CGFloat, _ ctx: CGContext) {
        let str = NSAttributedString(string: text, attributes: [.font: Self.bubbleFont, .foregroundColor: Self.dark])
        let w = str.size().width + 22, h: CGFloat = 30
        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        ctx.scaleBy(x: scale, y: scale)
        let box = CGPath(roundedRect: CGRect(x: -w / 2, y: -h, width: w, height: h), cornerWidth: 10, cornerHeight: 10, transform: nil)
        ctx.addPath(box)
        ctx.setFillColor(.white)
        ctx.setStrokeColor(NSColor(white: 0, alpha: 0.12).cgColor)
        ctx.setLineWidth(1)
        ctx.drawPath(using: .fillStroke)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: -6, y: -1))
        ctx.addLine(to: CGPoint(x: 0, y: 7))
        ctx.addLine(to: CGPoint(x: 6, y: -1))
        ctx.closePath()
        ctx.fillPath()
        let size = str.size()
        str.draw(at: CGPoint(x: -size.width / 2, y: -h / 2 + 1 - size.height / 2))
        ctx.restoreGState()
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

    private func drawStatus(_ info: StatusInfo, _ f: RobotFrame, _ ctx: CGContext) {
        let rect = Self.statusRect(info, f)
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil))
        ctx.setFillColor(.white)
        ctx.setStrokeColor(NSColor(white: 0, alpha: 0.12).cgColor)
        ctx.setLineWidth(1)
        ctx.drawPath(using: .fillStroke)
        let tipX = min(max(RobotPanel.feet.x + f.dx, rect.minX + 14), rect.maxX - 14)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: tipX - 6, y: rect.maxY - 1))
        ctx.addLine(to: CGPoint(x: tipX, y: rect.maxY + 7))
        ctx.addLine(to: CGPoint(x: tipX + 6, y: rect.maxY - 1))
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
        for (i, line) in Self.statusLines(info).enumerated() {
            line.draw(in: CGRect(x: rect.minX + 12, y: rect.minY + 7 + CGFloat(i) * 18, width: rect.width - 24, height: 18))
        }
    }

    /// Canvas-style text: centered on x, with y as the baseline.
    private func drawText(_ s: String, font: NSFont, color: NSColor, centerX: CGFloat, baseline: CGFloat) {
        let str = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
        let size = str.size()
        str.draw(at: CGPoint(x: centerX - size.width / 2, y: baseline - font.ascender))
    }
}
