import AppKit
import ApplicationServices
import Carbon
import ServiceManagement
import os

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let monitor = FinderMonitor()
    let dialogs = FileDialogMonitor()
    let bar = AddressBar()
    lazy var navigator = Navigator(monitor: monitor,dialogs:dialogs)
    private var status: NSStatusItem!
    private var settings: NSWindow?
    private var permissionLabel: NSTextField?
    private var shortcutRef: EventHotKeyRef?
    private var hotKeyHandler: EventHandlerRef?
    private var permissionTimer: Timer?
    private var lastURL: URL?
    private var clicksMonitor: Any?
    private var finderKeysMonitor: Any?
    private var recents: [URL] = []
    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults:["showMenuBar":true])
        NSApp.setActivationPolicy(.accessory)
        buildMainMenu()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName:"point.topleft.down.to.point.bottomright.curvepath",accessibilityDescription:"FinderPath")
        status.isVisible = UserDefaults.standard.bool(forKey:"showMenuBar")
        status.button?.toolTip = "FinderPath · Finder und Dateiauswahl"
        rebuildMenu()
        recents = (UserDefaults.standard.stringArray(forKey:"recentPaths") ?? []).compactMap { URL(fileURLWithPath:$0,isDirectory:true) }
        monitor.forceShelf = UserDefaults.standard.bool(forKey:"forceShelf")
        monitor.isEditing = { [weak self] in self?.bar.isEditingAddress == true }
        monitor.movementWindow = bar.panel
        monitor.onGeometry = { [weak self] value in self?.bar.updateGeometry(value) }
        dialogs.onChange = { [weak self] _ in self?.updateBar() }
        // History stores only Finder locations, never a fabricated chooser path.
        let recordLocation: (FinderSnapshot?) -> Void = { [weak self] snapshot in
            guard let self else { return }
            if let url = snapshot?.url, snapshot?.virtualTitle == nil, self.lastURL != url {
                self.lastURL = url
                if !UserDefaults.standard.bool(forKey:"disableHistory") {
                    self.recents.removeAll { $0 == url }; self.recents.insert(url,at:0); self.recents = Array(self.recents.prefix(15))
                    UserDefaults.standard.set(self.recents.map(\.path),forKey:"recentPaths")
                }
                self.bar.recents = self.recents
            }
        }
        monitor.onChange = { [weak self] snapshot in recordLocation(snapshot); self?.updateBar() }
        bar.navigate = { [weak self] input,target in
            self?.navigator.navigate(input,target:target) { result in
                if case .failure(let error) = result { self?.bar.showError(error.localizedDescription) }
            }
        }
        let callback: EventHandlerUPP = { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            let app = Unmanaged<AppDelegate>.fromOpaque(context).takeUnretainedValue()
            app.bar.beginEditing(); return noErr
        }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(),callback,1,&eventType,Unmanaged.passUnretained(self).toOpaque(),&hotKeyHandler)
        // Observe clicks only to resync after Finder tab/view changes; no timer in normal operation.
        clicksMonitor = NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.leftMouseUp]) { [weak self] event in
            guard let self else { return }
            self.dialogs.schedule(after:0.04)
            guard self.monitor.finderIsActive else { return }
            if event.type == .leftMouseDown, let snapshot = self.monitor.snapshot {
                let frame = appKitFrame(snapshot.frame), point = NSEvent.mouseLocation
                let title = NSRect(x:frame.minX,y:frame.maxY-90,width:frame.width,height:90)
                let interior = frame.insetBy(dx:8,dy:8)
                if title.contains(point) || (frame.contains(point) && !interior.contains(point)) { self.monitor.startMovementTracking() }
            } else if event.type == .leftMouseUp { self.monitor.stopMovementTracking(); self.monitor.schedule(after:0.025) }
            else { self.monitor.schedule(after:0.04) }
        }
        FinderBridge.shared.onPermissionNeeded = { [weak self] in
            guard let self else { return }
            self.showSettings(nil)
            self.permissionLabel?.stringValue = "Automation → Finder muss ebenfalls erlaubt werden."
            self.rebuildMenu()
        }
        monitor.start()
        dialogs.start()
        if !AXIsProcessTrusted() { showSettings(nil); watchPermission() }
        if CommandLine.arguments.contains("--request-automation") { requestAutomation() }
        if CommandLine.arguments.contains("--settings") { showSettings(nil) }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows:Bool) -> Bool { showSettings(nil); return true }
    private func updateBar() {
        let snapshot = dialogs.snapshot ?? monitor.snapshot
        bar.update(snapshot?.isTargetActive == true ? snapshot : nil)
        setShortcutEnabled(snapshot?.isTargetActive == true)
    }
    private func buildMainMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem(); menu.addItem(appItem)
        let appMenu = NSMenu(); appItem.submenu = appMenu
        appMenu.addItem(withTitle:"FinderPath beenden",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let editItem = NSMenuItem(); menu.addItem(editItem); let edit = NSMenu(title:"Bearbeiten"); editItem.submenu = edit
        for (title,action,key) in [("Ausschneiden","cut:","x"),("Kopieren","copy:","c"),("Einsetzen","paste:","v"),("Alles auswählen","selectAll:","a"),("Widerrufen","undo:","z")] { edit.addItem(withTitle:title,action:NSSelectorFromString(action),keyEquivalent:key) }
        NSApp.mainMenu = menu
    }
    private func rebuildMenu() {
        let menu = NSMenu()
        let label = menu.addItem(withTitle:"FinderPath",action:nil,keyEquivalent:""); label.isEnabled = false
        let state = menu.addItem(withTitle:AXIsProcessTrusted() ? "Bedienungshilfen: erlaubt" : "Bedienungshilfen: Freigabe nötig",action:nil,keyEquivalent:""); state.isEnabled = false; state.tag = 1001
        menu.addItem(.separator())
        let pause = menu.addItem(withTitle:monitor.paused ? "Fortsetzen" : "Pausieren",action:#selector(togglePause),keyEquivalent:""); pause.target = self
        let settingsItem = menu.addItem(withTitle:"Einstellungen …",action:#selector(showSettings(_:)),keyEquivalent:","); settingsItem.target = self
        let clear = menu.addItem(withTitle:"Verlauf löschen",action:#selector(clearHistory),keyEquivalent:""); clear.target = self
        let uninstall = menu.addItem(withTitle:"Deinstallieren …",action:#selector(uninstallApp),keyEquivalent:""); uninstall.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle:"FinderPath beenden",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        menu.delegate = self
        status?.menu = menu
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        let trusted = AXIsProcessTrusted()
        menu.item(withTag:1001)?.title = trusted ? "Bedienungshilfen: erlaubt" : "Bedienungshilfen: Freigabe nötig"
        if !trusted { permissionLabel?.stringValue = "Bedienungshilfen müssen erneut freigegeben werden." }
    }
    private func setShortcutEnabled(_ enabled: Bool) {
        if enabled && finderKeysMonitor == nil {
            finderKeysMonitor = NSEvent.addGlobalMonitorForEvents(matching:.keyUp) { [weak self] _ in
                guard let self else { return }
                self.monitor.schedule(after:0.04)
                self.dialogs.schedule(after:0.04)
            }
        } else if !enabled,let finderKeysMonitor {
            NSEvent.removeMonitor(finderKeysMonitor); self.finderKeysMonitor = nil
        }
        guard enabled != (shortcutRef != nil) else { return }
        if enabled {
            let id = EventHotKeyID(signature: OSType(0x46505448),id:1)
            let shifted = UserDefaults.standard.bool(forKey:"shiftShortcut")
            let result = RegisterEventHotKey(UInt32(kVK_ANSI_L),UInt32(cmdKey | (shifted ? shiftKey : 0)),id,GetApplicationEventTarget(),0,&shortcutRef)
            if result != noErr { Logger(subsystem:"de.local.FinderPath",category:"focus").error("Hotkey registration failed: \(result)") }
        } else if let ref = shortcutRef { UnregisterEventHotKey(ref); shortcutRef = nil }
    }
    private func watchPermission() {
        permissionTimer?.invalidate()
        // Only during onboarding; invalidated immediately after consent.
        permissionTimer = Timer.scheduledTimer(withTimeInterval:1,repeats:true) { [weak self] timer in
            guard AXIsProcessTrusted() else { return }
            timer.invalidate(); self?.permissionTimer = nil
            self?.permissionLabel?.stringValue = "✓ Zugriff erlaubt. Öffne ein Finder-Fenster."
            self?.monitor.start(); self?.dialogs.start(); self?.rebuildMenu()
        }
        permissionTimer?.tolerance = 0.3
    }
    @objc private func showSettings(_ sender: Any?) {
        if let settings { settings.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true); return }
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:490,height:580),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        window.title = "FinderPath"; window.isReleasedWhenClosed = false; window.center()
        let root = NSView(); window.contentView = root
        let stack = NSStackView(); stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false; root.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo:root.leadingAnchor,constant:28),stack.trailingAnchor.constraint(equalTo:root.trailingAnchor,constant:-28),stack.topAnchor.constraint(equalTo:root.topAnchor,constant:26)])
        let title = NSTextField(labelWithString:"Ein direkter Weg im Finder."); title.font = .systemFont(ofSize:23,weight:.semibold); stack.addArrangedSubview(title)
        let detail = NSTextField(wrappingLabelWithString:"Pfad anklicken, einfügen und mit Enter öffnen. Mit ⌘L direkt zur Adressleiste wechseln.")
        detail.font = .systemFont(ofSize:13); detail.textColor = .secondaryLabelColor; stack.addArrangedSubview(detail)
        let description = NSTextField(wrappingLabelWithString:"FinderPath benötigt Bedienungshilfen, um Finder-Fenstern und nativen Dateiauswahldialogen zu folgen und dort die Pfadnavigation auszuführen. Zusätzlich benötigt die App Automation für Finder, um dessen aktuellen Ordner eindeutig zu lesen und im bestehenden Fenster zu navigieren. Dateien werden nicht verändert. Die App arbeitet lokal, ohne Telemetrie.")
        description.font = .systemFont(ofSize:12); stack.addArrangedSubview(description)
        let label = NSTextField(labelWithString:AXIsProcessTrusted() ? "✓ Zugriff erlaubt" : "Zugriff noch nicht erlaubt"); label.font = .systemFont(ofSize:12); permissionLabel = label; stack.addArrangedSubview(label)
        let button = NSButton(title:"Bedienungshilfen freigeben …",target:self,action:#selector(requestPermission)); button.bezelStyle = .rounded; stack.addArrangedSubview(button)
        let automation = NSButton(title:"Finder-Zugriff erlauben …",target:self,action:#selector(requestAutomation)); automation.bezelStyle = .rounded; stack.addArrangedSubview(automation)
        for (title,key,action) in [("Symbol in der Menüleiste anzeigen","showMenuBar",#selector(toggleMenuBar(_:))),("Bei der Anmeldung starten","login",#selector(toggleLogin(_:))),("Leiste außen am Fensterrand anzeigen","forceShelf",#selector(toggleShelf(_:))),("⌘⇧L statt ⌘L verwenden","shiftShortcut",#selector(toggleShortcut(_:))),("Verlauf nicht speichern","disableHistory",#selector(toggleHistory(_:)))] {
            let box = NSButton(checkboxWithTitle:title,target:self,action:action)
            box.identifier = NSUserInterfaceItemIdentifier(key)
            box.state = (key == "login" ? SMAppService.mainApp.status == .enabled : UserDefaults.standard.bool(forKey:key)) ? .on : .off
            stack.addArrangedSubview(box)
        }
        let footer = NSTextField(labelWithString:"Ohne Dock-Symbol · Keine Dienste · Keine Abonnements"); footer.font = .systemFont(ofSize:11); footer.textColor = .tertiaryLabelColor; stack.addArrangedSubview(footer)
        settings = window; window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true)
    }
    @objc private func requestPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        watchPermission()
    }
    @objc private func requestAutomation() {
        FinderBridge.shared.requestPermission { [weak self] allowed in
            self?.permissionLabel?.stringValue = allowed ? "✓ Finder-Zugriff erlaubt" : "Bitte Automation → Finder in den Systemeinstellungen erlauben."
            self?.monitor.refresh()
        }
    }
    @objc private func togglePause() { monitor.paused.toggle(); dialogs.paused = monitor.paused; rebuildMenu() }
    @objc private func toggleMenuBar(_ sender:NSButton) { UserDefaults.standard.set(sender.state == .on,forKey:"showMenuBar"); status.isVisible = sender.state == .on }
    @objc private func toggleShelf(_ sender:NSButton) { UserDefaults.standard.set(sender.state == .on,forKey:"forceShelf"); monitor.forceShelf = sender.state == .on; monitor.refresh() }
    @objc private func toggleShortcut(_ sender:NSButton) { UserDefaults.standard.set(sender.state == .on,forKey:"shiftShortcut"); setShortcutEnabled(false); updateBar() }
    @objc private func toggleHistory(_ sender:NSButton) { UserDefaults.standard.set(sender.state == .on,forKey:"disableHistory"); if sender.state == .on { clearHistory() } }
    @objc private func clearHistory() { recents = []; bar.recents = []; UserDefaults.standard.removeObject(forKey:"recentPaths") }
    @objc private func toggleLogin(_ sender:NSButton) {
        do { if sender.state == .on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { sender.state = .off; let alert = NSAlert(error:error); alert.runModal() }
    }
    @objc private func uninstallApp() {
        let alert = NSAlert(); alert.messageText = "FinderPath entfernen?"; alert.informativeText = "Das Anmeldeobjekt wird abgemeldet und FinderPath in den Papierkorb gelegt. Deine Dateien und Finder-Einstellungen bleiben erhalten."
        alert.addButton(withTitle:"In den Papierkorb"); alert.addButton(withTitle:"Abbrechen")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval { try SMAppService.mainApp.unregister() }
            try FileManager.default.trashItem(at:Bundle.main.bundleURL,resultingItemURL:nil)
            NSApp.terminate(nil)
        } catch { NSAlert(error:error).runModal() }
    }
    func applicationWillTerminate(_ notification:Notification) {
        permissionTimer?.invalidate(); setShortcutEnabled(false)
        if let hotKeyHandler { RemoveEventHandler(hotKeyHandler) }
        if let clicksMonitor { NSEvent.removeMonitor(clicksMonitor) }
        monitor.paused = true
        dialogs.paused = true
    }
}
