import AppKit
import ServiceManagement

// Maintenance commands run without creating the application or its panels.
let arguments = CommandLine.arguments
if arguments.contains("--quit-running") {
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier:"de.local.FinderPath").filter { $0.processIdentifier != getpid() }
    for app in apps { _ = app.terminate() }
    let end = Date().addingTimeInterval(3)
    while apps.contains(where:{!$0.isTerminated}), Date()<end { RunLoop.current.run(until:Date().addingTimeInterval(0.04)) }
    if apps.contains(where:{!$0.isTerminated}) { fputs("Bitte FinderPath beenden und erneut versuchen.\n",stderr);exit(1) }
    exit(0)
}
if arguments.contains("--login-status") { print(SMAppService.mainApp.status.rawValue);exit(0) }
if arguments.contains("--unregister-login") || arguments.contains("--uninstall") {
    do {
        if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval { try SMAppService.mainApp.unregister() }
        if arguments.contains("--uninstall") {
            guard Bundle.main.bundleURL.pathExtension == "app",Bundle.main.bundleIdentifier == "de.local.FinderPath" else { exit(1) }
            try FileManager.default.trashItem(at:Bundle.main.bundleURL,resultingItemURL:nil)
            if arguments.contains("--purge-settings") { UserDefaults.standard.removePersistentDomain(forName:"de.local.FinderPath") }
            print("FinderPath wurde in den Papierkorb gelegt.")
        }
        exit(0)
    } catch { fputs("\(error.localizedDescription)\n",stderr);exit(1) }
}
let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.run()
