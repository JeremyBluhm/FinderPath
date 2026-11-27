// Real AX + keyboard integration regression. Creates and closes one dedicated Finder window.
// Run from the project directory: swift scripts/ui-test.swift <fixture-directory>
import AppKit
import ApplicationServices

func attribute(_ e:AXUIElement,_ name:String) -> CFTypeRef? { var value:CFTypeRef?; AXUIElementCopyAttributeValue(e,name as CFString,&value); return value }
func children(_ e:AXUIElement) -> [AXUIElement] { attribute(e,kAXChildrenAttribute) as? [AXUIElement] ?? [] }
func find(_ e:AXUIElement,depth:Int = 0,where matches:(AXUIElement)->Bool) -> AXUIElement? {
    if matches(e) {return e}; guard depth<7 else{return nil}
    for c in children(e) { if let found=find(c,depth:depth+1,where:matches) {return found} };return nil
}
var fixtureFailureCleanup:()->Void = {}
func wait(_ name:String,seconds:Double = 3,_ test:()->Bool) {
    let end=Date().addingTimeInterval(seconds)
    while !test() { if Date()>end { fputs("FAIL: \(name); frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none")\n",stderr);fixtureFailureCleanup();exit(1) };RunLoop.current.run(until:Date().addingTimeInterval(0.04)) }
    print("PASS: \(name)")
}
func key(_ code:CGKeyCode,flags:CGEventFlags = [],pid:pid_t? = nil) {
    for down in [true,false] {
        let event=CGEvent(keyboardEventSource:CGEventSource(stateID:.privateState),virtualKey:code,keyDown:down)!
        event.flags=flags
        if let pid {event.postToPid(pid)} else {event.post(tap:.cghidEventTap)}
        if down { RunLoop.current.run(until:Date().addingTimeInterval(0.012)) }
    }
    RunLoop.current.run(until:Date().addingTimeInterval(0.08))
}
func check(_ condition:Bool,_ name:String) {if !condition {fputs("FAIL: \(name); frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none")\n",stderr);fixtureFailureCleanup();exit(1)};print("PASS: \(name)")}
let fixture=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
guard !FileManager.default.fileExists(atPath:fixture.path) else { fputs("Bitte einen neuen, noch nicht existierenden Fixture-Pfad verwenden.\n",stderr);exit(1) }
let child=fixture.appendingPathComponent("Projekte ä 日本語",isDirectory:true)
let nested=child.appendingPathComponent("Unterordner",isDirectory:true)
try FileManager.default.createDirectory(at:nested,withIntermediateDirectories:true)
let second=fixture.appendingPathComponent("Zweite",isDirectory:true)
try FileManager.default.createDirectory(at:second,withIntermediateDirectories:true)
let file=child.appendingPathComponent("FinderPath Preview-"+UUID().uuidString+".txt")
try Data("FinderPath integration fixture".utf8).write(to:file)
let finder=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first!
let pathApp=NSRunningApplication.runningApplications(withBundleIdentifier:"de.local.FinderPath").first!
let finderAX=AXUIElementCreateApplication(finder.processIdentifier), appAX=AXUIElementCreateApplication(pathApp.processIdentifier)
func windows()->[AXUIElement] {(attribute(finderAX,kAXWindowsAttribute) as? [AXUIElement] ?? []).filter{attribute($0,kAXSubroleAttribute) as? String == kAXStandardWindowSubrole}}
let before=windows().count
NSWorkspace.shared.open(fixture)
wait("dedicated Finder window opened") {windows().count == before+1}
wait("the uniquely named fixture window is ready") {windows().contains{attribute($0,kAXTitleAttribute) as? String == fixture.lastPathComponent}}
let testWindow=windows().first{attribute($0,kAXTitleAttribute) as? String == fixture.lastPathComponent}!
fixtureFailureCleanup = { if let close=attribute(testWindow,kAXCloseButtonAttribute) {AXUIElementPerformAction(close as! AXUIElement,kAXPressAction as CFString)} }
let total=windows().count
func editor()->AXUIElement? {
    for window in attribute(appAX,kAXWindowsAttribute) as? [AXUIElement] ?? [] {
        if let field=find(window,where:{attribute($0,kAXRoleAttribute) as? String == kAXTextFieldRole}) {return field}
    };return nil
}
func begin(){
    // WindowServer animations and the asynchronous Finder URL query must settle first.
    RunLoop.current.run(until:Date().addingTimeInterval(0.35))
    key(37,flags:.maskCommand)
    wait("Cmd+L activates address editor"){editor() != nil}
}
let clipboard=NSPasteboard.general
let savedItems:[[(NSPasteboard.PasteboardType,Data)]]=(clipboard.pasteboardItems ?? []).map{item in item.types.compactMap{type in item.data(forType:type).map{(type,$0)}}}
func paste(_ text:String) {
    clipboard.clearContents();clipboard.setString(text,forType:.string)
    key(9,flags:.maskCommand,pid:pathApp.processIdentifier)
    wait("Cmd+V inserts exact path"){editor().flatMap{attribute($0,kAXValueAttribute) as? String} == text}
}
func submit(_ text:String,title:String) {
    begin();paste(text);key(36,pid:pathApp.processIdentifier)
    wait("Enter navigates existing window to \(title)"){attribute(testWindow,kAXTitleAttribute) as? String == title}
    check(windows().count == total,"navigation creates no extra Finder window")
}

wait("fixture bar appears") {
 for w in attribute(appAX,kAXWindowsAttribute) as? [AXUIElement] ?? [] {
  if find(w,where:{attribute($0,kAXTitleAttribute) as? String == fixture.lastPathComponent}) != nil{return true}
 };return false
}
begin();paste(file.path);key(36,pid:pathApp.processIdentifier)
wait("fixture file selected through FinderPath") {
 find(testWindow,where:{attribute($0,kAXValueAttribute) as? String == file.lastPathComponent}) != nil
}
func allWindows()->[[String:Any]]{CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],0) as? [[String:Any]] ?? []}
key(49)
wait("Quick Look opens for the fixture") {allWindows().contains{($0[kCGWindowName as String] as? String)?.contains(file.lastPathComponent) == true}}
func bounds(_ w:[String:Any])->CGRect?{guard let raw=w[kCGWindowBounds as String] as? [String:Any] else{return nil};return CGRect(dictionaryRepresentation:raw as CFDictionary)}
var list=allWindows()
if let preview=list.first(where:{($0[kCGWindowName as String] as? String)?.contains(file.lastPathComponent) == true}),let pid=preview[kCGWindowOwnerPID as String] as? Int32,
 let bar=list.first(where:{($0[kCGWindowOwnerPID as String] as? Int32)==pathApp.processIdentifier}),let barFrame=bounds(bar) {
 let previewApp=AXUIElementCreateApplication(pid)
 for window in attribute(previewApp,kAXWindowsAttribute) as? [AXUIElement] ?? [] {
  guard (attribute(window,kAXTitleAttribute) as? String)?.contains(file.lastPathComponent) == true else{continue}
  var point=CGPoint(x:barFrame.minX,y:barFrame.minY-100)
  let value=AXValueCreate(.cgPoint,&point)!
  print("Quick Look position request: \(AXUIElementSetAttributeValue(window,kAXPositionAttribute as CFString,value).rawValue)")
 }
}
RunLoop.current.run(until:Date().addingTimeInterval(0.1));list=allWindows()
let bar=list.firstIndex{($0[kCGWindowOwnerPID as String] as? Int32)==pathApp.processIdentifier}
let preview=list.firstIndex{($0[kCGWindowName as String] as? String)?.contains(file.lastPathComponent) == true}
if let bar,let preview,let b=bounds(list[bar]),let q=bounds(list[preview]) {
 print("QUICK LOOK: intersects=\(b.intersects(q)); preview_above_panel=\(preview < bar); preview_layer=\(list[preview][kCGWindowLayer as String] ?? "?")")
 check(!b.intersects(q) || preview < bar,"address panel does not cover Quick Look")
} else {print("PASS: address panel is hidden during Quick Look")}
key(53)
wait("preview closes") {!allWindows().contains{($0[kCGWindowName as String] as? String)?.contains(file.lastPathComponent) == true}}
// Close only our dedicated test window.
if let close=attribute(testWindow,kAXCloseButtonAttribute) {AXUIElementPerformAction(close as! AXUIElement,kAXPressAction as CFString)}
wait("test window closed; original windows preserved"){windows().count == before}
// Restore clipboard only if it still contains our last fixture path.
if clipboard.string(forType:.string) == file.path {
    clipboard.clearContents()
    let items=savedItems.map{values -> NSPasteboardItem in let item=NSPasteboardItem();for(type,data) in values{item.setData(data,forType:type)};return item}
    clipboard.writeObjects(items)
}
print("ALL QUICK LOOK REGRESSIONS PASSED")
