import AppKit
func canvas(_ w:Int,_ h:Int, _ draw:(CGContext)->Void)->CGImage {
 let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
 c.translateBy(x:0,y:CGFloat(h)); c.scaleBy(x:1,y:-1)
 draw(c)
 return c.makeImage()!
}
func save(_ img:CGImage,_ name:String) throws {
 try NSBitmapImageRep(cgImage:img).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:name+".png"))
}
func ink(_ n:Int,_ a:CGFloat=1)->CGColor {
 CGColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat(n>>8&255)/255,blue:CGFloat(n&255)/255,alpha:a)
}

let icon = canvas(1024, 1024) { c in
  let background = 0xEFF4FA
  // macOS masks the full canvas. A second inset tile produces a gray outer frame.
  c.setFillColor(ink(background))
  c.fill(CGRect(x:0,y:0,width:1024,height:1024))
  c.translateBy(x:512,y:512)
  c.scaleBy(x:1.24,y:1.24)
  c.translateBy(x:-512,y:-512)

  let letter = CGMutablePath()
  letter.move(to: CGPoint(x: 680, y: 343))
  letter.addCurve(to: CGPoint(x: 512, y: 512),
                  control1: CGPoint(x: 499, y: 215), control2: CGPoint(x: 165, y: 416))
  letter.addCurve(to: CGPoint(x: 344, y: 681),
                  control1: CGPoint(x: 859, y: 608), control2: CGPoint(x: 525, y: 809))
  c.setLineCap(.round)
  for (width, color) in [(138, 0x274195), (72, 0x819BFF), (30, background)] {
    c.addPath(letter)
    c.setStrokeColor(ink(color))
    c.setLineWidth(CGFloat(width))
    c.strokePath()
  }
}
try save(icon, ".build/icon")
