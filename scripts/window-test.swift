import AppKit
import ApplicationServices
func v(_ e:AXUIElement,_ n:String)->CFTypeRef?{var x:CFTypeRef?;AXUIElementCopyAttributeValue(e,n as CFString,&x);return x}
func elements(_ e:AXUIElement,_ n:String = kAXChildrenAttribute)->[AXUIElement]{v(e,n) as? [AXUIElement] ?? []}
func frame(_ e:AXUIElement)->CGRect? {
 guard let p=v(e,kAXPositionAttribute),let s=v(e,kAXSizeAttribute) else{return nil}
 var point=CGPoint.zero,size=CGSize.zero
 AXValueGetValue(p as! AXValue,.cgPoint,&point);AXValueGetValue(s as! AXValue,.cgSize,&size)
 return CGRect(origin:point,size:size)
}
var failureCleanup:()->Void = {}
var failureState:()->String = {""}
func wait(_ name:String,seconds:Double = 3,_ test:()->Bool){let end=Date().addingTimeInterval(seconds);while !test(){if Date()>end{fputs("FAIL: \(name) \(failureState())\n",stderr);failureCleanup();exit(1)};RunLoop.current.run(until:Date().addingTimeInterval(0.05))};print("PASS: \(name)")}
func key(_ code:CGKeyCode,flags:CGEventFlags = []){for down in [true,false]{let e=CGEvent(keyboardEventSource:nil,virtualKey:code,keyDown:down)!;e.flags=flags;e.post(tap:.cghidEventTap)};RunLoop.current.run(until:Date().addingTimeInterval(0.3))}
func setPoint(_ e:AXUIElement,_ point:CGPoint){var p=point;let value=AXValueCreate(.cgPoint,&p)!;AXUIElementSetAttributeValue(e,kAXPositionAttribute as CFString,value)}
func setSize(_ e:AXUIElement,_ size:CGSize){var s=size;let value=AXValueCreate(.cgSize,&s)!;AXUIElementSetAttributeValue(e,kAXSizeAttribute as CFString,value)}
let fixture=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
guard !FileManager.default.fileExists(atPath:fixture.path) else { fputs("Bitte einen neuen, noch nicht existierenden Fixture-Pfad verwenden.\n",stderr);exit(1) }
try FileManager.default.createDirectory(at:fixture,withIntermediateDirectories:true)
let finder=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first!, pathApp=NSRunningApplication.runningApplications(withBundleIdentifier:"de.local.FinderPath").first!
let app=AXUIElementCreateApplication(finder.processIdentifier), own=AXUIElementCreateApplication(pathApp.processIdentifier)
func windows()->[AXUIElement]{elements(app,kAXWindowsAttribute).filter{v($0,kAXSubroleAttribute) as? String == kAXStandardWindowSubrole}}
let count=windows().count
NSWorkspace.shared.open(fixture)
wait("geometry test window opened"){windows().count == count+1}
wait("the uniquely named fixture window is ready"){windows().contains{v($0,kAXTitleAttribute) as? String == fixture.lastPathComponent}}
let target=windows().first{v($0,kAXTitleAttribute) as? String == fixture.lastPathComponent}!
failureCleanup = {
 AXUIElementSetAttributeValue(target,"AXFullScreen" as CFString,kCFBooleanFalse)
 AXUIElementSetAttributeValue(target,kAXMinimizedAttribute as CFString,kCFBooleanFalse)
 if let close=v(target,kAXCloseButtonAttribute){AXUIElementPerformAction(close as! AXUIElement,kAXPressAction as CFString)}
}
func bar()->AXUIElement?{elements(own,kAXWindowsAttribute).first{v($0,kAXTitleAttribute) as? String == "Finder-Adressleiste" && (frame($0)?.height ?? 100)<40}}
func pathStrip(_ e:AXUIElement,_ depth:Int=0)->AXUIElement?{
 guard depth<5 else{return nil}
 if v(e,kAXRoleAttribute) as? String == kAXListRole,let f=frame(e),f.height<40{return e}
 for c in elements(e){let role=v(c,kAXRoleAttribute) as? String ?? "";if [kAXOutlineRole,kAXTableRole,kAXBrowserRole].contains(role){continue};if let result=pathStrip(c,depth+1){return result}}
 return nil
}
func aligned()->Bool{guard let b=bar(),let strip=pathStrip(target),let bf=frame(b),let sf=frame(strip) else{return false};return abs(bf.minX-sf.minX)<2 && abs(bf.minY-sf.minY)<2 && abs(bf.width-sf.width)<2}
failureState = {"front=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none") target=\(String(describing:frame(target))) strip=\(String(describing:pathStrip(target).flatMap(frame))) bar=\(String(describing:bar().flatMap(frame)))"}
wait("bar follows test window"){aligned()}
let original=frame(target)!
for (i,screen) in NSScreen.screens.enumerated(){
 let primaryHeight=NSScreen.screens.first!.frame.height
 let area=screen.visibleFrame
 let width=min(900,area.width-100),height=min(500,area.height-100)
 setSize(target,CGSize(width:width,height:height))
 setPoint(target,CGPoint(x:area.minX+35,y:primaryHeight-area.maxY+55))
 wait("alignment on display \(i+1), scale \(screen.backingScaleFactor)"){aligned()}
}
setSize(target,CGSize(width:750,height:420));wait("resize updates width and position"){aligned()}
setPoint(target,CGPoint(x:original.minX+40,y:original.minY+35));wait("move updates position"){aligned()}
func ownOnscreen()->Bool{(CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],0) as? [[String:Any]] ?? []).contains{($0[kCGWindowOwnerPID as String] as? Int32) == pathApp.processIdentifier}}
AXUIElementSetAttributeValue(target,kAXMinimizedAttribute as CFString,kCFBooleanTrue)
wait("minimize removes bar from minimized window"){!aligned()}
AXUIElementSetAttributeValue(target,kAXMinimizedAttribute as CFString,kCFBooleanFalse)
finder.activate(options:[]);AXUIElementPerformAction(target,kAXRaiseAction as CFString)
wait("restore returns attached bar"){aligned() && ownOnscreen()}
// Any other regular app works for the focus switch; Finder and FinderPath are excluded.
guard let otherApp=NSWorkspace.shared.runningApplications.first(where:{$0.activationPolicy == .regular && $0.bundleIdentifier != "com.apple.finder" && $0.bundleIdentifier != "de.local.FinderPath"}) else { fputs("FAIL: no other regular app is running for the focus-switch check\n",stderr);failureCleanup();exit(1) }
otherApp.activate(options:[]);wait("switching applications hides all FinderPath panels"){!ownOnscreen()}
finder.activate(options:[]);wait("Finder actually becomes active again"){NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"};AXUIElementPerformAction(target,kAXRaiseAction as CFString)
wait("Finder activation restores correct bar",seconds:5){aligned() && ownOnscreen()}
// Finder tab lifecycle, including a potentially virtual default tab.
key(17,flags:.maskCommand)
RunLoop.current.run(until:Date().addingTimeInterval(0.6))
wait("new tab keeps an address bar"){bar() != nil && ownOnscreen()}
key(37,flags:.maskCommand)
wait("Cmd+L also works in a new tab"){
 for w in elements(own,kAXWindowsAttribute){if elements(w).contains(where:{v($0,kAXRoleAttribute) as? String == kAXTextFieldRole}){return true}};return false
}
key(53);key(13,flags:.maskCommand) // Close new tab, preserve test window.
wait("closing tab restores original folder"){v(target,kAXTitleAttribute) as? String == fixture.lastPathComponent}
// A native content click must never raise Finder over the address panel.
let clickFrame=frame(target)!
let oldPointer=CGEvent(source:nil)!.location
var clickSamples=0,clickMissing=0
for _ in 0..<12 {
 let point=CGPoint(x:clickFrame.minX+400,y:clickFrame.minY+160)
 for type in [CGEventType.leftMouseDown,.leftMouseUp] {
  CGEvent(mouseEventSource:nil,mouseType:type,mouseCursorPosition:point,mouseButton:.left)!.post(tap:.cghidEventTap)
  RunLoop.current.run(until:Date().addingTimeInterval(0.008))
 }
 for _ in 0..<10 {
  let list=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],0) as? [[String:Any]] ?? []
  let own=list.first{($0[kCGWindowOwnerPID as String] as? Int32)==pathApp.processIdentifier}
  clickSamples += 1
  if (own?[kCGWindowLayer as String] as? Int ?? 0) <= 0 {clickMissing += 1}
  RunLoop.current.run(until:Date().addingTimeInterval(0.004))
 }
}
CGWarpMouseCursorPosition(oldPointer)
print("CONTENT CLICKS: samples=\(clickSamples) missing_above_Finder=\(clickMissing)")
wait("native content clicks keep address panel above Finder"){clickMissing == 0}
// Exercise actual WindowServer motion, reading both windows without AX in the sample loop.
let seedFrame=frame(target)!, seedBar=frame(bar()!)!
var motionErrors:[Double]=[]
for step in 0..<90 {
 let angle=Double(step)/90*Double.pi*2
 setPoint(target,CGPoint(x:seedFrame.minX+80*sin(angle),y:seedFrame.minY+20*cos(angle)))
 RunLoop.current.run(until:Date().addingTimeInterval(1.0/60))
 let list=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],0) as? [[String:Any]] ?? []
 func bounds(_ item:[String:Any])->CGRect?{guard let raw=item[kCGWindowBounds as String] as? [String:Any] else{return nil};return CGRect(dictionaryRepresentation:raw as CFDictionary)}
 let ownFrame=list.first(where:{($0[kCGWindowOwnerPID as String] as? Int32)==pathApp.processIdentifier && bounds($0)?.height ?? 0 < 40}).flatMap(bounds)
 let realFrame=list.first(where:{($0[kCGWindowOwnerPID as String] as? Int32)==finder.processIdentifier && ($0[kCGWindowName as String] as? String)==fixture.lastPathComponent}).flatMap(bounds)
 if let ownFrame,let realFrame {
  let dx=ownFrame.minX-(realFrame.minX+seedBar.minX-seedFrame.minX)
  let dy=ownFrame.minY-(realFrame.minY+seedBar.minY-seedFrame.minY)
  motionErrors.append(Double(hypot(dx,dy)))
 }
}
let sorted=motionErrors.sorted()
if !sorted.isEmpty {print("MOTION: samples=\(sorted.count) median_error_pt=\(sorted[sorted.count/2]) p95_error_pt=\(sorted[Int(Double(sorted.count-1)*0.95)]) max_error_pt=\(sorted.last!)")}
wait("bar settles accurately after continuous movement"){aligned()}
AXUIElementSetAttributeValue(target,"AXFullScreen" as CFString,kCFBooleanTrue)
wait("Finder enters full screen",seconds:5){v(target,"AXFullScreen") as? Bool == true}
wait("bar is attached in full screen",seconds:5){aligned() && ownOnscreen()}
AXUIElementSetAttributeValue(target,"AXFullScreen" as CFString,kCFBooleanFalse)
wait("Finder exits full screen",seconds:5){v(target,"AXFullScreen") as? Bool == false}
wait("bar returns after full screen transition",seconds:5){aligned() && ownOnscreen()}
// One screenshot of our dedicated Finder rectangle, including its cross-process overlay.
if CommandLine.arguments.count>2,let rectangle=frame(target){
 let capture=Process();capture.executableURL=URL(fileURLWithPath:"/usr/sbin/screencapture")
 capture.arguments=["-x","-R\(Int(rectangle.minX)),\(Int(rectangle.minY)),\(Int(rectangle.width)),\(Int(rectangle.height))",CommandLine.arguments[2]]
 try capture.run();capture.waitUntilExit()
}
if let close=v(target,kAXCloseButtonAttribute){AXUIElementPerformAction(close as! AXUIElement,kAXPressAction as CFString)}
wait("geometry test window closed"){windows().count == count}
print("ALL WINDOW REGRESSIONS PASSED")
