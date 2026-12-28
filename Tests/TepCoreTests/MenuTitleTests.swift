import Testing
@testable import TepCore

@Suite("Titles of the standard menus")
@MainActor
struct MenuTitleTests {
    @Test("The standard menus have titles, and those of the app stay as they are")
    func menuTitles() {
        #expect(_CommandMenuHost.shownTitle("File") == "File" && _CommandMenuHost.shownTitle("Server") == "Server")
    }
}
