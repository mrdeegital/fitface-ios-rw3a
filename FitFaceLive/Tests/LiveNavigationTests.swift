import XCTest
@testable import FitFaceiOS

final class LiveNavigationTests: XCTestCase {
    func testNavigationNotificationSendAndDismissProtobufEncoding() throws {
        let sendCmd = try XiaomiProtobuf.buildSendNotificationCommand(
            id: 1001,
            title: "→ 200 m",
            body: "Turn right\nJl. Jenderal Sudirman"
        )
        let top = try XiaomiProtobuf.decodeMessage(sendCmd)
        XCTAssertEqual(top[1]?.first?.uint64Value, 7) // COMMAND_TYPE Notification
        XCTAssertEqual(top[2]?.first?.uint64Value, 0) // CMD_NOTIFICATION_SEND
        XCTAssertNotNil(top[9]?.first?.dataValue)

        let dismissCmd = try XiaomiProtobuf.buildDismissNotificationCommand(id: 1001)
        let dTop = try XiaomiProtobuf.decodeMessage(dismissCmd)
        XCTAssertEqual(dTop[1]?.first?.uint64Value, 7)
        XCTAssertEqual(dTop[2]?.first?.uint64Value, 1) // CMD_NOTIFICATION_DISMISS
    }

    func testAutoScreenWakeCommandsEncodeAndDecode() throws {
        let getCmd = try XiaomiProtobuf.buildGetScreenOnNotificationsCommand()
        let gTop = try XiaomiProtobuf.decodeMessage(getCmd)
        XCTAssertEqual(gTop[1]?.first?.uint64Value, 7)
        XCTAssertEqual(gTop[2]?.first?.uint64Value, 6)

        let setCmd = try XiaomiProtobuf.buildSetScreenOnNotificationsCommand(enabled: true)
        let sTop = try XiaomiProtobuf.decodeMessage(setCmd)
        XCTAssertEqual(sTop[1]?.first?.uint64Value, 7)
        XCTAssertEqual(sTop[2]?.first?.uint64Value, 7)

        let miscCmd = try XiaomiProtobuf.buildSetMiscNotificationWakeCommand(wakeScreen: true, onlyWhenPhoneLocked: false)
        let mTop = try XiaomiProtobuf.decodeMessage(miscCmd)
        XCTAssertEqual(mTop[1]?.first?.uint64Value, 2)
        XCTAssertEqual(mTop[2]?.first?.uint64Value, 15)

        // Incoming 7:6 response parsing
        var resp = XiaomiProtobuf.fieldVarint(1, 7)
        resp.append(XiaomiProtobuf.fieldVarint(2, 6))
        resp.append(XiaomiProtobuf.fieldBytes(9, XiaomiProtobuf.fieldVarint(7, 1)))
        let event = try XiaomiProtobuf.parseIncomingCommand(resp)
        XCTAssertEqual(event, .notificationScreenWake(enabled: true))
    }

    func testPresetsUseCleanUnicodeWithZeroLegacyASCII() {
        XCTAssertEqual(NavigationTestPreset.turnRight.title, "→ 200 m")
        XCTAssertTrue(NavigationTestPreset.turnRight.body.contains("Jl. Jenderal Sudirman"))
        XCTAssertEqual(NavigationTestPreset.straight.title, "↑ 500 m")
        XCTAssertFalse(NavigationTestPreset.turnRight.title.contains(">>>"))
        XCTAssertFalse(NavigationTestPreset.turnRight.body.contains("[FLAG]"))
    }
}
