@testable import Nimoy
import XCTest

@MainActor
final class AppStateBehaviorTests: XCTestCase {
    private var appState: AppState!
    private var tempDir: URL!

    override func setUp() async throws {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("nimoy-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        appState = AppState(storageDirectory: tempDir)
    }

    override func tearDown() async throws {
        appState = nil
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testDeletePageBeforeCurrentKeepsSameSelectedPage() {
        let first = Page(title: "first", content: "")
        let second = Page(title: "second", content: "")
        let third = Page(title: "third", content: "")

        appState.pages = [first, second, third]
        appState.currentPageIndex = 1

        let selectedIdBeforeDelete = appState.currentPage?.id

        appState.deletePage(at: 0)

        XCTAssertEqual(appState.currentPageIndex, 0)
        XCTAssertEqual(appState.currentPage?.id, selectedIdBeforeDelete)
    }

    func testCreateNewPageTitledPersistsAndSelectsPage() {
        let title = "search-created-\(UUID().uuidString)"
        appState.createNewPage(titled: title)

        guard let createdPage = appState.currentPage else {
            XCTFail("Expected a newly created page")
            return
        }

        XCTAssertEqual(createdPage.title, title)

        let reloadedState = AppState(storageDirectory: tempDir)
        XCTAssertTrue(reloadedState.pages.contains { $0.id == createdPage.id && $0.title == title })
    }
}
