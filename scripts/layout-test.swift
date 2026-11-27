// Real Finder/AppKit regression: input and suggestion labels must fit and be centered.
// Run with the installed app: swift scripts/layout-test.swift [capture-directory]
import AppKit
import ApplicationServices

func value(_ e: AXUIElement, _ key: String) -> CFTypeRef? {
    var result: CFTypeRef?; AXUIElementCopyAttributeValue(e, key as CFString, &result); return result
}
func children(_ e: AXUIElement) -> [AXUIElement] { value(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
func find(_ e: AXUIElement, _ matches: (AXUIElement) -> Bool) -> AXUIElement? {
    if matches(e) { return e }; for child in children(e) { if let match = find(child, matches) { return match } }; return nil
}
func rect(_ e: AXUIElement) -> CGRect? {
    guard let p = value(e,kAXPositionAttribute), let s = value(e,kAXSizeAttribute) else { return nil }
    var point = CGPoint.zero, size = CGSize.zero
    AXValueGetValue(p as! AXValue,.cgPoint,&point); AXValueGetValue(s as! AXValue,.cgSize,&size)
    return CGRect(origin:point,size:size)
}
func pause(_ seconds: Double) { RunLoop.current.run(until:Date().addingTimeInterval(seconds)) }
func wait(_ name: String, _ test: () -> Bool) {
    let end = Date().addingTimeInterval(5)
    while !test() { if Date() > end { fatalError("FAIL: \(name)") }; pause(0.04) }
    print("PASS: \(name)")
}
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/qa"
try FileManager.default.createDirectory(atPath:output,withIntermediateDirectories:true)
let fixture = URL(fileURLWithPath:"/Users/Shared/FinderPath Layout \(UUID().uuidString.prefix(6))")
for name in ["Projects", "Projekte ä 日本語", "Typography gyjp"] {
    try FileManager.default.createDirectory(at:fixture.appendingPathComponent(name),withIntermediateDirectories:true)
}
let finder = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first!
let own = NSRunningApplication.runningApplications(withBundleIdentifier:"de.local.FinderPath").first!
let finderAX = AXUIElementCreateApplication(finder.processIdentifier), appAX = AXUIElementCreateApplication(own.processIdentifier)
let previous = NSWorkspace.shared.frontmostApplication
let clipboard = NSPasteboard.general
let saved = (clipboard.pasteboardItems ?? []).map { item in item.types.compactMap { type in item.data(forType:type).map { (type,$0) } } }
var testWindow: AXUIElement?
defer {
    if let w = testWindow, let close = value(w,kAXCloseButtonAttribute) { AXUIElementPerformAction(close as! AXUIElement,kAXPressAction as CFString) }
    clipboard.clearContents()
    clipboard.writeObjects(saved.map { entries -> NSPasteboardItem in let item = NSPasteboardItem(); for (t,d) in entries { item.setData(d,forType:t) }; return item })
    try? FileManager.default.removeItem(at:fixture)
    previous?.activate(options:[])
}
NSWorkspace.shared.open(fixture)
wait("dedicated layout window") {
    testWindow = (value(finderAX,kAXWindowsAttribute) as? [AXUIElement] ?? []).first { value($0,kAXTitleAttribute) as? String == fixture.lastPathComponent }
    return testWindow != nil
}
var position = CGPoint(x:128,y:150), size = CGSize(width:920,height:540)
AXUIElementSetAttributeValue(testWindow!,kAXPositionAttribute as CFString,AXValueCreate(.cgPoint,&position)!)
AXUIElementSetAttributeValue(testWindow!,kAXSizeAttribute as CFString,AXValueCreate(.cgSize,&size)!)
func key(_ code: CGKeyCode, _ flags: CGEventFlags = [], global: Bool = false) {
    guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else { fatalError("Interrupted: Finder lost focus") }
    for down in [true,false] {
        let event = CGEvent(keyboardEventSource:CGEventSource(stateID:.privateState),virtualKey:code,keyDown:down)!
        event.flags = flags
        if global { event.post(tap:.cghidEventTap) } else { event.postToPid(own.processIdentifier) }
        pause(0.015)
    }; pause(0.12)
}
func windows() -> [AXUIElement] { value(appAX,kAXWindowsAttribute) as? [AXUIElement] ?? [] }
func editor() -> AXUIElement? { windows().compactMap { find($0) { value($0,kAXRoleAttribute) as? String == kAXTextFieldRole } }.first }
pause(0.6); key(37,.maskCommand,global:true)
wait("Cmd+L editor") { editor() != nil }
clipboard.clearContents(); clipboard.setString(fixture.path+"/Pr",forType:.string); key(9,.maskCommand)
wait("two suggestions") { windows().contains { find($0) { value($0,kAXValueAttribute) as? String == "Projects/" } != nil } }
pause(0.2)
let bar = windows().first { (rect($0)?.height ?? 99) < 40 }!
let barRect = rect(bar)!, textRect = rect(editor()!)!
precondition(abs(barRect.midY-textRect.midY) <= 1, "Editor is not centered: \(barRect), \(textRect)")
precondition(barRect.insetBy(dx:0,dy:-1).contains(textRect), "Editor is clipped")
for window in windows() {
    if let row = find(window, { value($0,kAXRoleAttribute) as? String == kAXRowRole }),
       let label = find(row, { value($0,kAXRoleAttribute) as? String == kAXStaticTextRole }),
       let rowRect = rect(row), let labelRect = rect(label) {
        precondition(rowRect.contains(labelRect), "Completion label is clipped: \(rowRect), \(labelRect)")
        precondition(abs(rowRect.midY-labelRect.midY) <= 1, "Completion label is not centered")
        print("PASS: row \(rowRect), text \(labelRect)")
    }
}
let f = rect(testWindow!)!
let capture = CGRect(x:f.minX,y:max(f.minY,f.maxY-180),width:f.width,height:220)
let process = Process(); process.executableURL = URL(fileURLWithPath:"/usr/sbin/screencapture")
process.arguments = ["-x","-R","\(Int(capture.minX)),\(Int(capture.minY)),\(Int(capture.width)),\(Int(capture.height))",output+"/layout.png"]
try process.run(); process.waitUntilExit()
print("PASS: editor \(textRect) centered in \(barRect); screenshot \(output)/layout.png")
key(53)
