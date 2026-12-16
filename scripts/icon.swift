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
    let ink = NSColor(srgbRed: 0.025, green: 0.115, blue: 0.145, alpha: 1)
    gradient(tile, NSColor(srgbRed: 0.65, green: 1, blue: 0.87, alpha: 1),
      NSColor(srgbRed: 0.09, green: 0.82, blue: 0.66, alpha: 1))
    NSColor.white.withAlphaComponent(0.48).setStroke()
    tile.lineWidth = 6
    tile.stroke()

    // The negative space between the bowl and the folded leg forms a pointer.
    let mark = NSBezierPath()
    mark.move(to: NSPoint(x: 238, y: 766))
    mark.line(to: NSPoint(x: 568, y: 766))
    mark.curve(to: NSPoint(x: 635, y: 411),
      controlPoint1: NSPoint(x: 810, y: 766), controlPoint2: NSPoint(x: 833, y: 466))
    mark.line(to: NSPoint(x: 780, y: 250))
    mark.line(to: NSPoint(x: 599, y: 250))
    mark.line(to: NSPoint(x: 391, y: 505))
    mark.line(to: NSPoint(x: 557, y: 505))
    mark.curve(to: NSPoint(x: 557, y: 636),
      controlPoint1: NSPoint(x: 651, y: 505), controlPoint2: NSPoint(x: 651, y: 636))
    mark.line(to: NSPoint(x: 344, y: 636))
    mark.close()
    ink.setFill()
    mark.fill()
    let pointer = NSBezierPath()
    pointer.move(to: NSPoint(x: 260, y: 535))
    pointer.line(to: NSPoint(x: 454, y: 298))
    pointer.line(to: NSPoint(x: 343, y: 327))
    pointer.line(to: NSPoint(x: 260, y: 235))
    pointer.close()
    gradient(pointer, ink, NSColor(srgbRed: 0.04, green: 0.26, blue: 0.32, alpha: 1))
    NSGraphicsContext.restoreGraphicsState()
    let suffix = scale == 2 ? "@2x" : ""
    let url = URL(fileURLWithPath: ".build/Reflex.iconset/icon_\(base)x\(base)\(suffix).png")
    try bitmap.representation(using: .png, properties: [:])!.write(to: url)
  }
}
