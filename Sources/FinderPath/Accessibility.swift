import AppKit
import ApplicationServices
import QuartzCore

func axValue(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
    return value
}
func axElements(_ element: AXUIElement, _ attribute: String = kAXChildrenAttribute) -> [AXUIElement] { axValue(element, attribute) as? [AXUIElement] ?? [] }
func axElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
    guard let value = axValue(element, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return (value as! AXUIElement)
}
func axFrame(_ element: AXUIElement) -> CGRect? {
    guard let p = axValue(element, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(), let s = axValue(element, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
    var point = CGPoint.zero, size = CGSize.zero
    guard AXValueGetValue(p as! AXValue, .cgPoint, &point), AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
    return CGRect(origin: point, size: size)
}
func appKitFrame(_ frame: CGRect) -> NSRect {
    // AX uses the top-left of the primary display, not the union of all displays.
    let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
    return NSRect(x: frame.minX, y: primaryHeight - frame.maxY, width: frame.width, height: frame.height)
}
func descendants(_ root: AXUIElement, depth: Int = 0, matching: (AXUIElement) -> Bool) -> AXUIElement? {
    if matching(root) { return root }
    guard depth < 5 else { return nil }
    for child in axElements(root) {
        // Do not traverse Finder file lists or sidebar rows.
        let role = axValue(child, kAXRoleAttribute) as? String ?? ""
        if role == kAXOutlineRole || role == kAXTableRole || role == kAXBrowserRole { continue }
        if let match = descendants(child, depth: depth + 1, matching: matching) { return match }
    }
    return nil
}
struct FinderSnapshot {
    let window: AXUIElement
    let windowID: Int
    let frame: CGRect
    let url: URL
    let anchor: CGRect
    let embedded: Bool
    let virtualTitle: String?
    var dialog: FileDialogTarget? = nil
    var isTargetActive: Bool {
        if let dialog { return NSWorkspace.shared.frontmostApplication?.processIdentifier == dialog.hostPID }
        return NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
    }
}
final class FinderMonitor: NSObject {
    var onChange: ((FinderSnapshot?) -> Void)?
    private(set) var finderIsActive = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
    var isEditing: (() -> Bool)?
    var onGeometry: ((FinderSnapshot) -> Void)?
    weak var movementWindow: NSWindow?
    private var movementSeed: FinderSnapshot?
    private var movementTimer: Timer?
    private var movementLink: AnyObject?
    private var movementDeadline = Date.distantPast
    private var observer: AXObserver?
    private var application: AXUIElement?
    private var watched: [AXUIElement] = []
    private var tokens: [NSObjectProtocol] = []
    private var pending: DispatchWorkItem?
    private(set) var snapshot: FinderSnapshot?
    private var finderPID: pid_t = 0
    private var revision = 0
    private var mappingRetries = 0
    var paused = false { didSet { refresh() } }
    var forceShelf = false
    override init() {
        super.init()
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didUnhideApplicationNotification, NSWorkspace.didHideApplicationNotification, NSWorkspace.didWakeNotification] {
            tokens.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let self else { return }
                self.finderIsActive = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
                if note.name == NSWorkspace.activeSpaceDidChangeNotification { self.hide(); self.schedule(after: 0.35) }
                else {
                    self.connect(); self.refresh()
                    // Workspace activation can precede Finder's focused-window/Space update.
                    if name == NSWorkspace.didActivateApplicationNotification || name == NSWorkspace.didUnhideApplicationNotification {
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.15) { [weak self] in self?.refresh() }
                    }
                }
            })
        }
        tokens.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.refresh() })
    }
    func start() { finderIsActive = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"; connect(); refresh() }
    func connect() {
        guard AXIsProcessTrusted(), let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first else { disconnect(); return }
        guard finder.processIdentifier != finderPID else { return }
        disconnect()
        finderPID = finder.processIdentifier
        let app = AXUIElementCreateApplication(finderPID)
        AXUIElementSetMessagingTimeout(app, 0.15)
        application = app
        var newObserver: AXObserver?
        let callback: AXObserverCallback = { _, element, name, context in
            guard let context else { return }
            let monitor = Unmanaged<FinderMonitor>.fromOpaque(context).takeUnretainedValue()
            guard monitor.finderIsActive else { return }
            let notification = name as String
            if notification == kAXMovedNotification || notification == kAXResizedNotification {
                if let snapshot = monitor.snapshot, CFEqual(element,snapshot.window) { monitor.startMovementTracking() }
            } else { monitor.schedule(after:0.04) }
        }
        guard AXObserverCreate(finderPID, callback, &newObserver) == .success, let obs = newObserver else { return }
        observer = obs
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .commonModes)
        for notification in [kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification, kAXApplicationActivatedNotification, kAXApplicationDeactivatedNotification] { observe(app, notification) }
        watchWindows()
    }
    private func observe(_ element: AXUIElement, _ notification: String) {
        if let observer { AXObserverAddNotification(observer, element, notification as CFString, Unmanaged.passUnretained(self).toOpaque()) }
    }
    private func watchWindows() {
        guard let application else { return }
        let windows = axElements(application, kAXWindowsAttribute).filter { axValue($0,kAXSubroleAttribute) as? String == kAXStandardWindowSubrole }
        // AX registrations for destroyed elements are discarded by the server.
        watched.removeAll { old in !windows.contains { CFEqual(old, $0) } }
        for window in windows where !watched.contains(where: { CFEqual($0, window) }) {
            watched.append(window)
            for n in [kAXMovedNotification, kAXResizedNotification, kAXTitleChangedNotification, kAXUIElementDestroyedNotification, kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification, kAXLayoutChangedNotification] { observe(window, n) }
        }
    }
    func startMovementTracking() {
        guard let snapshot, !paused else { return }
        movementDeadline = Date().addingTimeInterval(0.2)
        guard movementSeed == nil else { return }
        movementSeed = snapshot; revision += 1; pending?.cancel()
        onGeometry?(snapshot)
        if #available(macOS 14.0, *), let screen = NSScreen.screens.first(where: { $0.frame.intersects(appKitFrame(snapshot.frame)) }) {
            // The window display link automatically follows display changes during
            // a drag. Match ProMotion/high-refresh displays instead of capping at 60.
            let link = movementWindow?.displayLink(target:self,selector:#selector(trackMovement)) ?? screen.displayLink(target:self,selector:#selector(trackMovement))
            let rate = Float(NSScreen.screens.map(\.maximumFramesPerSecond).max() ?? 60)
            link.preferredFrameRateRange = CAFrameRateRange(minimum:30,maximum:rate,preferred:rate)
            link.add(to:.main,forMode:.common); movementLink = link
        } else {
            let timer = Timer(timeInterval:1.0/60,repeats:true) { [weak self] _ in self?.trackMovement() }
            RunLoop.main.add(timer,forMode:.common); movementTimer = timer
        }
    }
    func stopMovementTracking() {
        if #available(macOS 14.0,*), let link = movementLink as? CADisplayLink { link.invalidate() }
        movementLink = nil; movementTimer?.invalidate(); movementTimer = nil; movementSeed = nil
    }
    @objc private func trackMovement() {
        guard let seed = movementSeed else { return }
        guard !paused, NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else { stopMovementTracking(); hide(); return }
        if NSEvent.pressedMouseButtons & 1 == 0 && Date() > movementDeadline { stopMovementTracking(); schedule(after:0.025); return }
        let infos = CGWindowListCopyWindowInfo([.optionIncludingWindow],CGWindowID(seed.windowID)) as? [[String:Any]] ?? []
        guard let info = infos.first,info[kCGWindowIsOnscreen as String] as? Bool == true,
              let bounds = info[kCGWindowBounds as String] as? [String:Any],let frame = CGRect(dictionaryRepresentation:bounds as CFDictionary) else { stopMovementTracking(); hide(); return }
        var anchor = seed.anchor
        anchor.origin.x += frame.minX-seed.frame.minX
        anchor.origin.y += frame.minY-seed.frame.minY
        if seed.embedded {
            anchor.origin.y += frame.height-seed.frame.height
            anchor.size.width = max(100,seed.anchor.width+frame.width-seed.frame.width)
        } else {
            anchor.origin.x += (frame.width-seed.frame.width)/2
            if seed.anchor.minY >= seed.frame.maxY { anchor.origin.y += frame.height-seed.frame.height }
        }
        let next = FinderSnapshot(window:seed.window,windowID:seed.windowID,frame:frame,url:seed.url,anchor:anchor,embedded:seed.embedded,virtualTitle:seed.virtualTitle)
        snapshot = next; onGeometry?(next)
    }
    func schedule(after delay: Double = 0.025) {
        guard finderIsActive, movementSeed == nil else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh() }
        pending = work; DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
    func hide() { stopMovementTracking(); revision += 1; snapshot = nil; onChange?(nil) }
    func refresh() {
        guard movementSeed == nil else { return }
        guard !paused, finderIsActive, NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder", AXIsProcessTrusted(), let application else { hide(); return }
        guard isEditing?() != true else { return }
        watchWindows()
        guard let window = axElement(application, kAXFocusedWindowAttribute) ?? axElement(application,kAXMainWindowAttribute),
              (axValue(window, kAXSubroleAttribute) as? String) == kAXStandardWindowSubrole,
              (axValue(window, kAXMinimizedAttribute) as? Bool) != true,
              axSheets(window).isEmpty,
              let frame = axFrame(window), frame.width >= 280 else { hide(); return }
        // Public window list supplies a window number for relative ordering. No private AXWindowNumber API.
        let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let candidates = infos.filter { info in
            guard info[kCGWindowOwnerPID as String] as? Int32 == finderPID,
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  let dictionary = info[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: dictionary as CFDictionary) else { return false }
            return abs(bounds.minX-frame.minX)<2 && abs(bounds.minY-frame.minY)<2 && abs(bounds.width-frame.width)<2 && abs(bounds.height-frame.height)<2
        }.compactMap { $0[kCGWindowNumber as String] as? Int }
        guard !candidates.isEmpty else {
            hide()
            if mappingRetries < 10 { mappingRetries += 1; schedule(after:0.06) }
            return
        }
        mappingRetries = 0
        var anchor: CGRect?
        // Reuse only the native path strip's exact bounds, preserving all toolbar controls.
        if !forceShelf, let path = descendants(window, matching: { item in
            guard axValue(item, kAXRoleAttribute) as? String == kAXListRole, let f = axFrame(item) else { return false }
            return f.height >= 18 && f.height <= 36 && f.width > 180 && f.minY > frame.maxY - 70
        }) { anchor = axFrame(path)?.intersection(frame.insetBy(dx:1,dy:1)) }
        let embedded = anchor != nil
        if anchor == nil {
            // Exterior shelf; never cover file content or modify Finder preferences.
            let screen = NSScreen.screens.first { appKitFrame(frame).intersects($0.frame) }
            let visible = screen.map { CGRect(x: $0.visibleFrame.minX, y: (NSScreen.screens.first?.frame.height ?? 0) - $0.visibleFrame.maxY, width: $0.visibleFrame.width, height: $0.visibleFrame.height) }
            let width = min(frame.width - 24, 960)
            if let visible, frame.maxY + 34 <= visible.maxY {
                anchor = CGRect(x: frame.minX + (frame.width-width)/2, y: frame.maxY + 2, width: width, height: 30)
            } else if let visible, frame.minY - 34 >= visible.minY {
                anchor = CGRect(x: frame.minX + (frame.width-width)/2, y: frame.minY - 32, width: width, height: 30)
            } else if let title = axElements(window).first(where: { item in
                guard axValue(item,kAXRoleAttribute) as? String == kAXStaticTextRole,let f = axFrame(item) else { return false }
                return f.width >= 100 && f.height >= 28 && f.minY < frame.minY+58
            }), let slot = axFrame(title) {
                // Last fallback replaces only the folder title, never toolbar buttons or file content.
                anchor = CGRect(x:slot.minX+2,y:slot.midY-14,width:slot.width-4,height:28)
            } else { hide(); return } // Fail closed when there is no safe space.
        }
        revision += 1
        let currentRevision = revision, resolvedAnchor = anchor!
        FinderBridge.shared.location(windowIDs:candidates) { [weak self] result in
            guard let self, self.revision == currentRevision,
                  NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder", !self.paused else { return }
            guard case .success(let (windowID,url)) = result else {
                self.hide(); return
            }
            let next = FinderSnapshot(window:window,windowID:windowID,frame:frame,url:url ?? FileManager.default.homeDirectoryForCurrentUser,anchor:resolvedAnchor,embedded:embedded,virtualTitle:url == nil ? (axValue(window,kAXTitleAttribute) as? String ?? "Finder") : nil)
            self.snapshot = next; self.onChange?(next)
        }
    }
    private func disconnect() {
        pending?.cancel()
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        observer = nil; application = nil; watched = []; finderPID = 0; hide()
    }
    deinit { disconnect(); tokens.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0); NotificationCenter.default.removeObserver($0) } }
}

func axSheets(_ window: AXUIElement) -> [AXUIElement] { axElements(window).filter { axValue($0,kAXRoleAttribute) as? String == kAXSheetRole } }
