// Draws the app icon into App/Resources/AppIcon.icns and docs/icon.png.
// Usage: swift scripts/draw-icon.swift
import AppKit

/// All coordinates belong to a canvas of 1024 x 1024 points.
let canvas: CGFloat = 1024

func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha
    )
}

func mix(_ first: Int, _ second: Int, _ share: CGFloat) -> CGColor {
    NSColor(cgColor: color(first))!.blended(withFraction: share, of: NSColor(cgColor: color(second))!)!.cgColor
}

/// A shell in the shape of a logarithmic spiral, divided by bent ribs.
struct Shell {
    var center = CGPoint.zero
    var radius: CGFloat = 100
    /// How much wider the shell gets with every turn.
    let growth: CGFloat
    let turns: CGFloat
    let ribs: Int
    /// The direction of the opening.
    static let opening: CGFloat = -0.35

    /// The angle is 0 at the opening and grows on the way inwards.
    private func edge(_ angle: CGFloat) -> CGFloat { radius * pow(growth, -angle / (2 * .pi)) }

    private func point(_ angle: CGFloat, _ distance: CGFloat) -> CGPoint {
        CGPoint(x: center.x + distance * cos(Self.opening + angle), y: center.y + distance * sin(Self.opening + angle))
    }

    private func rib(_ angle: CGFloat) -> [CGPoint] {
        (0...14).map { step in
            let share = CGFloat(step) / 14, inner = edge(angle + 2 * .pi)
            return point(angle - 0.2 * sin(share * .pi) + 0.1 * share, inner + (edge(angle) - inner) * share)
        }
    }

    /// The parts between two ribs, from the opening inwards.
    var segments: [(path: CGPath, angle: CGFloat)] {
        let size = 2 * CGFloat.pi / CGFloat(ribs)
        return (0..<Int(turns * CGFloat(ribs))).map { index in
            let start = CGFloat(index) * size
            let angles = (1...12).map { start + size * CGFloat($0) / 12 }
            let path = CGMutablePath()
            path.addLines(between: rib(start) + angles.map { point($0 + 0.1, edge($0)) } + rib(start + size).reversed())
            for angle in angles.reversed() { path.addLine(to: point(angle, edge(angle + 2 * .pi))) }
            path.closeSubpath()
            return (path, start + size / 2)
        }
    }

    private var bounds: CGRect { segments.reduce(CGRect.null) { $0.union($1.path.boundingBoxOfPath) } }

    func fitted(width: CGFloat, center middle: CGPoint) -> Shell {
        var shell = self
        shell.radius *= width / bounds.width
        shell.center.x += middle.x - shell.bounds.midX
        shell.center.y += middle.y - shell.bounds.midY
        return shell
    }

    func draw(in context: CGContext, groove: CGFloat) {
        context.setLineJoin(.round)
        context.setStrokeColor(color(0x1B5E75))
        for (path, angle) in segments {
            // The light comes from the upper left, and the inner turns are darker.
            let shade = 0.31 * (1 - cos(Self.opening + angle - 2.2)) + 0.38 * angle / (turns * 2 * .pi)
            context.setFillColor(mix(0xFFF3D9, 0xD9A05B, min(shade, 1)))
            context.setLineWidth(groove * pow(growth, -angle / (2 * .pi)))
            context.addPath(path)
            context.drawPath(using: .fillStroke)
        }
    }
}

/// The rounded square that macOS expects behind every icon.
func tile() -> CGPath {
    let path = CGMutablePath()
    path.addLines(between: (0..<720).map { step in
        let angle = CGFloat(step) / 360 * .pi
        func coordinate(_ value: CGFloat) -> CGFloat { canvas / 2 + 412 * copysign(pow(abs(value), 0.4), value) }
        return CGPoint(x: coordinate(cos(angle)), y: coordinate(sin(angle)))
    })
    path.closeSubpath()
    return path
}

func draw(pixels: Int) -> Data {
    let image = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    let context = NSGraphicsContext(bitmapImageRep: image)!.cgContext
    let scale = CGFloat(pixels) / canvas
    context.scaleBy(x: scale, y: scale)

    func shadow(blur: CGFloat, drop: CGFloat, _ body: () -> Void) {
        context.saveGState()
        // Shadows ignore the scale of the context.
        context.setShadow(offset: CGSize(width: 0, height: -drop * scale), blur: blur * scale, color: color(0, 0.3))
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        body()
        context.endTransparencyLayer()
        context.restoreGState()
    }
    func fill(_ path: CGPath, top: Int, bottom: Int) {
        let box = path.boundingBoxOfPath
        let gradient = CGGradient(colorsSpace: nil, colors: [color(top), color(bottom)] as CFArray, locations: nil)!
        context.saveGState()
        context.addPath(path)
        context.clip()
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: box.maxY), end: CGPoint(x: 0, y: box.minY), options: [])
        context.restoreGState()
    }

    shadow(blur: 24, drop: 12) { fill(tile(), top: 0xFBF7EE, bottom: 0xE6D8BF) }
    let back = CGMutablePath()
    back.addRoundedRect(in: CGRect(x: 212, y: 300, width: 600, height: 440), cornerWidth: 48, cornerHeight: 48)
    back.addRoundedRect(in: CGRect(x: 212, y: 620, width: 270, height: 180), cornerWidth: 44, cornerHeight: 44)
    let front = CGPath(
        roundedRect: CGRect(x: 212, y: 250, width: 600, height: 430), cornerWidth: 48, cornerHeight: 48, transform: nil
    )
    shadow(blur: 30, drop: 14) {
        context.addPath(back)
        context.setFillColor(color(0x1F6F8B))
        context.fillPath()
        fill(front, top: 0x4FB3C8, bottom: 0x23839E)
    }
    let shell = Shell(growth: 2.15, turns: 3.6, ribs: 16).fitted(width: 390, center: CGPoint(x: 512, y: 465))
    shadow(blur: 14, drop: 6) { shell.draw(in: context, groove: 10) }
    return image.representation(using: .png, properties: [:])!
}

let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let files = FileManager.default
let iconset = files.temporaryDirectory.appending(path: "Ammonite-\(UUID().uuidString).iconset")
try files.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? files.removeItem(at: iconset) }
// macOS does not recognize the tile below 64 pixels and would put it on a gray one, so it scales these sizes itself.
try draw(pixels: 64).write(to: iconset.appending(path: "icon_32x32@2x.png"))
for size in [128, 256, 512] {
    try draw(pixels: size).write(to: iconset.appending(path: "icon_\(size)x\(size).png"))
    try draw(pixels: 2 * size).write(to: iconset.appending(path: "icon_\(size)x\(size)@2x.png"))
}
let iconutil = try Process.run(
    URL(filePath: "/usr/bin/iconutil"),
    arguments: ["--convert", "icns", "--output", root.appending(path: "App/Resources/AppIcon.icns").path, iconset.path]
)
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { exit(1) }
try draw(pixels: 256).write(to: root.appending(path: "docs/icon.png"))
