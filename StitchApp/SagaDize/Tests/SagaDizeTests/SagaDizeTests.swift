import XCTest
import Foundation
@testable import SagaDize
import PatternKit

/// Тесты на реальном файле «Гальшат»: сверяем парсеры с эталоном
/// (независимая Python-реализация, результаты зафиксированы в тестах ниже).
final class SagaDizeTests: XCTestCase {

    // Зафиксированные эталонные значения (Гальшат, 138x190):
    static let w = 138
    static let h = 190
    static let fullStitches = 20819
    static let halfStitches = 5401
    static let knots = 939
    static let paletteSize = 62
    static let backStitch = 129

    private func fixtureURL(_ name: String) throws -> URL {
        if let url = Bundle.module.url(forResource: name, withExtension: nil,
                                       subdirectory: "Fixtures") {
            return url
        }
        if let url = Bundle.module.url(forResource: name, withExtension: nil) {
            return url
        }
        throw XCTSkip("Фикстура \(name) не найдена")
    }

    func testSagaParser() throws {
        let url = try fixtureURL("Galchatat.saga")
        let data = try Data(contentsOf: url)
        let r = try SagaDize.parse(data: data, fileExtension: "saga", name: "Гальшат")

        XCTAssertEqual(r.w, Self.w)
        XCTAssertEqual(r.h, Self.h)
        XCTAssertEqual(r.stitchTypes["full"], Self.fullStitches)
        XCTAssertEqual(r.stitchTypes["half_r"], Self.halfStitches)
        XCTAssertEqual(r.stitchTypes["knot"], Self.knots)
        XCTAssertEqual(r.stitchCount, Self.fullStitches + Self.halfStitches + Self.knots)
        XCTAssertEqual(r.palette.count, Self.paletteSize)
        XCTAssertEqual(r.backStitchCount, Self.backStitch)
        // Все 939 узлов (pinch) в «Гальшат» лежат поверх уже вышитых стежков
        // (в French knots узел накрывает крестик/полкрестик), поэтому
        // уникальных клеток меньше общего числа стежков:
        // 26220 = full + half, а stitchCount = 27159 со всеми узлами.
        XCTAssertEqual(r.filledCells, Self.fullStitches + Self.halfStitches)
        XCTAssertEqual(r.cells.count, Self.w * Self.h)
    }

    func testDizeParser() throws {
        let url = try fixtureURL("Galchatat.dize")
        let data = try Data(contentsOf: url)
        let r = try SagaDize.parse(data: data, fileExtension: "dize", name: "Гальшат")

        XCTAssertEqual(r.w, Self.w)
        XCTAssertEqual(r.h, Self.h)
        XCTAssertEqual(r.stitchTypes["full"], Self.fullStitches)
        let dizeHalf = (r.stitchTypes["half"] ?? 0) + (r.stitchTypes["half_r"] ?? 0)
                         + (r.stitchTypes["half_l"] ?? 0)
        XCTAssertEqual(dizeHalf, Self.halfStitches)
        XCTAssertEqual(r.stitchTypes["knot"], Self.knots)
        XCTAssertEqual(r.palette.count, Self.paletteSize)
        XCTAssertEqual(r.backStitchCount, Self.backStitch)
    }

    func testSagaAndDizeMatch() throws {
        let sagaURL = try fixtureURL("Galchatat.saga")
        let dizeURL = try fixtureURL("Galchatat.dize")
        let sagaData = try Data(contentsOf: sagaURL)
        let dizeData = try Data(contentsOf: dizeURL)

        let s = try SagaDize.parse(data: sagaData, fileExtension: "saga", name: "Г")
        let d = try SagaDize.parse(data: dizeData, fileExtension: "dize", name: "Г")

        XCTAssertEqual(s.w, d.w)
        XCTAssertEqual(s.h, d.h)
        XCTAssertEqual(s.stitchTypes["full"], d.stitchTypes["full"])
        // saga хранит half_r/half_l, dize — один тип half:
        let sHalf = (s.stitchTypes["half_r"] ?? 0) + (s.stitchTypes["half_l"] ?? 0)
        let dHalf = (d.stitchTypes["half"] ?? 0) + (d.stitchTypes["half_r"] ?? 0) + (d.stitchTypes["half_l"] ?? 0)
        XCTAssertEqual(sHalf, dHalf)
        XCTAssertEqual(s.stitchTypes["knot"], d.stitchTypes["knot"])
        XCTAssertEqual(s.backStitchCount, d.backStitchCount)
        XCTAssertEqual(s.cells.compactMap { $0 }.count, d.cells.compactMap { $0 }.count)
    }

    func testMakePatternDeterministic() throws {
        let url = try fixtureURL("Galchatat.saga")
        let data = try Data(contentsOf: url)
        let (p1, _) = try SagaDize.makePattern(data: data, fileExtension: "saga", name: "Гальшат")
        let (p2, _) = try SagaDize.makePattern(data: data, fileExtension: "saga", name: "Гальшат")
        let (p3, _) = try SagaDize.makePattern(data: data, fileExtension: "saga", name: "Другое имя")
        XCTAssertEqual(p1.id, p2.id, "Одинаковый файл + имя должны давать один UUID (сохранение прогресса)")
        XCTAssertNotEqual(p1.id, p3.id)
        XCTAssertEqual(p1.width, Self.w)
        XCTAssertEqual(p1.height, Self.h)
        // Pattern.stitchCount считает непустые клетки; узлы в «Гальшат»
        // накладываются на существующие стежки, поэтому 26220, а не 27159.
        XCTAssertEqual(p1.stitchCount, Self.fullStitches + Self.halfStitches)
    }
}
