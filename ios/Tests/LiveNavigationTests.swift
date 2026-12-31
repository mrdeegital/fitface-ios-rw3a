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

    func testBLEWhitelistAllowsLiveNavAndBlocksDangerousCommands() {
        // Allowed: Auth 1:26/1:27, System 2:1/2:2/2:15, Watchface 4:0/4:1/4:2/4:4/22:0, Notif/Wake 7:0/7:1/7:6/7:7
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 1, subtype: 26))
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 1, subtype: 27))
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 2, subtype: 1))
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 2, subtype: 2))
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 2, subtype: 15))
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 4, subtype: 0))
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 4, subtype: 1))
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 4, subtype: 2))
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 4, subtype: 4))
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 7, subtype: 0))
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 7, subtype: 1))
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 7, subtype: 6))
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 7, subtype: 7))
        XCTAssertNoThrow(try XiaomiProtobuf.buildCommand(type: 22, subtype: 0))

        // Permanently blocked: OTA 17:*/2:5, Factory Reset 2:10, RPK 20:*
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 17, subtype: 0))
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 17, subtype: 1))
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 2, subtype: 5))
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 2, subtype: 10))
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 20, subtype: 0))
        XCTAssertThrowsError(try XiaomiProtobuf.buildCommand(type: 20, subtype: 1))
    }
}
