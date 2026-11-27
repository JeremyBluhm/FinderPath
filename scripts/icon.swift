import AppKit
import Foundation
let folder = URL(fileURLWithPath:"Resources/AppIcon.iconset",isDirectory:true)
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
for size in [16,32,128,256,512] {
 for scale in [1,2] {
  let pixels=size*scale
  let image=NSImage(size:NSSize(width:pixels,height:pixels))
  image.lockFocus()
  let p=CGFloat(pixels), inset=p*0.08
  let box=NSBezierPath(roundedRect:NSRect(x:inset,y:inset,width:p-2*inset,height:p-2*inset),xRadius:p*0.20,yRadius:p*0.20)
  NSGradient(starting:NSColor(calibratedRed:0.35,green:0.70,blue:1,alpha:1),ending:NSColor(calibratedRed:0.08,green:0.36,blue:0.84,alpha:1))!.draw(in:box,angle:-90)
  let bar=NSBezierPath(roundedRect:NSRect(x:p*0.19,y:p*0.35,width:p*0.62,height:p*0.28),xRadius:p*0.065,yRadius:p*0.065)
  NSColor.white.withAlphaComponent(0.95).setFill();bar.fill()
  let text="/›" as NSString
  text.draw(at:NSPoint(x:p*0.33,y:p*0.36),withAttributes:[.font:NSFont.systemFont(ofSize:p*0.23,weight:.semibold),.foregroundColor:NSColor.systemBlue])
  image.unlockFocus()
  let bitmap=NSBitmapImageRep(data:image.tiffRepresentation!)!
  let name="icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
  try bitmap.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name))
 }
}
let task=Process();task.executableURL=URL(fileURLWithPath:"/usr/bin/iconutil");task.arguments=["-c","icns",folder.path,"-o","Resources/AppIcon.icns"];try task.run();task.waitUntilExit()
if task.terminationStatus != 0 { exit(task.terminationStatus) }
try FileManager.default.removeItem(at:folder)
