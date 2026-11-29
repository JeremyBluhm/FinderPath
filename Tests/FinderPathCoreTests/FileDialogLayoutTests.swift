import XCTest
import CoreGraphics
@testable import FinderPathCore

final class FileDialogLayoutTests: XCTestCase {
    private let panel = CGRect(x:360,y:333,width:1080,height:448)
    private let cancel = CGRect(x:1214,y:736,width:100.5,height:26)
    private let open = CGRect(x:1320.5,y:736,width:100.5,height:26)

    func testPlainChooserKeepsWholeFreeArea() throws {
        let frame = try XCTUnwrap(FileDialogLayout.pathField(panel:panel,contentLeft:560,cancel:cancel,controls:[cancel,open]))
        XCTAssertEqual(frame,CGRect(x:560,y:735,width:640,height:28))
        XCTAssertFalse(frame.intersects(cancel)); XCTAssertFalse(frame.intersects(open))
    }
    func testRealChromeChooserWithOptionsButton() throws {
        let options = CGRect(x:563,y:736,width:163.5,height:26)
        let frame = try XCTUnwrap(FileDialogLayout.pathField(panel:panel,contentLeft:560,cancel:cancel,controls:[options,cancel,open]))
        XCTAssertEqual(frame,CGRect(x:738.5,y:735,width:461.5,height:28))
        for control in [options,cancel,open] { XCTAssertFalse(frame.intersects(control)) }
    }
    func testControlCrossingContentEdgeIsExcluded() throws {
        let button = CGRect(x:540,y:736,width:110,height:26)
        let frame = try XCTUnwrap(FileDialogLayout.pathField(panel:panel,contentLeft:560,cancel:cancel,controls:[button]))
        XCTAssertEqual(frame.minX,662)
    }
    func testSeveralAccessoryControlsLeaveLargestSafeInterval() throws {
        let controls = [CGRect(x:563,y:736,width:160,height:26),CGRect(x:790,y:736,width:110,height:26)]
        let frame = try XCTUnwrap(FileDialogLayout.pathField(panel:panel,contentLeft:560,cancel:cancel,controls:controls))
        XCTAssertEqual(frame.minX,912)
        XCTAssertEqual(frame.width,288)
        XCTAssertTrue(controls.allSatisfy { !frame.intersects($0) })
    }
    func testNarrowRemainingSpaceHidesField() {
        XCTAssertNil(FileDialogLayout.pathField(panel:panel,contentLeft:560,cancel:cancel,controls:[CGRect(x:560,y:736,width:500,height:26)]))
    }
    func testControlsOnOtherRowsDoNotBlockField() throws {
        let frame = try XCTUnwrap(FileDialogLayout.pathField(panel:panel,contentLeft:560,cancel:cancel,controls:[CGRect(x:560,y:600,width:640,height:26)]))
        XCTAssertEqual(frame.minX,560)
    }
    func testNoFieldOutsidePanel() {
        XCTAssertNil(FileDialogLayout.pathField(panel:panel,contentLeft:560,cancel:CGRect(x:1214,y:775,width:100,height:26),controls:[]))
    }
}
