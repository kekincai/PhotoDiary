import Testing
import Foundation
@testable import PhotoDiary

/// 底部标签：再点当前标签、搜索页 🔍 换出的标签栏。
@MainActor
struct RouterTabTests {
    @Test func searchTabBarHidesWhenTappingSearchAgain() {
        let router = Router()
        router.tab = .search
        #expect(!router.searchShowsTabBar)
        router.searchShowsTabBar = true
        // 标签栏里点“搜索”：换回搜索框，不滚动也不清空。
        router.select(.search)
        #expect(!router.searchShowsTabBar)
        #expect(router.tab == .search)
        #expect(router.scrollToTopRequests[.search] == nil)
        // 再点就是普通的“再点当前标签”。
        router.select(.search)
        #expect(router.scrollToTopRequests[.search] == 1)
    }

    @Test func leavingSearchResetsTabBar() {
        let router = Router()
        router.tab = .search
        router.searchShowsTabBar = true
        router.select(.journal)
        #expect(router.tab == .journal)
        #expect(!router.searchShowsTabBar)
        // 回到搜索时是搜索框，不是标签栏。
        router.select(.search)
        #expect(!router.searchShowsTabBar)
    }

    @Test func linkToSearchShowsSearchField() {
        let router = Router()
        router.tab = .search
        router.searchShowsTabBar = true
        router.open(.search("京都"))
        #expect(!router.searchShowsTabBar)
        #expect(router.searchRequest == "京都")
    }

    /// 日记在顶部再点“日记”：收起标签栏露出视图切换；滚下去再点是回到顶部。
    @Test func tappingJournalAtTopShowsModes() {
        let router = Router()
        router.select(.journal)
        #expect(router.tabBarCollapsed)
        #expect(router.scrollToTopRequests[.journal] == nil)

        router.expandTabBar()
        router.scrolled(from: 0, to: 600)
        #expect(router.tabBarCollapsed)
        router.scrolled(from: 600, to: 560)
        #expect(!router.tabBarCollapsed)
        router.select(.journal)
        #expect(router.scrollToTopRequests[.journal] == 1)
        #expect(!router.tabBarCollapsed)

        // 回到顶上以后，再点就是收起。
        router.scrolled(from: 560, to: 0)
        router.select(.journal)
        #expect(router.tabBarCollapsed)
    }

    /// 在顶部收起后，换视图时新列表报的位置、往下轻轻一动都不展开；往上拉才展开。
    @Test func collapsedAtTopStaysUntilScrollingUp() {
        let router = Router()
        router.select(.journal)
        router.resetScroll(.journal)
        router.scrolled(from: 0, to: 0)
        router.scrolled(from: 0, to: 20)
        #expect(router.tabBarCollapsed)
        router.scrolled(from: 20, to: 5)
        #expect(!router.tabBarCollapsed)
    }

    /// 回顾在顶部再点只是回到顶部，不收起。
    @Test func tappingReviewAtTopOnlyScrolls() {
        let router = Router()
        router.tab = .review
        router.select(.review)
        #expect(!router.tabBarCollapsed)
        #expect(router.scrollToTopRequests[.review] == 1)
    }
}
