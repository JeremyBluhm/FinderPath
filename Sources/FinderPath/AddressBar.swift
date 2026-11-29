import AppKit
import FinderPathCore

final class AddressPanel: NSPanel {
    var acceptsKeyFocus = true
    override var canBecomeKey: Bool { acceptsKeyFocus }
    override var canBecomeMain: Bool { false }
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating; isFloatingPanel = true; hidesOnDeactivate = false
        collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary, .moveToActiveSpace, .canJoinAllApplications]
        isOpaque = false; backgroundColor = .clear; hasShadow = false
        animationBehavior = .none; isMovable = false; isReleasedWhenClosed = false
        title = "Finder-Adressleiste"
        setAccessibilityLabel("Finder-Adressleiste")
        setAccessibilitySubrole(.standardWindow)
    }
}
final class CrumbButton: NSButton {
    var url: URL?
    var rightClick: ((CrumbButton) -> Void)?
    override func rightMouseDown(with event: NSEvent) { rightClick?(self) }
}
final class ClickSurface: NSView {
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    var clicked: (() -> Void)?
    override func mouseDown(with event: NSEvent) { clicked?() }
}
final class AddressBar: NSObject, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    let panel = AddressPanel()
    private let surface = ClickSurface()
    private let crumbs = NSStackView()
    private let field = NSTextField()
    private let arrow = NSButton()
    private let errorLabel = NSTextField(labelWithString: "")
    private let suggestionPanel = AddressPanel()
    private let table = NSTableView()
    private let scroll = NSScrollView()
    private let completionQueue = OperationQueue()
    private var completionGeneration = 0
    private var suggestions: [Suggestion] = []
    private var snapshot: FinderSnapshot?
    private var editing = false
    var isEditingAddress: Bool { editing }
    private var rowsSelected = false
    private var rootName = "/"
    private var currentURL: URL?
    private var virtualTitle: String?
    private var lastAnchorWidth: CGFloat = 0
    private let finderContour = CALayer()
    var navigate: ((String, FinderSnapshot) -> Void)?
    var recents: [URL] = []
    override init() {
        super.init()
        DispatchQueue.global(qos:.utility).async { [weak self] in
            let name = (try? URL(fileURLWithPath:"/",isDirectory:true).resourceValues(forKeys:[.volumeLocalizedNameKey]).volumeLocalizedName) ?? "/"
            DispatchQueue.main.async { self?.rootName = name; if self?.editing == false { self?.rebuildCrumbs() } }
        }
        completionQueue.maxConcurrentOperationCount = 1; completionQueue.qualityOfService = .userInitiated
        panel.delegate = self
        suggestionPanel.acceptsKeyFocus = false
        surface.wantsLayer = true
        panel.contentView = surface
        surface.clicked = { [weak self] in self?.beginEditing() }
        crumbs.orientation = .horizontal; crumbs.spacing = 2; crumbs.alignment = .centerY
        surface.addSubview(crumbs)
        field.isHidden = true; field.isBordered = false; field.drawsBackground = false; field.focusRingType = .none
        field.font = .systemFont(ofSize: 13); field.delegate = self
        field.lineBreakMode = .byTruncatingHead; field.usesSingleLineMode = true
        field.cell?.isScrollable = true; field.cell?.wraps = false
        field.setAccessibilityLabel("Dateipfad"); field.setAccessibilityHelp("Pfad eingeben, Enter zum Öffnen, Escape zum Abbrechen, Tab zur Vervollständigung.")
        surface.addSubview(field)
        arrow.image = NSImage(systemSymbolName: "clock.arrow.circlepath", accessibilityDescription: "Zuletzt besucht")
        arrow.bezelStyle = .recessed; arrow.isBordered = false; arrow.target = self; arrow.action = #selector(showRecent)
        surface.addSubview(arrow)
        // Let AppKit choose the text cell's actual height. A fixed 22-point frame
        // clips the field editor on newer macOS versions and smaller path strips.
        for view in [crumbs, field, arrow] { view.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            crumbs.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 9),
            crumbs.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -35),
            crumbs.centerYAnchor.constraint(equalTo: surface.centerYAnchor),
            field.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 11),
            field.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -34),
            field.centerYAnchor.constraint(equalTo: surface.centerYAnchor),
            arrow.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -5),
            arrow.centerYAnchor.constraint(equalTo: surface.centerYAnchor),
            arrow.widthAnchor.constraint(equalToConstant: 24),
            arrow.heightAnchor.constraint(equalToConstant: 24)
        ])
        errorLabel.font = .systemFont(ofSize: 11); errorLabel.textColor = .secondaryLabelColor; errorLabel.isHidden = true
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("path")); table.addTableColumn(column)
        table.headerView = nil; table.style = .plain; table.rowSizeStyle = .custom
        table.usesAutomaticRowHeights = false; table.rowHeight = 32
        table.intercellSpacing = NSSize(width: 0, height: 0)
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.dataSource = self; table.delegate = self; table.target = self; table.action = #selector(chooseSuggestion)
        table.backgroundColor = .clear; table.selectionHighlightStyle = .regular
        table.setAccessibilityLabel("Pfadvorschläge")
        scroll.documentView = table; scroll.hasVerticalScroller = false; scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false; scroll.contentInsets = .init()
        let background = NSVisualEffectView(); background.material = .popover; background.state = .active
        background.wantsLayer = true; background.layer?.cornerRadius = 9; background.layer?.masksToBounds = true
        suggestionPanel.contentView = background; background.addSubview(scroll); background.addSubview(errorLabel)
        suggestionPanel.hasShadow = true
        panel.addChildWindow(suggestionPanel, ordered: .above)
    }
    func update(_ value: FinderSnapshot?) {
        guard let value else { hide(); return }
        if let old = snapshot {
            let changed = old.dialog != nil || value.dialog != nil
                ? old.windowID != value.windowID || old.dialog?.hostPID != value.dialog?.hostPID
                : !CFEqual(old.window,value.window)
            if changed { endEditing() }
        }
        snapshot = value
        let frame = appKitFrame(value.anchor)
        if panel.frame != frame { panel.setFrame(frame, display: true); if editing { hideSuggestions() } }
        updateContour(value)
        panel.hasShadow = !value.embedded
        layout()
        if lastAnchorWidth != frame.width { lastAnchorWidth = frame.width; if !editing { rebuildCrumbs() } }
        if value.url != currentURL || value.virtualTitle != virtualTitle {
            currentURL = value.url; virtualTitle = value.virtualTitle
            if !editing { rebuildCrumbs() }
        }
        if !panel.isVisible { panel.orderFront(nil) }
    }
    func updateGeometry(_ value: FinderSnapshot) {
        snapshot = value
        let frame = appKitFrame(value.anchor), old = panel.frame
        if old != frame {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            panel.setFrame(frame,display:false)
            if old.size != frame.size { layout(); updateContour(value) }
            CATransaction.commit()
        }
        // A Finder-scoped panel level remains above native file-click raises; no ordering race.
        // No AX calls, file metadata, Apple Events, menus or breadcrumb reconstruction while dragging.
    }
    private func updateContour(_ value: FinderSnapshot) {
        guard value.embedded else {
            surface.layer?.mask = nil; surface.layer?.cornerRadius = 9; return
        }
        surface.layer?.cornerRadius = 0
        let window = appKitFrame(value.frame), bar = appKitFrame(value.anchor)
        finderContour.backgroundColor = NSColor.black.cgColor
        finderContour.frame = window.offsetBy(dx:-bar.minX,dy:-bar.minY)
        finderContour.cornerRadius = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26 ? 26 : 10
        finderContour.cornerCurve = .continuous
        surface.layer?.mask = finderContour
    }
    private func layout() {
        surface.layoutSubtreeIfNeeded()
    }
    private func rebuildCrumbs() {
        for view in crumbs.arrangedSubviews { crumbs.removeArrangedSubview(view); view.removeFromSuperview() }
        if let virtualTitle {
            let label = NSTextField(labelWithString:snapshot?.dialog != nil ? virtualTitle : virtualTitle+"  ·  Pfad eingeben")
            label.font = .systemFont(ofSize:12); label.textColor = .secondaryLabelColor
            crumbs.addArrangedSubview(label); return
        }
        guard let url = currentURL else { return }
        var urls = Paths.breadcrumbs(url)
        let available = max(60, panel.frame.width-65)
        func label(_ u: URL) -> String { u.path == "/" ? rootName : u.lastPathComponent }
        func width(_ u: URL) -> CGFloat { min(210, (label(u) as NSString).size(withAttributes: [.font:NSFont.systemFont(ofSize:12)]).width+26) }
        var elided = false
        while urls.count > 2 && urls.reduce(CGFloat(0), { $0 + width($1) }) > available { urls.remove(at: 1); elided = true }
        for (index, url) in urls.enumerated() {
            if index > 0 {
                let symbol = NSTextField(labelWithString: index == 1 && elided ? "… ›" : "›")
                symbol.textColor = .tertiaryLabelColor; symbol.font = .systemFont(ofSize:12)
                crumbs.addArrangedSubview(symbol)
            }
            let button = CrumbButton(title: label(url), target: self, action: #selector(crumbClicked(_:)))
            button.url = url; button.isBordered = false; button.bezelStyle = .recessed
            button.font = .systemFont(ofSize:12, weight: index == urls.count-1 ? .medium : .regular)
            button.lineBreakMode = .byTruncatingMiddle; button.toolTip = url.path
            button.setAccessibilityLabel(url.path)
            if index == 0 { button.image = NSImage(systemSymbolName: "internaldrive", accessibilityDescription: nil); button.imagePosition = .imageLeading }
            button.rightClick = { [weak self] in self?.showContext($0) }
            crumbs.addArrangedSubview(button)
            button.widthAnchor.constraint(lessThanOrEqualToConstant: min(210,available/CGFloat(min(2,urls.count)))).isActive = true
        }
    }
    func beginEditing() {
        guard let snapshot else { return }
        if snapshot.dialog != nil && !snapshot.isTargetActive { return }
        suggestions = []; table.reloadData(); hideSuggestions()
        editing = true; crumbs.isHidden = true; field.isHidden = false; field.stringValue = snapshot.virtualTitle == nil ? snapshot.url.path : ""
        field.placeholderString = "Pfad eingeben …"
        panel.orderFront(nil)
        panel.makeKey(); panel.makeFirstResponder(field); field.selectText(nil)
        DispatchQueue.main.async { [weak self] in
            guard let self,self.editing,self.panel.isKeyWindow else { return }
            self.field.selectText(nil)
        }
    }
    func endEditing() {
        let hadKeyFocus = panel.isKeyWindow
        editing = false; completionGeneration += 1; completionQueue.cancelAllOperations()
        field.isHidden = true; crumbs.isHidden = false; suggestions = []; table.reloadData(); hideSuggestions()
        if hadKeyFocus {
            panel.makeFirstResponder(nil); panel.resignKey()
            if snapshot?.dialog != nil { panel.orderOut(nil) }
            if let target = snapshot?.dialog,
               NSWorkspace.shared.frontmostApplication?.processIdentifier == target.hostPID,
               let host = NSRunningApplication(processIdentifier:target.hostPID) {
                if #available(macOS 14.0,*) { NSApp.yieldActivation(to:host); _ = host.activate(from:.current,options:[]) }
                else { _ = host.activate(options:[]) }
            }
            // AppKit returns key focus to Finder. Raising a saved AX object here
            // can switch tabs/windows if Finder replaced that object meanwhile.
        }
        rebuildCrumbs()
    }
    func hide() { endEditing(); panel.orderOut(nil); snapshot = nil }
    func windowDidResignKey(_ notification: Notification) { if editing { endEditing() } }
    func showError(_ message: String) {
        guard let snapshot, snapshot.isTargetActive, panel.isVisible || snapshot.dialog != nil else { return }
        if !editing { beginEditing() }
        suggestions = []; table.reloadData(); scroll.isHidden = true; errorLabel.isHidden = false
        errorLabel.stringValue = message; errorLabel.toolTip = message
        showPopup(height: 40); errorLabel.frame = NSRect(x:12,y:10,width:suggestionPanel.frame.width-24,height:20)
        NSAccessibility.post(element: field, notification: .announcementRequested, userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }
    func controlTextDidChange(_ notification: Notification) { rowsSelected = false; complete() }
    private func complete() {
        completionGeneration += 1; let generation = completionGeneration
        completionQueue.cancelAllOperations()
        guard let snapshot else { return }
        let input = field.stringValue, base = snapshot.url
        suggestions = []; table.reloadData(); rowsSelected = false; hideSuggestions()
        // Never autocomplete remote volumes. getmntinfo(MNT_NOWAIT) reads cached mount metadata.
        guard localForCompletion(input, base: base) else { return }
        let operation = BlockOperation()
        operation.addExecutionBlock { [weak self, weak operation] in
            let values = Completion.suggestions(input, base: base, cancelled: { operation?.isCancelled ?? true })
            DispatchQueue.main.async {
                guard let self, self.editing, self.completionGeneration == generation else { return }
                self.suggestions = values; self.table.reloadData(); self.table.deselectAll(nil)
                if !values.isEmpty { self.scroll.isHidden = false; self.errorLabel.isHidden = true; self.showPopup(height: CGFloat(values.count)*self.table.rowHeight+8) }
            }
        }
        completionQueue.addOperation(operation)
    }
    private func showPopup(height: CGFloat) {
        let width = max(280,panel.frame.width)
        var frame = NSRect(x: panel.frame.minX, y: panel.frame.minY-height-3, width: width, height: height)
        if let screen = NSScreen.screens.first(where: {$0.frame.intersects(panel.frame)}), frame.minY < screen.visibleFrame.minY { frame.origin.y = panel.frame.maxY+3 }
        suggestionPanel.setFrame(frame, display: true); scroll.frame = NSRect(x:4,y:4,width:width-8,height:height-8)
        suggestionPanel.order(.above, relativeTo: panel.windowNumber)
    }
    private func hideSuggestions() { suggestionPanel.orderOut(nil) }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        switch NSStringFromSelector(command) {
        case "cancelOperation:": endEditing(); return true
        case "insertNewline:":
            if rowsSelected && table.selectedRow >= 0 { acceptSuggestion(navigateNow: true) }
            else { submit(field.stringValue) }; return true
        case "insertTab:":
            if !suggestions.isEmpty { if table.selectedRow < 0 { table.selectRowIndexes(IndexSet(integer:0), byExtendingSelection:false) }; acceptSuggestion(navigateNow:false) }
            else { complete() }; return true
        case "moveDown:", "moveUp:":
            guard !suggestions.isEmpty else { return true }
            let delta = NSStringFromSelector(command) == "moveDown:" ? 1 : -1
            let row = max(0,min(suggestions.count-1,table.selectedRow+delta))
            table.selectRowIndexes(IndexSet(integer:row), byExtendingSelection:false); table.scrollRowToVisible(row); rowsSelected = true; return true
        default: return false
        }
    }
    private func submit(_ text: String) {
        guard let snapshot else { return }
        endEditing(); navigate?(text,snapshot)
    }
    @objc private func chooseSuggestion() { acceptSuggestion(navigateNow:false) }
    private func acceptSuggestion(navigateNow: Bool) {
        let index = table.selectedRow
        guard suggestions.indices.contains(index) else { return }
        let item = suggestions[index]; field.stringValue = item.insertion
        field.currentEditor()?.moveToEndOfDocument(nil)
        rowsSelected = false
        if navigateNow { submit(item.url.path) } else { complete() }
    }
    func numberOfRows(in tableView: NSTableView) -> Int { suggestions.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard suggestions.indices.contains(row) else { return nil }
        let item = suggestions[row]
        let cell = NSTableCellView()
        let icon = NSImageView()
        // System symbol lookup is bounded; do not ask Workspace for remote file icons.
        icon.image = NSImage(systemSymbolName:item.directory ? "folder.fill" : "doc", accessibilityDescription:nil)
        icon.contentTintColor = item.directory ? .systemBlue : .secondaryLabelColor
        let text = NSTextField(labelWithString:item.url.lastPathComponent+(item.directory ? "/" : ""))
        text.font = .systemFont(ofSize:13); text.lineBreakMode = .byTruncatingMiddle
        cell.addSubview(icon); cell.addSubview(text); cell.textField = text; cell.imageView = icon
        icon.translatesAutoresizingMaskIntoConstraints = false; text.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 9),
            icon.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 16), icon.heightAnchor.constraint(equalToConstant: 16),
            text.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            text.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -10),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }
    @objc private func crumbClicked(_ sender: CrumbButton) { if let url = sender.url { submit(url.path) } }
    private func showContext(_ sender: CrumbButton) {
        guard let url = sender.url else { return }
        let menu = NSMenu()
        let copy = menu.addItem(withTitle:"Pfad kopieren",action:#selector(copyContext(_:)),keyEquivalent:""); copy.target = self; copy.representedObject = url
        let terminal = menu.addItem(withTitle:"Im Terminal öffnen",action:#selector(terminalContext(_:)),keyEquivalent:""); terminal.target = self; terminal.representedObject = url
        menu.addItem(.separator())
        let loading = menu.addItem(withTitle:"Unterordner werden geladen …",action:nil,keyEquivalent:""); loading.isEnabled = false
        // Fetch before displaying, but do not block the main thread on filesystem metadata.
        completionQueue.addOperation { [weak self, weak menu] in
            let values = localForCompletion(url.path+"/",base:url) ? Completion.suggestions(url.path+"/", base:url,limit:30).filter(\.directory) : []
            DispatchQueue.main.async {
                guard let self, let menu else { return }
                menu.removeItem(loading)
                if values.isEmpty { let item = menu.addItem(withTitle:"Keine lokalen Unterordner",action:nil,keyEquivalent:""); item.isEnabled = false }
                for value in values { let item = menu.addItem(withTitle:value.url.lastPathComponent,action:#selector(self.goContext(_:)),keyEquivalent:""); item.target = self; item.representedObject = value.url }
            }
        }
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:sender.bounds.maxY),in:sender)
    }
    @objc private func copyContext(_ item:NSMenuItem) { if let url = item.representedObject as? URL { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(url.path,forType:.string) } }
    @objc private func terminalContext(_ item:NSMenuItem) {
        guard let url = item.representedObject as? URL, let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.Terminal") else { return }
        NSWorkspace.shared.open([url], withApplicationAt:terminal, configuration:NSWorkspace.OpenConfiguration())
    }
    @objc private func goContext(_ item:NSMenuItem) { if let url = item.representedObject as? URL { submit(url.path) } }
    @objc private func showRecent() {
        let menu = NSMenu()
        if virtualTitle == nil,let url = currentURL { let item = menu.addItem(withTitle:"Aktuellen Pfad kopieren",action:#selector(copyContext(_:)),keyEquivalent:""); item.target = self; item.representedObject = url }
        menu.addItem(.separator())
        for url in recents { let item = menu.addItem(withTitle:url.path,action:#selector(goContext(_:)),keyEquivalent:""); item.target = self; item.representedObject = url }
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:arrow.bounds.maxY),in:arrow)
    }
}
func localForCompletion(_ input: String, base: URL) -> Bool {
    guard case .local(let url)? = try? Paths.parse(input,relativeTo:base) else { return false }
    var mounts: UnsafeMutablePointer<statfs>?
    let count = getmntinfo(&mounts, MNT_NOWAIT)
    guard count > 0, let mounts else { return false }
    var bestLength = -1, local = false
    for index in 0..<Int(count) {
        var mount = mounts[index]
        let path = withUnsafePointer(to:&mount.f_mntonname) { pointer in pointer.withMemoryRebound(to:CChar.self,capacity:Int(MAXPATHLEN)) { String(cString:$0) } }
        if (url.path == path || url.path.hasPrefix(path == "/" ? "/" : path+"/")), path.count > bestLength {
            bestLength = path.count; local = (mount.f_flags & UInt32(MNT_LOCAL)) != 0
        }
    }
    return local
}
