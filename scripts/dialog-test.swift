// Native NSOpenPanel integration. Run with no simultaneous keyboard input.
// Creates its own chooser and fixture, never confirms an upload or opens a user file.
import AppKit
import ApplicationServices

func ui<T>(_ body:()->T)->T { Thread.isMainThread ? body() : DispatchQueue.main.sync(execute:body) }

func attribute(_ element:AXUIElement,_ name:String)->CFTypeRef? { var value:CFTypeRef?;AXUIElementCopyAttributeValue(element,name as CFString,&value);return value }
func find(_ root:AXUIElement,_ depth:Int=0,matching:(AXUIElement)->Bool)->AXUIElement? {
    if matching(root){return root};guard depth<8 else{return nil}
    for child in attribute(root,kAXChildrenAttribute) as? [AXUIElement] ?? [] {if let value=find(child,depth+1,matching:matching){return value}}
    return nil
}
func frame(_ element:AXUIElement)->CGRect {
    var point=CGPoint.zero,size=CGSize.zero
    AXValueGetValue(attribute(element,kAXPositionAttribute) as! AXValue,.cgPoint,&point)
    AXValueGetValue(attribute(element,kAXSizeAttribute) as! AXValue,.cgSize,&size)
    return CGRect(origin:point,size:size)
}
var diagnostic:()->Void = {}
func wait(_ name:String,seconds:Double=7,_ test:()->Bool) {
    let deadline=Date().addingTimeInterval(seconds)
    while !test(){guard Date()<deadline else{fputs("FAIL: \(name)\n",stderr);diagnostic();if CommandLine.arguments.contains("--keep-on-failure"){RunLoop.current.run()};exit(1)};Thread.sleep(forTimeInterval:0.03)}
    print("PASS: \(name)");fflush(stdout)
}
func key(_ code:CGKeyCode,flags:CGEventFlags=[],pid:pid_t?=nil) {
    for down in [true,false] {
        let event=CGEvent(keyboardEventSource:CGEventSource(stateID:.privateState),virtualKey:code,keyDown:down)!
        event.flags=flags
        if let pid{event.postToPid(pid)}else{event.post(tap:.cghidEventTap)}
    }
    Thread.sleep(forTimeInterval:0.1)
}
let app=NSApplication.shared
app.setActivationPolicy(.regular)
let window=NSWindow(contentRect:NSRect(x:220,y:160,width:900,height:670),styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
window.title="FinderPath File Dialog Regression"
let panel=NSOpenPanel()
let fixture=FileManager.default.temporaryDirectory.appendingPathComponent("FinderPath-Dialog-\(UUID().uuidString)",isDirectory:true)
let folder=fixture.appendingPathComponent("Ordner ü 日本語",isDirectory:true)
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
let file=folder.appendingPathComponent("Prüfung ü.txt")
try Data("Local FinderPath fixture".utf8).write(to:file)
panel.directoryURL=fixture;panel.canChooseDirectories=false
if CommandLine.arguments.contains("--accessory") || CommandLine.arguments.contains("--accessory-open") {
    let accessory=NSView(frame:NSRect(x:0,y:0,width:350,height:54))
    let checkbox=NSButton(checkboxWithTitle:"Test accessory option",target:nil,action:nil)
    checkbox.frame=NSRect(x:12,y:14,width:300,height:24)
    accessory.addSubview(checkbox);panel.accessoryView=accessory
    panel.isAccessoryViewDisclosed=CommandLine.arguments.contains("--accessory-open")
}
window.makeKeyAndOrderFront(nil)
panel.beginSheetModal(for:window){_ in}

// Keep the host's AppKit event loop free while driving its chooser. Running a
// blocking wait inside the main queue prevents it from receiving the very keys
// under test, even if a nested CFRunLoop processes accessibility requests.
DispatchQueue.global(qos:.userInitiated).asyncAfter(deadline:.now()+0.4) {
    ui { app.activate(ignoringOtherApps:true) }
    let finderPath=NSRunningApplication.runningApplications(withBundleIdentifier:"de.local.FinderPath").first!
    let target=AXUIElementCreateApplication(finderPath.processIdentifier)
    func windows()->[AXUIElement]{attribute(target,kAXWindowsAttribute) as? [AXUIElement] ?? []}
    func field()->AXUIElement? {
        for w in windows(){if let f=find(w,matching:{attribute($0,kAXRoleAttribute) as? String == kAXTextFieldRole}){return f}}
        return nil
    }
    func bar()->AXUIElement? {windows().first{find($0,matching:{(attribute($0,kAXValueAttribute) as? String)?.contains("Ordner- oder Dateipfad") == true}) != nil}}
    diagnostic = {
        print("HOST=\(NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0) SELF=\(getpid()) DIR=\(ui { panel.directoryURL?.path } ?? "none")")
        let host=AXUIElementCreateApplication(getpid())
        if let native=find(host,matching:{attribute($0,kAXRoleAttribute) as? String == kAXTextFieldRole && attribute($0,kAXSubroleAttribute) as? String != kAXSearchFieldSubrole}){print("NATIVE=\(attribute(native,kAXValueAttribute) ?? "none" as CFString)")}
        for w in windows(){
            if let text=find(w,matching:{attribute($0,kAXRoleAttribute) as? String == kAXTextFieldRole}){print("EDITOR=\(attribute(text,kAXValueAttribute) ?? "none" as CFString)")}
            if let error=find(w,matching:{let text=attribute($0,kAXValueAttribute) as? String ?? "";return text.contains("Dateidialog") || text.contains("Zielfenster")}){print("ERROR=\(attribute(error,kAXValueAttribute) ?? "none" as CFString)")}
        }
        fflush(stdout)
    }
    wait("test host is active"){NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid()}
    var capturedBar:AXUIElement?
    wait("path bar detected in native chooser"){capturedBar=bar();return capturedBar != nil}
    let hostAX=AXUIElementCreateApplication(getpid())
    let owner=(attribute(hostAX,kAXWindowsAttribute) as! [AXUIElement]).first!
    let cancel=find(owner,matching:{attribute($0,kAXIdentifierAttribute) as? String == "CancelButton"})!
    let confirm=find(owner,matching:{attribute($0,kAXIdentifierAttribute) as? String == "OKButton"})!
    let infos=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],0) as! [[String:Any]]
    let barFrames=infos.compactMap{info->CGRect? in
        guard info[kCGWindowOwnerPID as String] as? pid_t == finderPath.processIdentifier,
              let bounds=info[kCGWindowBounds as String] as? [String:Any],let rect=CGRect(dictionaryRepresentation:bounds as CFDictionary),
              rect.height>=26,rect.height<=36 else{return nil};return rect
    }
    guard let barFrame=barFrames.first else{fputs("FAIL: no visible chooser bar geometry\n",stderr);exit(1)}
    let cancelFrame=frame(cancel),confirmFrame=frame(confirm)
    wait("bar shares action row without covering Cancel or Open"){
        !barFrame.intersects(cancelFrame) && !barFrame.intersects(confirmFrame) && abs(barFrame.midY-cancelFrame.midY)<2
    }
    if CommandLine.arguments.contains("--accessory") || CommandLine.arguments.contains("--accessory-open") {
        let options=find(owner,matching:{attribute($0,kAXIdentifierAttribute) as? String == "OptionsButton"})!
        wait("accessory Options button remains visible beside path field") { !barFrame.intersects(frame(options)) && barFrame.minX > frame(options).maxX }
    }
    func enter(_ path:String) {
        key(37,flags:.maskCommand)
        wait("Cmd+L focuses chooser path field"){field() != nil}
        guard AXUIElementSetAttributeValue(field()!,kAXValueAttribute as CFString,path as CFString) == .success else{fatalError("field write")}
        key(36,pid:finderPath.processIdentifier)
    }
    enter(folder.path)
    wait("folder navigation changes the same chooser"){ui { panel.directoryURL?.standardizedFileURL == folder.standardizedFileURL }}
    wait("chooser remains open after folder navigation"){ui { panel.isVisible } && field() == nil}
    enter(file.absoluteString)
    wait("file URL selects file without accepting chooser"){ui {panel.urls.contains{ $0.standardizedFileURL == file.standardizedFileURL } && panel.isVisible}}
    enter(fixture.path+"/missing")
    wait("invalid input shows an error without closing chooser"){
        windows().contains{find($0,matching:{(attribute($0,kAXValueAttribute) as? String)?.contains("nicht gefunden") == true}) != nil} && ui {panel.isVisible}
    }
    key(53,pid:finderPath.processIdentifier)
    wait("Escape returns from editor"){field() == nil}
    ui {panel.cancel(nil)}
    wait("bar removed after chooser closes"){bar() == nil && ui {!panel.isVisible}}
    ui {window.close()}
    print("ALL FILE DIALOG REGRESSIONS PASSED");fflush(stdout)
    ui {app.terminate(nil)}
}
app.run()
