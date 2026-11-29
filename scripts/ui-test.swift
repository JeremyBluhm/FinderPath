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
var fixtureFailureDiagnostics:()->Void = {}
func wait(_ name:String,seconds:Double = 3,_ test:()->Bool) {
    let end=Date().addingTimeInterval(seconds)
    while !test() { if Date()>end { fputs("FAIL: \(name); frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none")\n",stderr);fixtureFailureDiagnostics();fixtureFailureCleanup();exit(1) };RunLoop.current.run(until:Date().addingTimeInterval(0.04)) }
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
let file=child.appendingPathComponent("Beispiel ü.txt")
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
fixtureFailureCleanup = {
    if ProcessInfo.processInfo.environment["FINDERPATH_KEEP_TEST_WINDOW"] != "1",let close=attribute(testWindow,kAXCloseButtonAttribute) {AXUIElementPerformAction(close as! AXUIElement,kAXPressAction as CFString)}
}
let total=windows().count
func editor()->AXUIElement? {
    for window in attribute(appAX,kAXWindowsAttribute) as? [AXUIElement] ?? [] {
        if let field=find(window,where:{attribute($0,kAXRoleAttribute) as? String == kAXTextFieldRole}) {return field}
    };return nil
}
fixtureFailureDiagnostics = {
    let focused=attribute(finderAX,kAXFocusedWindowAttribute).map{$0 as! AXUIElement}
    print("FOCUSED FIXTURE:",focused.flatMap{attribute($0,kAXTitleAttribute) as? String} == fixture.lastPathComponent)
    print("BAR WINDOWS:",(attribute(appAX,kAXWindowsAttribute) as? [AXUIElement] ?? []).count)
    if let field=editor(){print("EDITOR VALUE:",attribute(field,kAXValueAttribute) as Any);print("EDITOR SELECTION:",attribute(field,kAXSelectedTextAttribute) as Any)}
    print("EXPECTED FIXTURE:",fixture.path)
}
func begin(){
    // WindowServer animations and the asynchronous Finder URL query must settle first.
    RunLoop.current.run(until:Date().addingTimeInterval(0.35))
    key(37,flags:.maskCommand)
    wait("Cmd+L activates address editor"){editor() != nil}
}
let clipboard=NSPasteboard.general
let savedItems:[[(NSPasteboard.PasteboardType,Data)]]=(clipboard.pasteboardItems ?? []).map{item in item.types.compactMap{type in item.data(forType:type).map{(type,$0)}}}
func restoreClipboardIfOwned() {
    guard let text=clipboard.string(forType:.string),text.hasPrefix(fixture.path) || text.hasPrefix(fixture.absoluteString) else {return}
    clipboard.clearContents()
    clipboard.writeObjects(savedItems.map { values -> NSPasteboardItem in
        let item=NSPasteboardItem();for(type,data) in values{item.setData(data,forType:type)};return item
    })
}
let closeFailedWindow=fixtureFailureCleanup
fixtureFailureCleanup = {restoreClipboardIfOwned();closeFailedWindow()}
func paste(_ text:String) {
    clipboard.clearContents();clipboard.setString(text,forType:.string)
    key(9,flags:.maskCommand,pid:pathApp.processIdentifier)
    wait("Cmd+V inserts exact path"){editor().flatMap{attribute($0,kAXValueAttribute) as? String} == text}
}
func submit(_ text:String,title:String) {
    begin();paste(text);key(36,pid:pathApp.processIdentifier)
    wait("Enter navigates existing window to \(title)"){attribute(testWindow,kAXTitleAttribute) as? String == title}
    wait("navigation creates no extra Finder window"){windows().count == total}
}
wait("Finder remains frontmost"){NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"}
wait("bar is attached to the newly opened folder",seconds:5) {
 for w in attribute(appAX,kAXWindowsAttribute) as? [AXUIElement] ?? [] {
  if find(w,where:{attribute($0,kAXRoleAttribute) as? String == kAXButtonRole && attribute($0,kAXTitleAttribute) as? String == fixture.lastPathComponent}) != nil {return true}
 };return false
}
begin()
wait("entire current path is selected"){editor().flatMap{attribute($0,kAXSelectedTextAttribute) as? String} == fixture.path}
key(8,flags:.maskCommand,pid:pathApp.processIdentifier)
check(clipboard.string(forType:.string) == fixture.path,"Cmd+C copies selected path")
paste(child.path)
key(0,flags:.maskCommand,pid:pathApp.processIdentifier)
check(editor().flatMap{attribute($0,kAXSelectedTextAttribute) as? String} == child.path,"Cmd+A selects entire edited path")
key(36,pid:pathApp.processIdentifier)
wait("Unicode and spaces navigate"){attribute(testWindow,kAXTitleAttribute) as? String == child.lastPathComponent}
wait("valid path stays in same window"){windows().count == total}
submit("Unterordner",title:nested.lastPathComponent)
submit("..",title:child.lastPathComponent)
submit(file.absoluteString,title:child.lastPathComponent)
wait("file is selected in Finder") {
    // Verify Finder's actual selection, independent of hidden filename extensions
    // and the AX subtree used by the current Finder view.
    let script = NSAppleScript(source:"tell application \"Finder\" to get POSIX path of (item 1 of (get selection) as alias)")!
    var error: NSDictionary?
    let reply = script.executeAndReturnError(&error)
    return error == nil && reply.stringValue == file.path
}
begin();paste(fixture.path+"/")
RunLoop.current.run(until:Date().addingTimeInterval(0.25))
key(125,pid:pathApp.processIdentifier);key(125,pid:pathApp.processIdentifier);key(36,pid:pathApp.processIdentifier)
wait("arrow keys select a suggestion and Enter opens it"){attribute(testWindow,kAXTitleAttribute) as? String == second.lastPathComponent}
// Breadcrumbs expose native AXPress actions.
RunLoop.current.run(until:Date().addingTimeInterval(0.2))
var parentButton:AXUIElement?
for w in attribute(appAX,kAXWindowsAttribute) as? [AXUIElement] ?? [] {
 if let button=find(w,where:{attribute($0,kAXRoleAttribute) as? String == kAXButtonRole && attribute($0,kAXTitleAttribute) as? String == fixture.lastPathComponent}) {parentButton=button}
}
check(parentButton != nil,"parent breadcrumb is accessible")
AXUIElementPerformAction(parentButton!,kAXPressAction as CFString)
wait("clicking a breadcrumb navigates to its ancestor"){attribute(testWindow,kAXTitleAttribute) as? String == fixture.lastPathComponent}
begin();paste(fixture.path+"/Pro")
RunLoop.current.run(until:Date().addingTimeInterval(0.3));key(48,pid:pathApp.processIdentifier)
wait("Tab completes matching directory") {editor().flatMap{attribute($0,kAXValueAttribute) as? String} == child.path+"/"}
// The mouse-selectable suggestion panel must preserve the editor's key focus.
var mouseTarget:AXUIElement?
wait("completion row is accessible to the mouse") {
 for w in attribute(appAX,kAXWindowsAttribute) as? [AXUIElement] ?? [] {
  if let item=find(w,where:{attribute($0,kAXValueAttribute) as? String == nested.lastPathComponent+"/"}) {mouseTarget=item;return true}
 };return false
}
var position=CGPoint.zero,size=CGSize.zero
AXValueGetValue(attribute(mouseTarget!,kAXPositionAttribute) as! AXValue,.cgPoint,&position)
AXValueGetValue(attribute(mouseTarget!,kAXSizeAttribute) as! AXValue,.cgSize,&size)
let oldPointer=CGEvent(source:nil)!.location
let click=CGPoint(x:position.x+min(size.width/2,70),y:position.y+size.height/2)
for type in [CGEventType.leftMouseDown,.leftMouseUp] {
 CGEvent(mouseEventSource:nil,mouseType:type,mouseCursorPosition:click,mouseButton:.left)!.post(tap:.cghidEventTap)
 RunLoop.current.run(until:Date().addingTimeInterval(0.02))
}
CGWarpMouseCursorPosition(oldPointer)
wait("mouse selects suggestion without losing the editor") {editor().flatMap{attribute($0,kAXValueAttribute) as? String} == nested.path+"/"}
key(36,pid:pathApp.processIdentifier)
wait("mouse-selected path navigates with Enter"){attribute(testWindow,kAXTitleAttribute) as? String == nested.lastPathComponent}
begin()
key(53,pid:pathApp.processIdentifier)
wait("Escape returns to breadcrumbs"){editor() == nil}
begin();paste(fixture.path+"/does-not-exist");key(36,pid:pathApp.processIdentifier)
wait("invalid path shows inline error") {
    for w in attribute(appAX,kAXWindowsAttribute) as? [AXUIElement] ?? [] {
        if find(w,where:{(attribute($0,kAXValueAttribute) as? String)?.contains("nicht gefunden") == true}) != nil {return true}
    };return false
}
check(windows().count == total,"invalid path opens no new window")
key(53,pid:pathApp.processIdentifier)
// Close only our dedicated test window.
if let close=attribute(testWindow,kAXCloseButtonAttribute) {AXUIElementPerformAction(close as! AXUIElement,kAXPressAction as CFString)}
wait("test window closed; original windows preserved"){windows().count == before}
// Restore clipboard only if it still contains our last fixture path.
restoreClipboardIfOwned()
print("ALL UI REGRESSIONS PASSED")
