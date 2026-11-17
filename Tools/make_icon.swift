import AppKit

let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
let size = 1024
let s = CGFloat(size)

let image = NSImage(size: NSSize(width: s, height: s))
image.lockFocus()

let inset = s * 0.085
let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
let background = NSBezierPath(roundedRect: rect, xRadius: s * 0.2, yRadius: s * 0.2)
let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.20, green: 0.40, blue: 0.98, alpha: 1),
    NSColor(calibratedRed: 0.53, green: 0.22, blue: 0.90, alpha: 1)
])!
gradient.draw(in: background, angle: -55)

// Window panes glyph.
let padding = s * 0.235
let area = NSRect(x: padding, y: padding,
                  width: s - padding * 2, height: s - padding * 2)
let gap = s * 0.028
let halfWidth = (area.width - gap) / 2

let leftPane = NSRect(x: area.minX, y: area.minY, width: halfWidth, height: area.height)
let rightTop = NSRect(x: area.minX + halfWidth + gap, y: area.midY + gap / 2,
                      width: halfWidth, height: area.height / 2 - gap / 2)
let rightBottom = NSRect(x: area.minX + halfWidth + gap, y: area.minY,
                         width: halfWidth, height: area.height / 2 - gap / 2)

func drawPane(_ rect: NSRect, alpha: CGFloat) {
    let path = NSBezierPath(roundedRect: rect, xRadius: s * 0.035, yRadius: s * 0.035)
    NSColor.white.withAlphaComponent(alpha).setFill()
    path.fill()
}

drawPane(leftPane, alpha: 0.96)
drawPane(rightTop, alpha: 0.62)
drawPane(rightBottom, alpha: 0.78)

// Accent snap indicator in the lower-right pane.
let dot = NSBezierPath(ovalIn: NSRect(x: rightBottom.midX - s * 0.035,
                                      y: rightBottom.midY - s * 0.035,
                                      width: s * 0.07,
                                      height: s * 0.07))
NSColor(calibratedRed: 0.20, green: 0.40, blue: 0.98, alpha: 0.9).setFill()
dot.fill()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to render icon\n", stderr)
    exit(1)
}

do {
    try png.write(to: URL(fileURLWithPath: output))
    print("Wrote \(output)")
} catch {
    fputs("Failed to write \(output): \(error)\n", stderr)
    exit(1)
}
