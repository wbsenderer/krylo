import Foundation
import Testing
@testable import Krylo

@Suite struct LyricsParsing {
    @Test func readsStampsInOrder() {
        let lines = LyricsStore.parse("[00:12.50]second\n[00:01.00]first\n[ar:someone]\nno stamp")
        #expect(lines.map(\.text) == ["first", "second"])
        #expect(lines[1].time == 12.5)
        #expect(lines.map(\.id) == [0, 1])
    }

    @Test func repeatsALineUnderEveryStamp() {
        let lines = LyricsStore.parse("[00:10.00][00:30.00]chorus")
        #expect(lines.map(\.time) == [10, 30])
    }

    @Test func dropsWhatIsNotTheTitle() {
        #expect(LyricsStore.cleaned("Song (feat. Someone)") == "Song")
        #expect(LyricsStore.cleaned("Song - Remastered 2011") == "Song")
    }
}

@Suite struct TypewriterWrapping {
    @Test func keepsReturns() {
        #expect(TypewriterStore.wrap("a\n\nb") == ["a", "", "b"])
        #expect(TypewriterStore.wrap("") == [""])
    }

    @Test func breaksAtWordsAndNeverRunsPastTheMargin() {
        let text = String(repeating: "слово ", count: 40)
        let lines = TypewriterStore.wrap(text)
        #expect(lines.count > 1)
        #expect(lines.allSatisfy { $0.count <= TypewriterStore.columns })
        let solid = TypewriterStore.wrap(String(repeating: "x", count: 100))
        #expect(solid.joined().count == 100)
        #expect(solid.allSatisfy { $0.count <= TypewriterStore.columns })
    }
}

@Suite struct HomeGridPacking {
    @Test func tilesNeverOverlap() {
        let spans = HomeTile.allCases.flatMap(\.spans)
        let packed = HomeGrid.pack(spans)
        #expect(packed.cells.count == spans.count)
        var taken = Set<Int>()
        for cell in packed.cells {
            for row in cell.row..<(cell.row + cell.span.rows) {
                for column in cell.column..<(cell.column + cell.span.columns) {
                    #expect(column < HomeGrid.columns)
                    #expect(taken.insert(row * 100 + column).inserted)
                }
            }
        }
    }

    @Test func theFirstPageHasNoHoles() {
        let spans = HomeTile.defaultOrder.compactMap(HomeTile.init(rawValue:)).map { $0.spans[0] }
        let packed = HomeGrid.pack(spans)
        #expect(packed.rows == 4)
        #expect(spans.reduce(0) { $0 + $1.columns * $1.rows } == packed.rows * HomeGrid.columns)
    }
}

@Suite struct ConverterFormats {
    @Test func offersEverythingButItsOwn() {
        #expect(!Converter.formats(for: URL(fileURLWithPath: "/a.png")).contains(.png))
        #expect(!Converter.formats(for: URL(fileURLWithPath: "/a.jpeg")).contains(.jpg))
        #expect(Converter.formats(for: URL(fileURLWithPath: "/a.mov")).contains(.gif))
        #expect(Converter.formats(for: URL(fileURLWithPath: "/a.xyz")).isEmpty)
    }
}

@MainActor
struct StandbyTests {
    @Test func everyDisplayShowsSomethingButOff() {
        for kind in Standby.allCases where kind != .off && kind != .custom {
            #expect(kind.items.right != .none, "\(kind.rawValue) is empty on the right")
            #expect(kind.wings.left > 0 && kind.wings.right > 0)
        }
    }

    @Test func clearSkyAtNightHasNoSun() {
        #expect(WeatherStore.symbol(0) == "sun.max.fill")
        #expect(WeatherStore.symbol(0, night: true) == "moon.stars.fill")
        #expect(WeatherStore.symbol(61, night: true) == WeatherStore.symbol(61))
    }
}
