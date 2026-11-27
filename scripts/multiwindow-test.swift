// Regression for two overlapping Finder windows. Uses actual keyboard input.
// swift scripts/multiwindow-test.swift <new-fixture-directory>
import AppKit
import ApplicationServices

func get(_ e:AXUIElement,_ name:String)->CFTypeRef? { var v:CFTypeRef?;AXUIElementCopyAttributeValue(e,name as CFString,&v);return v }
func find(_ e:AXUIElement,_ match:(AXUIElement)->Bool)->AXUIElement? {
    if match(e) {return e};for child in get(e,kAXChildrenAttribute) as? [AXUIElement] ?? [] {if let found=find(child,match){return found}};return nil
}
func pause(_ seconds:Double) {RunLoop.current.run(until:Date().addingTimeInterval(seconds))}
func wait(_ name:String,_ condition:()->Bool) {
    let end=Date().addingTimeInterval(5)
    while !condition(){if Date()>end{fatalError("FAIL: \(name)")};pause(0.04)};print("PASS: \(name)")
}
func script(_ source:String)->NSAppleEventDescriptor? {
    var error:NSDictionary?;let result=NSAppleScript(source:source)?.executeAndReturnError(&error)
    return error == nil ? result : nil
}
let base=URL(fileURLWithPath:CommandLine.arguments[1])
precondition(!FileManager.default.fileExists(atPath:base.path),"Use a new fixture path")
for name in ["Window A","Window B","Destination"] {try FileManager.default.createDirectory(at:base.appendingPathComponent(name),withIntermediateDirectories:true)}
let previous=NSWorkspace.shared.frontmostApplication
let finder=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first!
let own=NSRunningApplication.runningApplications(withBundleIdentifier:"de.local.FinderPath").first!
let finderAX=AXUIElementCreateApplication(finder.processIdentifier),appAX=AXUIElementCreateApplication(own.processIdentifier)
let clipboard=NSPasteboard.general
let saved=(clipboard.pasteboardItems ?? []).map {i in i.types.compactMap {t in i.data(forType:t).map{(t,$0)}}}
var ids:[Int32]=[]
defer {
    for id in ids { _=script("tell application \"Finder\" to close Finder window id \(id)") }
    if clipboard.string(forType:.string) == base.appendingPathComponent("Destination").path {
        clipboard.clearContents();clipboard.writeObjects(saved.map {v -> NSPasteboardItem in let i=NSPasteboardItem();for(t,d) in v{i.setData(d,forType:t)};return i})
    }
    previous?.activate(options:[])
}
func open(_ name:String)->Int32 {
    NSWorkspace.shared.open(base.appendingPathComponent(name))
    wait("opened \(name)"){script("tell application \"Finder\" to get name of front Finder window")?.stringValue == name}
    let id=script("tell application \"Finder\" to get id of front Finder window")!.int32Value;ids.append(id)
    if let window=(get(finderAX,kAXWindowsAttribute) as? [AXUIElement] ?? []).first(where:{get($0,kAXTitleAttribute) as? String == name}) {
        var point=CGPoint(x:128,y:200),size=CGSize(width:920,height:540)
        AXUIElementSetAttributeValue(window,kAXPositionAttribute as CFString,AXValueCreate(.cgPoint,&point)!)
        AXUIElementSetAttributeValue(window,kAXSizeAttribute as CFString,AXValueCreate(.cgSize,&size)!)
    }
    pause(0.4);return id
}
let a=open("Window A"),b=open("Window B")
precondition(a != b,"Expected separate Finder windows")
wait("bar reflects the front overlapping window") {
    (get(appAX,kAXWindowsAttribute) as? [AXUIElement] ?? []).contains {find($0,{get($0,kAXTitleAttribute) as? String == "Window B"}) != nil}
}
func key(_ code:CGKeyCode,_ flags:CGEventFlags = [],global:Bool = false) {
    precondition(NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder","Interrupted by another application")
    for down in [true,false] {let e=CGEvent(keyboardEventSource:CGEventSource(stateID:.privateState),virtualKey:code,keyDown:down)!;e.flags=flags;if global{e.post(tap:.cghidEventTap)}else{e.postToPid(own.processIdentifier)};pause(0.015)};pause(0.12)
}
key(37,.maskCommand,global:true)
wait("editor is available") {(get(appAX,kAXWindowsAttribute) as? [AXUIElement] ?? []).contains{find($0,{get($0,kAXRoleAttribute) as? String == kAXTextFieldRole}) != nil}}
clipboard.clearContents();clipboard.setString(base.appendingPathComponent("Destination").path,forType:.string)
key(9,.maskCommand);key(36)
func path(_ id:Int32)->String? {script("tell application \"Finder\" to get POSIX path of (target of Finder window id \(id) as alias)")?.stringValue}
wait("the chosen window navigates") {path(b) == base.appendingPathComponent("Destination").path+"/"}
precondition(path(a) == base.appendingPathComponent("Window A").path+"/","The other Finder window changed")
print("PASS: overlapping background Finder window was preserved")
