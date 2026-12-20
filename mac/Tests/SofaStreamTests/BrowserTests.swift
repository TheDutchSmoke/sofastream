import Foundation
import SofaStreamKit
import Testing
@testable import SofaStream

@MainActor @Suite struct BrowserTests {
    private func live(_ login: String, _ viewers: Int, star: Bool = false, minutes: Double = 10) -> Channel {
        let start = Date(timeIntervalSince1970: 1_000_000 - minutes * 60)
        return Channel(login: login, isStarred: star, details: .init(state: .live(.init(viewers: viewers, game: "Chess", startedAt: start))))
    }

    private var channels: [Channel] {
        [live("klein", 5, minutes: 90), live("groot", 900, minutes: 5), live("ster", 1, star: true),
         Channel(login: "weg", isStarred: true, details: .init(state: .offline)), Channel(login: "nieuw")]
    }

    @Test func listsInTheSidebar() {
        let browser = Browser()
        #expect(browser.rows(from: channels).map(\.login) == ["ster", "groot", "klein"])
        browser.kind = .starred
        #expect(browser.rows(from: channels).map(\.login) == ["ster", "weg"])
        browser.kind = .unknown
        #expect(browser.rows(from: channels).map(\.login) == ["nieuw"])
    }

    @Test func sortsByColumn() {
        let browser = Browser()
        browser.sortOrder = [KeyPathComparator(\.viewerOrder, order: .reverse)]
        #expect(browser.rows(from: channels).map(\.login) == ["groot", "klein", "ster"])
        browser.sortOrder = [KeyPathComparator(\.uptimeOrder, order: .reverse)]
        #expect(browser.rows(from: channels).map(\.login) == ["klein", "ster", "groot"])  // longest first
    }

    @Test func searchLooksThroughTheWholeList() {
        let browser = Browser()
        browser.search = " WEG "
        #expect(browser.rows(from: channels).map(\.login) == ["weg"])
    }

    @Test func searchShowsFavoritesFirst() {
        let browser = Browser()
        browser.search = "chess"  // the game of the live channels
        browser.sortOrder = [KeyPathComparator(\.viewerOrder, order: .reverse)]
        #expect(browser.rows(from: channels).map(\.login) == ["ster", "groot", "klein"])
    }

    @Test func selectsTheExactNameThenTheFirstLiveChannel() {
        let browser = Browser()
        browser.search = "gotham"
        browser.selectBestResult(in: [Channel(login: "gotham1", details: .init(state: .offline)), live("gotham2", 3)])
        #expect(browser.selection == "gotham2")
        browser.selectBestResult(in: [live("gotham2", 3), Channel(login: "gotham", details: .init(state: .offline))])
        #expect(browser.selection == "gotham")
        browser.search = ""
        browser.selectBestResult(in: channels)
        #expect(browser.selection == nil)
    }
}
