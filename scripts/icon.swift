import AppKit

// Draw at each native scale to keep the mark crisp in the Dock and in Finder.
func gradient(_ path: NSBezierPath, _ top: NSColor, _ bottom: NSColor) {
  NSGradient(starting: top, ending: bottom)!.draw(in: path, angle: -90)
}

for base in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let px = base * scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)!
    let factor = CGFloat(px) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: factor, y: factor)
    let tile = NSBezierPath(
      roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    gradient(
      tile, NSColor(srgbRed: 0.10, green: 0.26, blue: 0.31, alpha: 1),
      NSColor(srgbRed: 0.025, green: 0.05, blue: 0.12, alpha: 1))
    NSColor.white.withAlphaComponent(0.21).setStroke()
    tile.lineWidth = 5
    tile.stroke()
    let leg = NSBezierPath()
    leg.move(to: NSPoint(x: 416, y: 533))
    leg.line(to: NSPoint(x: 584, y: 533))
    leg.line(to: NSPoint(x: 778, y: 246))
    leg.line(to: NSPoint(x: 676, y: 246))
    leg.curve(
      to: NSPoint(x: 578, y: 299), controlPoint1: NSPoint(x: 630, y: 246),
      controlPoint2: NSPoint(x: 600, y: 264))
    leg.close()
    gradient(
      leg, NSColor(srgbRed: 0.01, green: 0.36, blue: 0.51, alpha: 1),
      NSColor(srgbRed: 0.35, green: 0.96, blue: 1, alpha: 1))
    let ribbon = NSBezierPath()
    ribbon.move(to: NSPoint(x: 248, y: 779))
    ribbon.line(to: NSPoint(x: 569, y: 779))
    ribbon.curve(
      to: NSPoint(x: 568, y: 408), controlPoint1: NSPoint(x: 842, y: 779),
      controlPoint2: NSPoint(x: 833, y: 408))
    ribbon.line(to: NSPoint(x: 433, y: 408))
    ribbon.line(to: NSPoint(x: 322, y: 246))
    ribbon.line(to: NSPoint(x: 232, y: 246))
    ribbon.line(to: NSPoint(x: 388, y: 532))
    ribbon.line(to: NSPoint(x: 561, y: 532))
    ribbon.curve(
      to: NSPoint(x: 561, y: 653), controlPoint1: NSPoint(x: 658, y: 532),
      controlPoint2: NSPoint(x: 658, y: 653))
    ribbon.line(to: NSPoint(x: 391, y: 653))
    ribbon.curve(
      to: NSPoint(x: 280, y: 718), controlPoint1: NSPoint(x: 337, y: 653),
      controlPoint2: NSPoint(x: 302, y: 676))
    ribbon.close()
    gradient(
      ribbon, NSColor(srgbRed: 0.81, green: 1, blue: 0.94, alpha: 1),
      NSColor(srgbRed: 0.07, green: 0.91, blue: 0.7, alpha: 1))
    NSGraphicsContext.restoreGraphicsState()
    let suffix = scale == 2 ? "@2x" : ""
    let url = URL(fileURLWithPath: ".build/Reflex.iconset/icon_\(base)x\(base)\(suffix).png")
    try bitmap.representation(using: .png, properties: [:])!.write(to: url)
  }
}
