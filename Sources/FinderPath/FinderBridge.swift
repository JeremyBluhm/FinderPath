import AppKit
import Carbon

// Typed Apple Events from Finder.sdef. No AppleScript interpolation or shell.
func fourCC(_ text:String) -> OSType { text.utf8.reduce(0) { ($0 << 8) | OSType($1) } }
struct FinderEventError: LocalizedError {
    let code:Int
    var errorDescription:String? {
        if code == -1743 || code == -1744 { return "Bitte FinderPath unter Datenschutz & Sicherheit → Automation den Zugriff auf Finder erlauben." }
        if code == -1712 { return "Finder antwortet gerade nicht. Bitte erneut versuchen." }
        return "Finder konnte die Anfrage nicht ausführen (\(code))."
    }
}
final class FinderBridge {
    static let shared = FinderBridge()
    private let queue = DispatchQueue(label:"de.local.FinderPath.apple-events",qos:.userInitiated)
    var onPermissionNeeded:(() -> Void)?
    private var denied = false
    private func object(_ objectClass:String,form:OSType,key:NSAppleEventDescriptor,container:NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode:fourCC(objectClass)),forKeyword:AEKeyword(keyAEDesiredClass))
        record.setDescriptor(NSAppleEventDescriptor(enumCode:form),forKeyword:AEKeyword(keyAEKeyForm))
        record.setDescriptor(key,forKeyword:AEKeyword(keyAEKeyData))
        record.setDescriptor(container,forKeyword:AEKeyword(keyAEContainer))
        return record.coerce(toDescriptorType:DescType(typeObjectSpecifier))!
    }
    private func window(_ id:Int) -> NSAppleEventDescriptor { object("brow",form:OSType(formUniqueID),key:NSAppleEventDescriptor(int32:Int32(id))) }
    private func property(_ code:String,of container:NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor { object("prop",form:OSType(formPropertyID),key:NSAppleEventDescriptor(typeCode:fourCC(code)),container:container) }
    private func send(_ id:OSType,direct:NSAppleEventDescriptor,value:NSAppleEventDescriptor? = nil) throws -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(eventClass:OSType(kAECoreSuite),eventID:id,targetDescriptor:NSAppleEventDescriptor(bundleIdentifier:"com.apple.finder"),returnID:AEReturnID(kAutoGenerateReturnID),transactionID:AETransactionID(kAnyTransactionID))
        event.setParam(direct,forKeyword:AEKeyword(keyDirectObject))
        if let value { event.setParam(value,forKeyword:AEKeyword(keyAEData)) }
        do {
            let reply = try event.sendEvent(options:[.waitForReply,.neverInteract],timeout:1.2)
            if let error = reply.paramDescriptor(forKeyword:AEKeyword(keyErrorNumber)),error.int32Value != 0 { throw FinderEventError(code:Int(error.int32Value)) }
            return reply.paramDescriptor(forKeyword:AEKeyword(keyDirectObject)) ?? .null()
        } catch {
            let code = (error as? FinderEventError)?.code ?? (error as NSError).code
            if code == -1743 || code == -1744 {
                let first = !denied; denied = true
                if first { DispatchQueue.main.async { [weak self] in self?.onPermissionNeeded?() } }
            }
            throw FinderEventError(code:code)
        }
    }
    func requestPermission(completion:@escaping (Bool) -> Void) {
        queue.async {
            let target = NSAppleEventDescriptor(bundleIdentifier:"com.apple.finder")
            let status = AEDeterminePermissionToAutomateTarget(target.aeDesc,typeWildCard,typeWildCard,true)
            self.denied = status != noErr
            DispatchQueue.main.async { completion(status == noErr) }
        }
    }
    func location(windowIDs:[Int],completion:@escaping (Result<(Int,URL?),Error>) -> Void) {
        queue.async {
            let result = Result { () -> (Int,URL?) in
                if self.denied { throw FinderEventError(code:-1743) }
                let windowID:Int
                if windowIDs.count == 1 { windowID = windowIDs[0] }
                else {
                    let front = self.object("brow",form:OSType(formAbsolutePosition),key:NSAppleEventDescriptor(int32:1))
                    windowID = Int(try self.send(OSType(kAEGetData),direct:self.property("ID  ",of:front)).int32Value)
                    guard windowIDs.contains(windowID) else { throw FinderEventError(code:-1728) }
                }
                let specificWindow = self.window(windowID)
                do {
                    let target = self.property("fvtg",of:specificWindow)
                    let reply = try self.send(OSType(kAEGetData),direct:self.property("pURL",of:target))
                    guard let text = reply.stringValue,let url = URL(string:text),url.isFileURL else { return (windowID,nil) }
                    if ["savedSearch","cannedSearch"].contains(url.pathExtension) { return (windowID,nil) }
                    return (windowID,url)
                } catch let error as FinderEventError where [-1700,-1728].contains(error.code) {
                    // Virtual locations have no filesystem target. Verify the concrete window still exists.
                    let id = try self.send(OSType(kAEGetData),direct:self.property("ID  ",of:specificWindow)).int32Value
                    guard id == Int32(windowID) else { throw error }
                    return (windowID,nil)
                }
            }
            DispatchQueue.main.async { completion(result) }
        }
    }
    func navigate(windowID:Int,folder:URL,file:URL?,completion:@escaping (Result<Void,Error>) -> Void) {
        queue.async {
            let result = Result { () -> Void in
                let front = self.object("brow",form:OSType(formAbsolutePosition),key:NSAppleEventDescriptor(int32:1))
                let frontID = try self.send(OSType(kAEGetData),direct:self.property("ID  ",of:front)).int32Value
                guard frontID == Int32(windowID) else { throw NavigationError.changed }
                _ = try self.send(OSType(kAESetData),direct:self.property("fvtg",of:self.window(windowID)),value:NSAppleEventDescriptor(fileURL:folder))
                if let file {
                    let front = self.object("brow",form:OSType(formAbsolutePosition),key:NSAppleEventDescriptor(int32:1))
                    let frontID = try self.send(OSType(kAEGetData),direct:self.property("ID  ",of:front)).int32Value
                    guard frontID == Int32(windowID) else { throw NavigationError.changed }
                    let list = NSAppleEventDescriptor.list(); list.insert(NSAppleEventDescriptor(fileURL:file),at:1)
                    _ = try self.send(OSType(kAESetData),direct:self.property("sele"),value:list)
                }
            }
            DispatchQueue.main.async { completion(result) }
        }
    }
}
