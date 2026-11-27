import Foundation

public enum PathError: LocalizedError {
    case empty, unsupported, missing, unreadable
    public var errorDescription: String? {
        switch self {
        case .empty: return "Bitte einen Pfad eingeben."
        case .unsupported: return "Unterstützt werden Dateipfade, file:// und smb://."
        case .missing: return "Dieser Pfad wurde nicht gefunden."
        case .unreadable: return "Dieser Ordner kann nicht gelesen werden."
        }
    }
}
public enum Destination: Equatable {
    case local(URL), server(URL)
}
public enum Paths {
    public static func parse(_ input: String, relativeTo base: URL) throws -> Destination {
        var text = input.trimmingCharacters(in: .newlines)
        if text.count >= 2, let first = text.first, (first == "\"" || first == "'"), text.last == first { text.removeFirst(); text.removeLast() }
        guard !text.isEmpty, !text.contains("\0"), !text.contains("\n"), !text.contains("\r") else { throw PathError.empty }
        if text.lowercased().hasPrefix("smb://") {
            guard let url = URL(string: text), let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else { throw PathError.unsupported }
            return .server(url)
        }
        if text.lowercased().hasPrefix("file:") {
            guard let url = URL(string: text), url.isFileURL, url.host == nil || url.host == "" || url.host == "localhost" else { throw PathError.unsupported }
            return .local(URL(fileURLWithPath: url.path, isDirectory: false).standardizedFileURL)
        }
        guard !text.contains("://") else { throw PathError.unsupported }
        if text.hasPrefix("~") { text = (text as NSString).expandingTildeInPath }
        let path = text.hasPrefix("/") ? text : base.appendingPathComponent(text, isDirectory: false).path
        return .local(URL(fileURLWithPath: path, isDirectory: false).standardizedFileURL)
    }
    public static func validate(_ url: URL) throws -> (folder: URL, file: URL?) {
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) else { throw PathError.missing }
        if directory.boolValue { return (url, nil) }
        return (url.deletingLastPathComponent(), url)
    }
    public static func breadcrumbs(_ url: URL) -> [URL] {
        var result = [URL(fileURLWithPath: "/", isDirectory: true)]
        for component in url.pathComponents.dropFirst() { result.append(result.last!.appendingPathComponent(component, isDirectory: true)) }
        return result
    }
}
public struct Suggestion: Equatable {
    public let url: URL
    public let directory: Bool
    public var insertion: String { url.path + (directory && url.path != "/" ? "/" : "") }
    public init(url: URL, directory: Bool) { self.url = url; self.directory = directory }
}
public enum Completion {
    // Called on a bounded utility queue. Never scans recursively or reads file contents.
    public static func suggestions(_ input: String, base: URL, showHidden: Bool = false, limit: Int = 12, cancelled: () -> Bool = { false }) -> [Suggestion] {
        guard case let .local(parsed)? = try? Paths.parse(input, relativeTo: base) else { return [] }
        let slash = input.hasSuffix("/") || input == "~"
        let raw: String
        if input.lowercased().hasPrefix("file:"), let url = URL(string: input) { raw = url.path }
        else { raw = (input as NSString).expandingTildeInPath }
        let prefix = slash ? "" : (raw as NSString).lastPathComponent
        let parent: URL
        if slash { parent = parsed }
        else {
            let part = (raw as NSString).deletingLastPathComponent
            if part.isEmpty { parent = base }
            else if case .local(let value)? = try? Paths.parse(part, relativeTo: base) { parent = value }
            else { return [] }
        }
        let options: FileManager.DirectoryEnumerationOptions = (showHidden || prefix.hasPrefix(".")) ? [] : [.skipsHiddenFiles]
        guard let enumerator = FileManager.default.enumerator(at: parent, includingPropertiesForKeys: [.isDirectoryKey], options: options.union([.skipsSubdirectoryDescendants, .skipsPackageDescendants])) else { return [] }
        let deadline = Date().addingTimeInterval(0.12)
        var matches: [Suggestion] = []
        var scanned = 0
        while let url = enumerator.nextObject() as? URL {
            scanned += 1
            if cancelled() || Date() > deadline || scanned > 5000 { break }
            guard prefix.isEmpty || url.lastPathComponent.range(of: prefix, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil else { continue }
            let directory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            matches.append(Suggestion(url: url, directory: directory))
        }
        return Array(matches.sorted {
            if $0.directory != $1.directory { return $0.directory }
            let a = $0.url.lastPathComponent, b = $1.url.lastPathComponent
            let exactA = a.hasPrefix(prefix), exactB = b.hasPrefix(prefix)
            if exactA != exactB { return exactA }
            return a.localizedStandardCompare(b) == .orderedAscending
        }.prefix(limit))
    }
}
