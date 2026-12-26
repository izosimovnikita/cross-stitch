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

    // MARK: - Кодеки: сырой DEFLATE (RFC 1951) vs zlib-поток (RFC 1950)
    //
    // Кодек Apple COMPRESSION_ZLIB — сырой DEFLATE (см. ZipReader.swift):
    // полный zlib-поток (как в .dize) надо разбирать вручную и проверять
    // Adler-32. Векторы ниже — zlib.compress(b"CrossStitchParadise", 9).

    private static let zlibStream: [UInt8] = [
        0x78, 0xda, 0x73, 0x2e, 0xca, 0x2f, 0x2e, 0x0e, 0x2e, 0xc9,
        0x2c, 0x49, 0xce, 0x08, 0x48, 0x2c, 0x4a, 0x4c, 0xc9, 0x2c,
        0x4e, 0x05, 0x00, 0x4c, 0x06, 0x07, 0xa3
    ]
    private static let rawDeflate: [UInt8] = [
        0x73, 0x2e, 0xca, 0x2f, 0x2e, 0x0e, 0x2e, 0xc9, 0x2c, 0x49,
        0xce, 0x08, 0x48, 0x2c, 0x4a, 0x4c, 0xc9, 0x2c, 0x4e, 0x05, 0x00
    ]

    func testInflateZlibRoundTrip() throws {
        let out = try ZipReader.inflateZlib(Self.zlibStream)
        XCTAssertEqual(String(data: out, encoding: .utf8), "CrossStitchParadise")
    }

    func testInflateRawDeflate() throws {
        let out = try ZipReader.inflateRawDeflate(Self.rawDeflate)
        XCTAssertEqual(String(data: out, encoding: .utf8), "CrossStitchParadise")
    }

    /// Испорченный Adler-32 (перевёрнут последний байт): декодер мог бы
    /// молча вернуть мусор — проверка контрольной суммы обязана это поймать.
    func testInflateZlibRejectsBadAdler() {
        var bad = Self.zlibStream
        bad[bad.count - 1] ^= 0xFF
        XCTAssertThrowsError(try ZipReader.inflateZlib(bad))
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
