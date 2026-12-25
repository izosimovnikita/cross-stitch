
import XCTest
@testable import PatternKit

final class PatternKitTests: XCTestCase {

    func makePattern() -> PatternKit.Pattern {
        let colors = [
            StitchColor(dmcNumber: 334, hex: "#2E5BFF"),
            StitchColor(dmcNumber: 666, hex: "#E8112D"),
        ]
        // 2x2: [[1,0],[nil,1]]  (0 = синий, 1 = красный, nil = пусто)
        let cells: [Int?] = [1, 0, nil, 1]
        return PatternKit.Pattern(name: "test", width: 2, height: 2, colors: colors, cells: cells)
    }

    func testColorIndex() {
        let p = makePattern()
        XCTAssertEqual(p.colorIndex(atRow: 0, col: 0), 1)
        XCTAssertEqual(p.colorIndex(atRow: 0, col: 1), 0)
        XCTAssertNil(p.colorIndex(atRow: 1, col: 0))
        XCTAssertNil(p.colorIndex(atRow: 5, col: 0)) // за пределами
    }

    func testMarkUnmark() {
        var t = ProgressTracker()
        XCTAssertTrue(t.mark(3))
        XCTAssertFalse(t.mark(3))   // повтор
        XCTAssertEqual(t.count, 1)
        XCTAssertTrue(t.unmark(3))
        XCTAssertFalse(t.unmark(3)) // повтор
        XCTAssertEqual(t.count, 0)
    }

    func testTotalsAndProgress() {
        let p = makePattern()
        let totals = p.totalsByColor()
        XCTAssertEqual(totals[0], 1)
        XCTAssertEqual(totals[1], 2)

        var t = ProgressTracker()
        t.mark(0) // красный
        let progress = p.progress(with: t)
        let red = progress.first { $0.colorIndex == 1 }!
        XCTAssertEqual(red.total, 2)
        XCTAssertEqual(red.done, 1)
        XCTAssertFalse(red.isComplete)

        t.mark(3)
        let progress2 = p.progress(with: t)
        let red2 = progress2.first { $0.colorIndex == 1 }!
        XCTAssertTrue(red2.isComplete)
    }

    func testOverallFraction() {
        let p = makePattern()
        var t = ProgressTracker()
        XCTAssertEqual(p.overallFraction(with: t), 0, accuracy: 0.0001)
        t.mark(0)
        t.mark(1)
        // 2 из 3 стежков (всего в паттерне 3: индексы 0, 1, 3)
        XCTAssertEqual(p.overallFraction(with: t), 2.0 / 3.0, accuracy: 0.0001)
        t.mark(3)
        XCTAssertEqual(p.overallFraction(with: t), 1.0, accuracy: 0.0001)
    }

    func testNextIncompleteColor() {
        let p = makePattern()
        var t = ProgressTracker()
        t.mark(0)
        var progress = p.progress(with: t)
        // красный (1) полузакрыт, синий (0) открыт -> следующий синий
        XCTAssertEqual(p.nextIncompleteColor(from: progress), 0)

        t.mark(1)
        progress = p.progress(with: t)
        XCTAssertEqual(p.nextIncompleteColor(from: progress), 1)

        t.mark(3)
        progress = p.progress(with: t)
        XCTAssertNil(p.nextIncompleteColor(from: progress)) // всё готово
    }

    func testHexParsing() {
        XCTAssertEqual(StitchColor(dmcNumber: 666, hex: "#E8112D").hex, "#E8112D")
        let c = StitchColor(dmcNumber: 310, hex: "000000")
        XCTAssertEqual(c.symbol, "310")
    }
}
