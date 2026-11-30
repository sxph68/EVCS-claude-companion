import AppKit
import EVCSCore

/// Draws the app icon — the robot's face on a rounded square — from the same voxels the robots use.
/// `build.sh` runs `EVCS --make-icon <folder.iconset>` and turns the result into AppIcon.icns.
enum AppIcon {
    static func writeIconset(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let px = base * scale
                let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
                guard let image = render(pixels: px),
                      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                try png.write(to: folder.appendingPathComponent(name))
            }
        }
    }

    static func render(pixels: Int) -> CGImage? {
        let s = CGFloat(pixels) / 1024  // design on a 1024 grid
        guard let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Work in a y-down 1024×1024 space.
        ctx.translateBy(x: 0, y: CGFloat(pixels))
        ctx.scaleBy(x: s, y: -s)

        // Rounded square (Apple's icon grid: 824 pt tile, 100 pt margin), session blue with a soft gradient.
        let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
        let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(gray: 0, alpha: 0.28))
        ctx.addPath(shape)
        ctx.setFillColor(CGColor(srgbRed: 0x4a / 255.0, green: 0x7b / 255.0, blue: 0xe0 / 255.0, alpha: 1))
        ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()
        let top = RGB(hex: "#7aa6f5"), bottom = RGB(hex: "#3f6fd6")
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: [CGColor(srgbRed: top.r, green: top.g, blue: top.b, alpha: 1),
                                           CGColor(srgbRed: bottom.r, green: bottom.g, blue: bottom.b, alpha: 1)] as CFArray,
                                  locations: [0, 1])!
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
        ctx.restoreGState()

        // The robot's head: visor face, blush and antenna (everything from the neck up).
        let pose = RobotPose(face: .normal, eye: .eyeGlow, arms: .down, antennaTip: RGB(hex: "#ffd84a"), body: RGB(hex: "#5b8def"))
        let voxels = VoxelRobot.build(pose).filter { $0.z >= 3 }
        let unit = VoxelPainter.quads(voxels, scale: 1)
        let xs = unit.flatMap { $0.points.map(\.x) }, ys = unit.flatMap { $0.points.map(\.y) }
        let bounds = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
        let voxel = 600 / bounds.width  // head spans ~600 of the 824 tile
        let quads = VoxelPainter.quads(voxels, scale: voxel)
        let ox = 512 - (bounds.midX * voxel), oy = 530 - (bounds.midY * voxel)

        // Soft contact shadow under the head.
        ctx.setFillColor(CGColor(gray: 0, alpha: 0.16))
        ctx.fillEllipse(in: CGRect(x: 512 - 250, y: oy + bounds.maxY * voxel - 6, width: 500, height: 56))

        ctx.translateBy(x: ox, y: oy)
        ctx.setLineJoin(.round)
        ctx.setLineWidth(max(0.6, voxel * 0.075))
        ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.07))
        for q in quads {
            ctx.beginPath()
            ctx.addLines(between: q.points)
            ctx.closePath()
            ctx.setFillColor(CGColor(srgbRed: q.color.r, green: q.color.g, blue: q.color.b, alpha: 1))
            ctx.drawPath(using: .fillStroke)
        }
        return ctx.makeImage()
    }
}
