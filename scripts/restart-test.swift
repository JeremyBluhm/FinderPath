import AppKit
import ApplicationServices
func v(_ e:AXUIElement,_ n:String)->CFTypeRef?{var x:CFTypeRef?;AXUIElementCopyAttributeValue(e,n as CFString,&x);return x}
func wait(_ label:String,_ condition:()->Bool){let deadline=Date().addingTimeInterval(12);while !condition(){if Date()>deadline{fputs("FAIL: \(label)\n",stderr);exit(1)};RunLoop.current.run(until:Date().addingTimeInterval(0.08))};print("PASS: \(label)")}
let path=NSRunningApplication.runningApplications(withBundleIdentifier:"de.local.FinderPath").first!
let pathPID=path.processIdentifier
let oldFinder=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first!.processIdentifier
let fixture=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
guard !FileManager.default.fileExists(atPath:fixture.path) else { fputs("Bitte einen neuen, noch nicht existierenden Fixture-Pfad verwenden.\n",stderr);exit(1) }
try FileManager.default.createDirectory(at:fixture,withIntermediateDirectories:true)
NSWorkspace.shared.open(fixture)
RunLoop.current.run(until:Date().addingTimeInterval(0.7))
let task=Process();task.executableURL=URL(fileURLWithPath:"/usr/bin/killall");task.arguments=["Finder"];try task.run();task.waitUntilExit()
wait("Finder restarts with a new process identifier"){NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first.map{$0.processIdentifier != oldFinder} ?? false}
let finder=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first!
wait("Finder finishes launching"){finder.isFinishedLaunching}
finder.activate(options:[])
wait("Finder is actually active"){NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"}
let app=AXUIElementCreateApplication(finder.processIdentifier),own=AXUIElementCreateApplication(pathPID)
wait("FinderPath reconnects without restarting"){
 (v(own,kAXWindowsAttribute) as? [AXUIElement] ?? []).contains{v($0,kAXTitleAttribute) as? String == "Finder-Adressleiste"}
}
for window in v(app,kAXWindowsAttribute) as? [AXUIElement] ?? [] {
 if v(window,kAXTitleAttribute) as? String == fixture.lastPathComponent,let close=v(window,kAXCloseButtonAttribute){AXUIElementPerformAction(close as! AXUIElement,kAXPressAction as CFString)}
}
print("ALL FINDER RESTART REGRESSIONS PASSED")
