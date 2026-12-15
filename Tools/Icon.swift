import AppKit
let dst=CommandLine.arguments[1]
let sizes=[16,32,128,256,512]
try FileManager.default.createDirectory(atPath:dst,withIntermediateDirectories:true)
for size in sizes {for scale in [1,2]{
 let n=size*scale
 let image=NSImage(size:NSSize(width:n,height:n));image.lockFocus()
 let rect=NSRect(x:0,y:0,width:n,height:n)
 NSColor(calibratedRed:0.04,green:0.32,blue:0.34,alpha:1).setFill();NSBezierPath(roundedRect:rect.insetBy(dx:Double(n)*0.06,dy:Double(n)*0.06),xRadius:Double(n)*0.22,yRadius:Double(n)*0.22).fill()
 let paper=NSBezierPath(roundedRect:NSRect(x:Double(n)*0.26,y:Double(n)*0.2,width:Double(n)*0.5,height:Double(n)*0.63),xRadius:Double(n)*0.04,yRadius:Double(n)*0.04)
 NSColor.white.setFill();paper.fill()
 NSColor(calibratedRed:0.1,green:0.55,blue:0.52,alpha:1).setStroke()
 for y in [0.63,0.51,0.39]{let p=NSBezierPath();p.lineWidth=Double(n)*0.035;p.move(to:NSPoint(x:Double(n)*0.35,y:Double(n)*y));p.line(to:NSPoint(x:Double(n)*0.65,y:Double(n)*y));p.stroke()}
 image.unlockFocus()
 let rep=NSBitmapImageRep(data:image.tiffRepresentation!)!
 let name="icon_\(size)x\(size)"+(scale==2 ? "@2x":"")+".png"
 try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:dst).appendingPathComponent(name))
}}
