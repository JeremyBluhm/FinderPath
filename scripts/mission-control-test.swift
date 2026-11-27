import AppKit
import ApplicationServices
func v(_ e:AXUIElement,_ name:String)->CFTypeRef?{var x:CFTypeRef?;AXUIElementCopyAttributeValue(e,name as CFString,&x);return x}
func frame(_ e:AXUIElement)->CGRect?{guard let p=v(e,kAXPositionAttribute),let s=v(e,kAXSizeAttribute) else{return nil};var a=CGPoint.zero,b=CGSize.zero;AXValueGetValue(p as! AXValue,.cgPoint,&a);AXValueGetValue(s as! AXValue,.cgSize,&b);return CGRect(origin:a,size:b)}
func wait(_ label:String,_ condition:()->Bool){let limit=Date().addingTimeInterval(5);while !condition(){if Date()>limit{fputs("FAIL: \(label); foreground=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none")\n",stderr);exit(1)};RunLoop.current.run(until:Date().addingTimeInterval(0.05))};print("PASS: \(label)")}
func key(_ code:CGKeyCode,_ flags:CGEventFlags=[]){for down in [true,false]{let event=CGEvent(keyboardEventSource:nil,virtualKey:code,keyDown:down)!;event.flags=flags;event.post(tap:.cghidEventTap);RunLoop.current.run(until:Date().addingTimeInterval(0.012))}}
let fixture=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
guard !FileManager.default.fileExists(atPath:fixture.path) else { fputs("Bitte einen neuen, noch nicht existierenden Fixture-Pfad verwenden.\n",stderr);exit(1) }
try FileManager.default.createDirectory(at:fixture,withIntermediateDirectories:true)
NSWorkspace.shared.open(fixture)
let finder=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first!, path=NSRunningApplication.runningApplications(withBundleIdentifier:"de.local.FinderPath").first!
finder.activate(options:[])
let app=AXUIElementCreateApplication(finder.processIdentifier),own=AXUIElementCreateApplication(path.processIdentifier)
wait("Finder becomes active"){NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"}
wait("the uniquely named fixture window is ready"){(v(app,kAXWindowsAttribute) as? [AXUIElement] ?? []).contains{v($0,kAXTitleAttribute) as? String == fixture.lastPathComponent}}
let window=(v(app,kAXWindowsAttribute) as! [AXUIElement]).first{v($0,kAXTitleAttribute) as? String == fixture.lastPathComponent}!
wait("FinderPath is visible before Mission Control"){(v(own,kAXWindowsAttribute) as? [AXUIElement] ?? []).contains{v($0,kAXTitleAttribute) as? String == "Finder-Adressleiste"}}
let rectangle=frame(window)!
let launcher=Process();launcher.executableURL=URL(fileURLWithPath:"/usr/bin/open");launcher.arguments=["-a","Mission Control"];try launcher.run();launcher.waitUntilExit()
RunLoop.current.run(until:Date().addingTimeInterval(0.6))
if CommandLine.arguments.count>2 {
 let task=Process();task.executableURL=URL(fileURLWithPath:"/usr/sbin/screencapture");task.arguments=["-x","-R\(Int(rectangle.minX)),\(Int(rectangle.minY)),\(Int(rectangle.width)),\(Int(rectangle.height))",CommandLine.arguments[2]];try task.run();task.waitUntilExit()
}
let visible=(CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],0) as? [[String:Any]] ?? []).filter{($0[kCGWindowOwnerPID as String] as? Int32)==path.processIdentifier}
print("MISSION CONTROL: FinderPath on-screen windows = \(visible.count)")
key(53)
RunLoop.current.run(until:Date().addingTimeInterval(0.6))
finder.activate(options:[])
wait("FinderPath returns after Mission Control"){(v(own,kAXWindowsAttribute) as? [AXUIElement] ?? []).contains{v($0,kAXTitleAttribute) as? String == "Finder-Adressleiste"}}
if let close=v(window,kAXCloseButtonAttribute){AXUIElementPerformAction(close as! AXUIElement,kAXPressAction as CFString)}
print("MISSION CONTROL TEST COMPLETED; inspect the captured image")
