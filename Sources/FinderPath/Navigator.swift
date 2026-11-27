import AppKit
import ApplicationServices
import FinderPathCore

final class Navigator {
    private var busy = false
    private var generation = 0
    private let validationQueue = OperationQueue()
    var monitor:FinderMonitor
    init(monitor:FinderMonitor) {
        self.monitor = monitor
        validationQueue.maxConcurrentOperationCount = 1; validationQueue.qualityOfService = .userInitiated
    }
    func navigate(_ input:String,target:FinderSnapshot,completion:@escaping (Result<URL?,Error>) -> Void) {
        guard !busy else { return }
        busy = true; generation += 1
        let token = generation
        validationQueue.addOperation {
            let parsed = Result { () -> (Destination,URL?,URL?) in
                let destination = try Paths.parse(input,relativeTo:target.url)
                if case .local(let url) = destination {
                    let value = try Paths.validate(url)
                    return (destination,value.folder,value.file)
                }
                return (destination,nil,nil)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self,self.generation == token else { return }
                switch parsed {
                case .failure(let error): self.busy = false; completion(.failure(error))
                case .success(let (destination,folder,file)):
                    guard let finder = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first,
                          NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else {
                        self.busy = false; completion(.failure(NavigationError.changed)); return
                    }
                    let app = AXUIElementCreateApplication(finder.processIdentifier)
                    // Finder can replace an AX window object after a tab/focus
                    // transition. Validate the stable Finder window ID in the
                    // Apple Event queue immediately before changing its target.
                    guard let focused = axElement(app,kAXFocusedWindowAttribute),axSheets(focused).isEmpty else {
                        self.busy = false; completion(.failure(NavigationError.changed)); return
                    }
                    if case .server(let url) = destination {
                        NSWorkspace.shared.open(url); self.busy = false; completion(.success(nil)); return
                    }
                    FinderBridge.shared.navigate(windowID:target.windowID,folder:folder!,file:file) { result in
                        guard self.generation == token else { return }
                        self.busy = false; self.monitor.schedule()
                        completion(result.map { folder })
                    }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+6) { [weak self] in
            guard let self,self.busy,self.generation == token else { return }
            self.generation += 1; self.busy = false; self.validationQueue.cancelAllOperations()
            completion(.failure(NavigationError.timeout))
        }
    }
}
enum NavigationError:LocalizedError {
    case changed, timeout
    var errorDescription:String? {
        switch self {
        case .changed:return "Das Finder-Fenster hat gewechselt. Bitte erneut versuchen."
        case .timeout:return "Der Datenträger antwortet nicht. Bitte die Verbindung prüfen."
        }
    }
}
