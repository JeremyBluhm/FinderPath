import AppKit
import ApplicationServices
let previous=NSWorkspace.shared.frontmostApplication
let app=NSRunningApplication.runningApplications(withBundleIdentifier:"de.local.FinderPath").first!
let own=AXUIElementCreateApplication(app.processIdentifier)
func v(_ e:AXUIElement,_ n:String)->CFTypeRef?{var x:CFTypeRef?;AXUIElementCopyAttributeValue(e,n as CFString,&x);return x}
NSWorkspace.shared.open(URL(fileURLWithPath:"/Applications",isDirectory:true))
let deadline=Date().addingTimeInterval(3)
var appeared=false
while Date()<deadline {
 if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder",
    (v(own,kAXWindowsAttribute) as? [AXUIElement] ?? []).contains(where:{v($0,kAXTitleAttribute) as? String == "Finder-Adressleiste"}) {appeared=true;break}
 RunLoop.current.run(until:Date().addingTimeInterval(0.04))
}
print("FinderPath reattached to a real Applications window after Finder restart:",appeared)
if let previous,previous.bundleIdentifier != "com.apple.finder" {_ = previous.activate(options:[])}
RunLoop.current.run(until:Date().addingTimeInterval(0.2))
let activePanels=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],0) as? [[String:Any]] ?? []
print("Panels visible after return to previous app:",activePanels.filter{($0[kCGWindowOwnerPID as String] as? Int32)==app.processIdentifier}.count)
