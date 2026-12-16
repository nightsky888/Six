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
let tile = CGMutablePath()
tile.move(to: CGPoint(x:512,y:100))
var turn = CGAffineTransform.identity
for _ in 0..<4 {
  tile.addLine(to: CGPoint(x:640,y:100), transform:turn)
  tile.addCurve(to: CGPoint(x:924,y:384), control1: CGPoint(x:861,y:100),
                control2: CGPoint(x:924,y:163), transform:turn)
  turn = turn.concatenating(CGAffineTransform(a:0,b:1,c:-1,d:0,tx:1024,ty:0))
}
tile.closeSubpath()

let icon = canvas(1024, 1024) { c in
  let background = 0xEFF4FA
  c.saveGState()
  c.setShadow(offset: CGSize(width: 0, height: -14), blur: 27, color: ink(0x181823, 0.19))
  c.addPath(tile)
  c.setFillColor(ink(background))
  c.fillPath()
  c.restoreGState()
  c.addPath(tile)
  c.setLineWidth(3)
  c.setStrokeColor(ink(0x181822, 0.09))
  c.strokePath()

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
