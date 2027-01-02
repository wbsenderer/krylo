import Foundation
import Testing
@testable import Krylo

@Suite struct ChatBoardNews {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func report(
        _ chats: [(String, String)], quiet: [String] = [], watched: String? = nil, tabs: Int = 1,
        profile: String = "p"
    ) -> ChatReport {
        ChatReport(
            version: "1", profile: .init(id: profile, name: "Work"), tabs: tabs, watched: watched,
            chats: chats.map { .init(id: $0.0, path: "/chat/" + $0.0, title: "T" + $0.0, state: $0.1) },
            quiet: quiet
        )
    }

    @Test func finishingIsNewsOnce() {
        var board = ChatBoard()
        #expect(board.take(report([("a", "working")]), at: start).isEmpty)
        #expect(board.list.map(\.state) == [.working])
        #expect(board.take(report([], quiet: ["a"]), at: start + 10).isEmpty)
        #expect(board.settle(at: start + 11).isEmpty)
        #expect(board.due == start + 10 + ChatBoard.blink)
        let news = board.settle(at: start + 12)
        #expect(news.map(\.chat.id) == ["a"])
        #expect(news.first?.profile == "Work")
        #expect(news.first?.chat.took == 10)
        #expect(board.list.map(\.state) == [.answered])
        #expect(board.settle(at: start + 20).isEmpty)
        // The unread mark that follows is the same answer.
        #expect(board.take(report([("a", "unread")]), at: start + 21).isEmpty)
        // And gone, it has been read.
        #expect(board.take(report([], quiet: ["a"]), at: start + 30).isEmpty)
        #expect(board.list.isEmpty)
    }

    @Test func aBlinkIsNotAnAnswer() {
        var board = ChatBoard()
        _ = board.take(report([("a", "working")]), at: start)
        _ = board.take(report([], quiet: ["a"]), at: start + 5)
        _ = board.take(report([("a", "working")]), at: start + 6)
        #expect(board.settle(at: start + 9).isEmpty)
        #expect(board.list.first?.since == start)
    }

    @Test func outOfSightIsNotAnAnswer() {
        var board = ChatBoard()
        _ = board.take(report([("a", "working")]), at: start)
        _ = board.take(report([]), at: start + 5)
        #expect(board.settle(at: start + 60).isEmpty)
        #expect(board.list.count == 1)
        #expect(board.settle(at: start + 5 + ChatBoard.unseenFor).isEmpty)
        #expect(board.list.isEmpty)
    }

    @Test func aWatchedChatNeedsNoNews() {
        var board = ChatBoard()
        _ = board.take(report([("a", "working")], watched: "a"), at: start)
        _ = board.take(report([], quiet: ["a"], watched: "a"), at: start + 5)
        #expect(board.settle(at: start + 10).isEmpty)
        #expect(board.list.isEmpty)
    }

    @Test func anOldUnreadChatIsListedButNoNews() {
        var board = ChatBoard()
        #expect(board.take(report([("a", "unread")]), at: start).isEmpty)
        #expect(board.list.first?.fresh == false)
        // It goes to work and answers again: news now.
        _ = board.take(report([("a", "working")]), at: start + 1)
        #expect(board.take(report([("a", "unread")]), at: start + 9).count == 1)
        #expect(board.list.first?.fresh == true)
    }

    @Test func aQuestionIsNewsAndGoesAway() {
        var board = ChatBoard()
        _ = board.take(report([("a", "working")]), at: start)
        #expect(board.take(report([("a", "asks")]), at: start + 1).map(\.chat.state) == [.asks])
        #expect(board.take(report([("a", "asks")]), at: start + 2).isEmpty)
        _ = board.take(report([], quiet: ["a"]), at: start + 3)
        #expect(board.list.isEmpty)
    }

    @Test func profilesAreApartAndLeaveLater() {
        var board = ChatBoard()
        _ = board.take(report([("a", "working")]), at: start)
        _ = board.take(report([("a", "working")], profile: "q"), at: start)
        #expect(board.list.count == 2)
        board.lost("q", at: start + 1)
        _ = board.settle(at: start + 10)
        #expect(board.profiles.count == 2)
        #expect(board.settle(at: start + 1 + ChatBoard.goneFor).isEmpty)
        #expect(board.profiles.map(\.id) == ["p"])
        #expect(board.list.map(\.profile) == ["p"])
        _ = board.take(report([], tabs: 0), at: start + 60)
        #expect(board.list.isEmpty)
    }

    @Test func thoseWaitingComeFirst() {
        var board = ChatBoard()
        _ = board.take(report([("a", "working"), ("b", "working"), ("c", "unread")]), at: start)
        _ = board.take(report([("a", "working"), ("b", "unread"), ("c", "unread")]), at: start + 5)
        #expect(board.list.map(\.id) == ["b", "c", "a"])
        board.read(board.list[0])
        #expect(board.list.map(\.id) == ["c", "a"])
    }
}
