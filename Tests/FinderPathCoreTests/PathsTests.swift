import XCTest
@testable import FinderPathCore

final class PathsTests: XCTestCase {
    let base = URL(fileURLWithPath:"/Users/example/Projects",isDirectory:true)
    func local(_ text:String) throws -> URL {
        guard case .local(let url) = try Paths.parse(text,relativeTo:base) else { XCTFail("Expected local path"); throw PathError.unsupported }; return url
    }
    func testCommonPasteFormatsAndRelativePaths() throws {
        XCTAssertEqual(try local("/tmp/A folder/日本語").path,"/tmp/A folder/日本語")
        XCTAssertEqual(try local("../Pictures").path,"/Users/example/Pictures")
        XCTAssertEqual(try local("file:///tmp/A%20folder/%C3%A4").path,"/tmp/A folder/ä")
        XCTAssertEqual(try local("file://localhost/tmp/test").path,"/tmp/test")
        XCTAssertEqual(try local("\"/tmp/A folder\"").path,"/tmp/A folder")
        XCTAssertEqual(try local("~/Desktop").path,FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop").path)
        XCTAssertEqual(try local("/Volumes/Work/Team").path,"/Volumes/Work/Team")
        XCTAssertEqual(try local("/tmp/ a ").path,"/tmp/ a ")
        XCTAssertEqual(try local("100% done").lastPathComponent,"100% done")
    }
    func testRejectsAmbiguousAndUnsupportedURLs() {
        for text in ["", "https://example.com/path", "file://remote/path", "smb://", "smb://user:password@host/share", "/tmp/one\ntwo", "/tmp/\0"] {
            XCTAssertThrowsError(try Paths.parse(text,relativeTo:base),text)
        }
        XCTAssertEqual(try Paths.parse("smb://server/Team%20Files",relativeTo:base),.server(URL(string:"smb://server/Team%20Files")!))
    }
    func testFileSelectionAndMissingPath() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:dir) }
        let file = dir.appendingPathComponent("Unicode ä.txt")
        try Data("sample".utf8).write(to:file)
        XCTAssertEqual(try Paths.validate(file).folder.path,dir.path)
        XCTAssertEqual(try Paths.validate(file).file?.path,file.path)
        XCTAssertNil(try Paths.validate(dir).file)
        XCTAssertThrowsError(try Paths.validate(dir.appendingPathComponent("missing")))
    }
    func testCompletionRankingHiddenUnicodeAndCancellation() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:dir) }
        for name in ["Alpha","äpfel",".hidden"] { try FileManager.default.createDirectory(at:dir.appendingPathComponent(name),withIntermediateDirectories:true) }
        try Data().write(to:dir.appendingPathComponent("A file.txt"))
        let all = Completion.suggestions(dir.path+"/",base:dir)
        XCTAssertEqual(all.map(\.directory),[true,true,false])
        XCTAssertFalse(all.contains { $0.url.lastPathComponent == ".hidden" })
        XCTAssertEqual(Completion.suggestions(dir.path+"/.",base:dir).map { $0.url.lastPathComponent },[".hidden"])
        XCTAssertEqual(Completion.suggestions(dir.path+"/ä",base:dir).first?.url.lastPathComponent,"äpfel")
        XCTAssertTrue(Completion.suggestions(dir.path+"/",base:dir,cancelled:{true}).isEmpty)
        XCTAssertLessThanOrEqual(Completion.suggestions(dir.path+"/",base:dir,limit:1).count,1)
    }
    func testBreadcrumbsPreserveAncestors() {
        XCTAssertEqual(Paths.breadcrumbs(URL(fileURLWithPath:"/Users/me/Test")).map(\.path),["/","/Users","/Users/me","/Users/me/Test"])
        XCTAssertEqual(Paths.breadcrumbs(URL(fileURLWithPath:"/")).map(\.path),["/"])
    }
}
