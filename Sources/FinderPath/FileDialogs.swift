import AppKit
import ApplicationServices
import FinderPathCore
import os

struct FileDialogTarget {
    let hostPID: pid_t
    let windowID: Int
}

// Only descend through window chrome. Never walk browser pages, sidebars or
// file lists looking for a coincidentally named control.
func dialogDescendant(_ root: AXUIElement, depth: Int = 0, matching: (AXUIElement) -> Bool) -> AXUIElement? {
    if matching(root) { return root }
    guard depth < 7 else { return nil }
    let role = axValue(root, kAXRoleAttribute) as? String ?? ""
    guard ![kAXOutlineRole, kAXTableRole, kAXBrowserRole, "AXWebArea"].contains(role) else { return nil }
    for child in axElements(root) {
        if let result = dialogDescendant(child, depth: depth + 1, matching: matching) { return result }
    }
    return nil
}

func dialogControl(_ root: AXUIElement, identifier: String) -> AXUIElement? {
    dialogDescendant(root) { axValue($0, kAXIdentifierAttribute) as? String == identifier }
}

final class FileDialogMonitor {
    var onChange: ((FinderSnapshot?) -> Void)?
    var paused = false { didSet { refresh() } }
    private(set) var snapshot: FinderSnapshot?
    private var hostPID: pid_t = 0
    private var application: AXUIElement?
    private var observer: AXObserver?
    private var watched: [AXUIElement] = []
    private var tokens: [NSObjectProtocol] = []
    private var pending: DispatchWorkItem?
    private var geometryTimer: Timer?
    private var retries = 0
    var navigating = false

    init() {
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didHideApplicationNotification,
                     NSWorkspace.didUnhideApplicationNotification, NSWorkspace.didWakeNotification] {
            tokens.append(nc.addObserver(forName:name,object:nil,queue:.main) { [weak self] _ in
                self?.connect(); self?.refresh(); self?.schedule(after:0.15)
            })
        }
        tokens.append(NotificationCenter.default.addObserver(forName:NSApplication.didChangeScreenParametersNotification,object:nil,queue:.main) { [weak self] _ in self?.refresh() })
    }
    func start() { connect(); refresh() }
    private func connect() {
        let front = NSWorkspace.shared.frontmostApplication
        let pid = front?.processIdentifier ?? 0
        guard AXIsProcessTrusted(), pid > 0, pid != getpid(), front?.bundleIdentifier != "com.apple.finder" else { disconnect(); return }
        guard pid != hostPID else { return }
        disconnect(); hostPID = pid
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.1); application = app
        var result: AXObserver?
        let callback: AXObserverCallback = { _, _, _, context in
            guard let context else { return }
            Unmanaged<FileDialogMonitor>.fromOpaque(context).takeUnretainedValue().schedule()
        }
        if AXObserverCreate(pid,callback,&result) == .success, let result {
            observer = result
            CFRunLoopAddSource(CFRunLoopGetMain(),AXObserverGetRunLoopSource(result),.commonModes)
            for notification in [kAXWindowCreatedNotification,kAXFocusedWindowChangedNotification,kAXFocusedUIElementChangedNotification,
                                 kAXMainWindowChangedNotification,kAXLayoutChangedNotification,kAXCreatedNotification] { observe(app,notification) }
        }
    }
    private func observe(_ element: AXUIElement, _ notification: String) {
        guard let observer else { return }
        AXObserverAddNotification(observer,element,notification as CFString,Unmanaged.passUnretained(self).toOpaque())
    }
    func schedule(after delay: Double = 0.03) {
        retries = 0
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.connect(); self?.refresh() }
        pending = work; DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:work)
    }
    private func clear() {
        geometryTimer?.invalidate(); geometryTimer = nil
        if snapshot != nil { snapshot = nil; onChange?(nil) }
    }
    private func retryRefresh() {
        clear()
        guard retries < 15, hostPID > 0, NSWorkspace.shared.frontmostApplication?.processIdentifier == hostPID else { return }
        retries += 1; pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh() }
        pending = work; DispatchQueue.main.asyncAfter(deadline:.now()+0.1,execute:work)
    }
    private func disconnect() {
        pending?.cancel()
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(),AXObserverGetRunLoopSource(observer),.commonModes) }
        observer = nil; application = nil; hostPID = 0; watched = []; clear()
    }
    func refresh() {
        guard !paused, let application, hostPID == NSWorkspace.shared.frontmostApplication?.processIdentifier else { clear(); return }
        guard !navigating else { return }
        guard let window = axElement(application,kAXFocusedWindowAttribute) ?? axElement(application,kAXMainWindowAttribute),
              axValue(window,kAXMinimizedAttribute) as? Bool != true,
              let panel = dialogDescendant(window, matching: { axValue($0,kAXIdentifierAttribute) as? String == "open-panel" }),
              let frame = axFrame(panel), frame.width >= 320,
              let cancel = dialogControl(panel,identifier:"CancelButton"), let cancelFrame = axFrame(cancel),
              dialogControl(panel,identifier:"OKButton") != nil,
              let location = dialogControl(panel,identifier:"where popup"), let locationFrame = axFrame(location) else { retryRefresh(); return }

        if !watched.contains(where:{ CFEqual($0,panel) }) {
            watched = [panel]
            for item in [window,panel] {
                for n in [kAXMovedNotification,kAXResizedNotification,kAXUIElementDestroyedNotification,kAXLayoutChangedNotification] { observe(item,n) }
            }
        }
        // Hide while macOS's own Go to Folder sheet or a popup is open.
        if !axSheets(panel).isEmpty || dialogDescendant(location,matching:{ axValue($0,kAXRoleAttribute) as? String == kAXMenuRole }) != nil { clear(); return }
        // Same row as Cancel/Open, starting at the content column. All controls
        // in that row are subtracted below; an unknown layout fails closed.
        var left = contentLeft(panel, fallback:locationFrame.minX)
        var right = cancelFrame.minX - 14
        var occupied: [CGRect] = []
        collectControls(panel, into:&occupied)
        for control in occupied where control.maxY > cancelFrame.minY - 1 && control.minY < cancelFrame.maxY + 1 {
            if control.minX < left && control.maxX > left { left = control.maxX+12 }
        }
        for control in occupied where control.maxY > cancelFrame.minY - 1 && control.minY < cancelFrame.maxY + 1 {
            if control.minX >= left { right = min(right,control.minX-12) }
        }
        let anchor = CGRect(x:left,y:cancelFrame.midY-14,width:right-left,height:28)
        guard anchor.width >= 220, frame.insetBy(dx:8,dy:8).contains(anchor) else { retryRefresh(); return }
        let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],0) as? [[String:Any]] ?? []
        var panelPID: pid_t = 0; AXUIElementGetPid(panel,&panelPID)
        let candidates = infos.filter { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, [hostPID,panelPID].contains(pid),
                  let dictionary = info[kCGWindowBounds as String] as? [String:Any],
                  let bounds = CGRect(dictionaryRepresentation:dictionary as CFDictionary) else { return false }
            return abs(bounds.minX-frame.minX)<2 && abs(bounds.minY-frame.minY)<2 && abs(bounds.width-frame.width)<2 && abs(bounds.height-frame.height)<2
        }
        guard candidates.count == 1, let number = candidates[0][kCGWindowNumber as String] as? Int else { retryRefresh(); return }
        retries = 0
        // Native panels do not publish a reliable full current-directory URL.
        // Do not fabricate one from a localized folder title or a stale path.
        let next = FinderSnapshot(window:panel,windowID:number,frame:frame,url:FileManager.default.homeDirectoryForCurrentUser,
                                  anchor:anchor,embedded:true,virtualTitle:"Ordner- oder Dateipfad eingeben …",
                                  dialog:FileDialogTarget(hostPID:hostPID,windowID:number))
        snapshot = next; onChange?(next)
        if geometryTimer == nil {
            // A low-rate fallback exists only while a native chooser is visible;
            // XPC panel geometry notifications are not reliable in every host.
            let timer = Timer(timeInterval:0.15,repeats:true) { [weak self] _ in self?.refresh() }
            timer.tolerance = 0.03; RunLoop.main.add(timer,forMode:.common); geometryTimer = timer
        }
    }
    private func contentLeft(_ panel: AXUIElement, fallback: CGFloat) -> CGFloat {
        // The sidebar has its own scroll area, so choose the right-hand content
        // viewport below the toolbar without looking at its file-list contents.
        if let area = dialogDescendant(panel, matching:{
            guard axValue($0,kAXRoleAttribute) as? String == kAXScrollAreaRole, let f = axFrame($0),
                  let p = axFrame(panel) else { return false }
            return f.width > p.width/2 && f.minY > p.minY+40 && f.height > 80
        }), let f = axFrame(area) { return f.minX+16 }
        return fallback
    }
    private func collectControls(_ root: AXUIElement, depth: Int = 0, into result: inout [CGRect]) {
        guard depth < 7 else { return }
        let role = axValue(root,kAXRoleAttribute) as? String ?? ""
        if [kAXButtonRole,kAXPopUpButtonRole,kAXTextFieldRole,kAXCheckBoxRole].contains(role),let f = axFrame(root),f.width>0 { result.append(f) }
        guard ![kAXOutlineRole,kAXTableRole,kAXBrowserRole,"AXWebArea"].contains(role) else { return }
        for child in axElements(root) { collectControls(child,depth:depth+1,into:&result) }
    }
    deinit {
        disconnect()
        for token in tokens { NSWorkspace.shared.notificationCenter.removeObserver(token); NotificationCenter.default.removeObserver(token) }
    }
}

final class FileDialogNavigator {
    private let logger = Logger(subsystem:"de.local.FinderPath",category:"dialog")
    private let monitor: FileDialogMonitor
    private var generation = 0
    init(monitor: FileDialogMonitor) { self.monitor = monitor }
    func cancel() { generation += 1; monitor.navigating = false; monitor.schedule() }
    func navigate(_ url: URL, target: FileDialogTarget, completion: @escaping (Result<URL?,Error>) -> Void) {
        guard let panel = currentPanel(target), axSheets(panel).isEmpty else { completion(.failure(NavigationError.changed)); return }
        monitor.navigating = true
        generation += 1
        let token = generation
        let deadline = Date().addingTimeInterval(2)
        func waitForEditor() {
            guard self.generation == token else { return }
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target.hostPID else { finish(.failure(NavigationError.changed)); return }
            guard let current = self.currentPanel(target) else {
                if Date() < deadline { DispatchQueue.main.asyncAfter(deadline:.now()+0.05,execute:waitForEditor) }
                else { finish(.failure(NavigationError.changed)) }
                return
            }
            if let sheet = axSheets(current).first(where:{ axValue($0,kAXIdentifierAttribute) as? String == "GoToWindow" }),
               let field = dialogControl(sheet,identifier:"PathTextField") {
                guard AXUIElementSetAttributeValue(field,kAXFocusedAttribute as CFString,kCFBooleanTrue) == .success else { finish(.failure(NavigationError.changed)); return }
                self.postKey(0,flags:.maskCommand,pid:target.hostPID)
                self.postText(url.path,pid:target.hostPID)
                DispatchQueue.main.asyncAfter(deadline:.now()+0.15) {
                    guard self.generation == token else { return }
                    guard self.isCurrent(target),axValue(field,kAXValueAttribute) as? String == url.path else { finish(.failure(NavigationError.dialogInput)); return }
                    // Return belongs only to the nested Go to Folder sheet.
                    // Never press the chooser's Open/Upload confirmation button.
                    guard let panel = self.currentPanel(target), dialogControl(panel,identifier:"GoToWindow") != nil else { finish(.failure(NavigationError.changed)); return }
                    self.postKey(36,pid:target.hostPID)
                    waitForNavigation(sheet, deadline:Date().addingTimeInterval(3))
                }
            } else if Date() < deadline { DispatchQueue.main.asyncAfter(deadline:.now()+0.05,execute:waitForEditor) }
            else { finish(.failure(NavigationError.dialogEditor)) }
        }
        func waitForNavigation(_ sheet: AXUIElement, deadline: Date) {
            guard self.generation == token else { return }
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target.hostPID else { finish(.failure(NavigationError.changed)); return }
            guard let panel = self.currentPanel(target) else {
                if Date() < deadline { DispatchQueue.main.asyncAfter(deadline:.now()+0.05) { waitForNavigation(sheet,deadline:deadline) } }
                else { finish(.failure(NavigationError.changed)) }
                return
            }
            if dialogControl(panel,identifier:"GoToWindow") == nil { finish(.success(nil)) }
            else if Date() < deadline { DispatchQueue.main.asyncAfter(deadline:.now()+0.05) { waitForNavigation(sheet,deadline:deadline) } }
            else { finish(.failure(NavigationError.dialog)) }
        }
        func finish(_ result: Result<URL?,Error>) {
            guard self.generation == token else { return }
            if case .failure(let error) = result { self.logger.error("Dateidialog-Navigation fehlgeschlagen: \(error.localizedDescription)") }
            self.monitor.navigating = false; self.monitor.schedule(); completion(result)
        }
        // Releasing a nonactivating panel's key focus takes a run-loop turn.
        // Do not send the host's shortcut while our field editor still owns it.
        DispatchQueue.main.asyncAfter(deadline:.now()+0.08) {
            guard self.generation == token else { return }
            guard self.isCurrent(target) else { finish(.failure(NavigationError.changed)); return }
            let host = AXUIElementCreateApplication(target.hostPID)
            if let window = axElement(host,kAXMainWindowAttribute) ?? axElement(host,kAXFocusedWindowAttribute) {
                // Modal choosers do not always reclaim key status when an
                // external nonactivating panel resigns. Re-focus only the
                // validated owner window; never activate another application.
                AXUIElementPerformAction(window,kAXRaiseAction as CFString)
                AXUIElementSetAttributeValue(host,kAXFocusedWindowAttribute as CFString,window)
            }
            DispatchQueue.main.asyncAfter(deadline:.now()+0.08) {
                guard self.generation == token else { return }
                guard self.isCurrent(target) else { finish(.failure(NavigationError.changed)); return }
                self.postKey(5,flags:[.maskCommand,.maskShift],pid:target.hostPID)
                waitForEditor()
            }
        }
    }
    private func isCurrent(_ target: FileDialogTarget) -> Bool {
        currentPanel(target) != nil
    }
    private func currentPanel(_ target: FileDialogTarget) -> AXUIElement? {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target.hostPID else { return nil }
        let app = AXUIElementCreateApplication(target.hostPID)
        AXUIElementSetMessagingTimeout(app,0.1)
        guard let focused = axElement(app,kAXFocusedWindowAttribute) ?? axElement(app,kAXMainWindowAttribute) else { return nil }
        let isGo = axValue(focused,kAXIdentifierAttribute) as? String == "GoToWindow"
        let root = isGo ? axElement(app,kAXMainWindowAttribute) : focused
        guard let root, let current = dialogControl(root,identifier:"open-panel"),let frame = axFrame(current) else { return nil }
        if isGo {
            guard let go = dialogControl(current,identifier:"GoToWindow"),let goFrame = axFrame(go),let focusedFrame = axFrame(focused),goFrame == focusedFrame else { return nil }
        }
        // XPC accessibility proxies may be replaced as nested sheets open.
        // Re-resolve them against the stable WindowServer ID before each step.
        let infos = CGWindowListCopyWindowInfo([.optionIncludingWindow],CGWindowID(target.windowID)) as? [[String:Any]] ?? []
        guard let info = infos.first,info[kCGWindowIsOnscreen as String] as? Bool == true,
              let bounds = info[kCGWindowBounds as String] as? [String:Any],
              let rect = CGRect(dictionaryRepresentation:bounds as CFDictionary),
              abs(rect.minX-frame.minX)<2,abs(rect.minY-frame.minY)<2,abs(rect.width-frame.width)<2,abs(rect.height-frame.height)<2 else { return nil }
        return current
    }
    private func postKey(_ key: CGKeyCode, flags: CGEventFlags = [], pid: pid_t) {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
        for down in [true,false] {
            let event = CGEvent(keyboardEventSource:CGEventSource(stateID:.privateState),virtualKey:key,keyDown:down)
            event?.flags = flags
            // Native choosers route input through AppKit's XPC service. Sending
            // keys only to the host PID bypasses that routing and drops input.
            event?.post(tap:.cghidEventTap)
        }
    }
    private func postText(_ text: String, pid: pid_t) {
        let chars = Array(text.utf16)
        var offset = 0
        while offset < chars.count {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
            var end = min(chars.count,offset+16)
            if end < chars.count, (0xD800...0xDBFF).contains(chars[end-1]) { end -= 1 }
            let chunk = Array(chars[offset..<end])
            for down in [true,false] {
                let event = CGEvent(keyboardEventSource:CGEventSource(stateID:.privateState),virtualKey:0,keyDown:down)
                event?.keyboardSetUnicodeString(stringLength:chunk.count,unicodeString:chunk); event?.post(tap:.cghidEventTap)
            }
            offset = end
        }
    }
}
