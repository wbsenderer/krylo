import Foundation
import Testing
@testable import Krylo

@Suite struct Converting {
    @Test func anyPairFollowsFromTheDollar() throws {
        let rates = ["usd": 1, "eur": 0.8, "uah": 40]
        #expect(CurrencyStore.rate("usd", "uah", in: rates) == 40)
        #expect(CurrencyStore.rate("uah", "usd", in: rates) == 0.025)
        #expect(CurrencyStore.rate("eur", "uah", in: rates) == 50)
        #expect(CurrencyStore.rate("eur", "xxx", in: rates) == nil)
    }

    @Test func choosingTheOtherSidesCurrencyTurnsThePairRound() {
        let pair = CurrencyPair("eur-uah")
        #expect(pair.with("usd", isSource: true).text == "usd-uah")
        #expect(pair.with("uah", isSource: true).text == "uah-eur")
        #expect(pair.with("eur", isSource: false).text == "uah-eur")
    }
}

@Suite struct ClipPins {
    /// A view told that nothing changed does not draw the pin.
    @Test func aPinnedClipIsADifferentClip() {
        let clip = ClipItem(payload: .text("a"), date: Date())
        var pinned = clip
        pinned.pinned = true
        #expect(clip != pinned)
    }
}

@MainActor
@Suite struct PickingADay {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.timeZone = TimeZone(identifier: "Europe/Kyiv") ?? .current
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    @Test func theGridIsSixWeeksFromAMonday() {
        let days = MomentPicker.days(of: date(2027, 1, 15), calendar: calendar)
        #expect(days.count == 42)
        #expect(days.first == date(2026, 12, 28))
    }

    @Test func mondayOnAMondayIsTheNextOne() {
        func monday(_ now: Date) -> Date { MomentPicker.quickDays(from: now, calendar: calendar)[2].date }
        #expect(monday(date(2027, 1, 2)) == date(2027, 1, 4))
        #expect(monday(date(2027, 1, 3)) == date(2027, 1, 4))
        #expect(monday(date(2027, 1, 4)) == date(2027, 1, 11))
    }
}
