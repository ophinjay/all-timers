import AppKit
let out = CommandLine.arguments[1]
func color(_ hex: Int) -> CGColor { CGColor(srgbRed: CGFloat((hex>>16)&255)/255, green: CGFloat((hex>>8)&255)/255, blue: CGFloat(hex&255)/255, alpha: 1) }
func logo(_ c: CGContext, side: CGFloat, center: CGPoint) {
  let u = side/64, ox = center.x-side/2, oy = center.y-side/2
  func block(_ x: CGFloat,_ y: CGFloat,_ hex: Int){
    c.setFillColor(color(hex))
    c.addPath(CGPath(roundedRect: CGRect(x: ox+x*u, y: oy+y*u, width: 30*u, height: 30*u), cornerWidth: 9*u, cornerHeight: 9*u, transform: nil)); c.fillPath()
  }
  block(0,0,0xFF8A66); block(0,34,0x7FE0AE); block(34,34,0xFFD84D)
  c.setFillColor(color(0x15140F))
  c.move(to: CGPoint(x: ox+34*u, y: oy+30*u)); c.addLine(to: CGPoint(x: ox+34*u, y: oy))
  c.addArc(center: CGPoint(x: ox+34*u, y: oy+30*u), radius: 30*u, startAngle: -.pi/2, endAngle: 0, clockwise: false)
  c.closePath(); c.fillPath()
}
func make(_ name: String, _ draw: (CGContext)->Void) {
  let s = 1024
  let c = CGContext(data: nil, width: s, height: s, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  // Top-left origin, matching the logo's coordinates.
  c.translateBy(x: 0, y: CGFloat(s)); c.scaleBy(x: 1, y: -1)
  draw(c)
  let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out+"/"+name))
}
let mid = CGPoint(x: 512, y: 512)
// Android's full-bleed fallback: solid background, no transparency.
make("icon.png") { c in c.setFillColor(color(0xFFFFFF)); c.fill(CGRect(x:0,y:0,width:1024,height:1024)); logo(c, side: 640, center: mid) }
// Android's adaptive foreground: kept inside the area masks never crop.
make("icon_foreground.png") { c in logo(c, side: 490, center: mid) }
// macOS: Apple's 824pt tile on a 1024 canvas, with a soft shadow.
make("icon_macos.png") { c in
  let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
  let path = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
  c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: 12), blur: 28, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.28))
  c.setFillColor(color(0xFFFFFF)); c.addPath(path); c.fillPath(); c.restoreGState()
  logo(c, side: 500, center: mid)
}
