import Foundation
import PatternKit

/// Парсер .dize (CrossStitch3/Dize) — порт эталона ref_parse/dize_ref.py.
/// Формат: «DIZE» + u16 версия + u16 кодировка + потоки блоков (tag4+u16+размер+payload).
public enum DizeParser {
    private static let xorKey: [UInt8] = Array("CrossStitchParadise".utf8)

    public static func parse(data: Data, name: String?) throws -> SagaDizeResult {
        var r = ByteReader(data)
        guard try r.ascii(4) == "DIZE" else { throw SagaDizeError.notADize }
        let version = try r.u16()
        let encoding = try r.u16()

        // Собираем блоки в память (payload уже расшифрован и распакован).
        var w = 0, h = 0
        struct Mat { var tid: Int16; var rgb: UInt32; var number: String; var name: String; var brand: String; var symbol: String }
        var mats: [Mat] = []
        var stitches: [(x: Int, y: Int, kind: String, thread: Int16)] = []
        var knots: [(x: Int, y: Int, thread: Int16)] = []
        var backCount = 0

        var blockIndex = 0
        while !r.isAtEnd {
            let blockStart = r.index
            var tagStr = "????"
            do {
            let tag = try r.ascii(4)
            tagStr = tag
            _ = try r.u16()
            let rawSize = Int(try r.u32())   // rawSize (распакованный размер)
            let stored = Int(try r.u32())
            let raw = try r.skipAndTake(stored)

            var payload = raw
            if encoding == 2 {
                payload = xorDecode(raw)
                payload = [UInt8](try ZipReader.inflateZlib(Data(payload)))
                // Диагностика: если распаковка дала не сырой размер, сразу видно,
                // какой блок и насколько обрезан (раньше это всплывало непонятным
                // «EOF» глубоко внутри разбора блока).
                if payload.count != rawSize {
                    throw SagaDizeError.corruptData(
                        "блок \(tag)#\(blockIndex) (поз. \(blockStart)): распаковано \(payload.count) байт, ожидалось \(rawSize)")
                }
            }

            switch tag {
            case "PTRN":
                var pr = ByteReader(payload)
                _ = try pr.s16()          // сигнатура CrossStitchParadise
                w = Int(try pr.u16())
                h = Int(try pr.u16())
            case "MATS":
                var mr = ByteReader(payload)
                let count = Int(try mr.u16())
                for _ in 0..<count {
                    let tid = try mr.i16()
                    _ = try mr.i16(); _ = try mr.i16(); _ = try mr.i16()
                    let rgb = try mr.u32()
                    let number = try mr.s16()
                    let nameStr = try mr.s16()
                    let brand = try mr.s16()
                    // Подблоки фиксированного порядка: STRN, SYMB, NOTE, [flag+4], BLND*
                    // (эталон dize_ref.py читает их строго последовательно).
                    try expectTag(&mr, "STRN"); _ = try mr.skipAndTake(blockSize(&mr))
                    try expectTag(&mr, "SYMB"); let sym = try mr.skipAndTake(blockSize(&mr))
                    try expectTag(&mr, "NOTE"); _ = try mr.skipAndTake(blockSize(&mr))
                    if try mr.u8() != 0 { _ = try mr.skipAndTake(4) }
                    let blend = Int(try mr.u8())
                    for _ in 0..<blend {
                        try expectTag(&mr, "BLND"); _ = try mr.skipAndTake(blockSize(&mr))
                    }
                    var symbol = ""
                    if sym.count >= 2 {
                        let code = (Int(sym[0]) << 8) | Int(sym[1])
                        let printable: Character? = (33..<127).contains(code) ? Character(UnicodeScalar(code)!) : nil
                        symbol = printable.map { String($0) } ?? String(Self.symbols[abs(Int(tid)) % Self.symbols.count])
                    }
                    mats.append(Mat(tid: tid, rgb: rgb, number: number,
                                    name: nameStr, brand: brand, symbol: symbol))
                }
            case "STCH":
                var sr = ByteReader(payload)
                let n = Int(try sr.u32())
                for _ in 0..<n {
                    let x = Int(try sr.i16())
                    let y = Int(try sr.i16())
                    let rawKind = Int(try sr.i16())
                    let thread = try sr.i16()
                    let kind = rawKind == 1 ? "full" : (rawKind == 3 ? "half" : "other")
                    if x >= 0 && y >= 0 && x < w && y < h {
                        stitches.append((x: x, y: y, kind: kind, thread: thread))
                    }
                }
            case "NODE":
                var nr = ByteReader(payload)
                let n = Int(try nr.u32())
                for _ in 0..<n {
                    let x2 = Int(try nr.i16())
                    let y2 = Int(try nr.i16())
                    _ = try nr.i16()
                    let thread = try nr.i16()
                    knots.append((x: floorDiv(x2, 2), y: floorDiv(y2, 2), thread: thread))
                }
            case "BACK":
                var br = ByteReader(payload)
                backCount += Int(try br.u32())
            default:
                break
            }
            } catch let error as SagaDizeError {
                // Диагностика: где именно застало — размер файла, позиция в потоке,
                // тег блока и сколько байт уже прочитано.
                throw SagaDizeError.corruptData(
                    "блок '\(tagStr)'#\(blockIndex) (поз. \(blockStart), r.index=\(r.index), "
                    + "файл=\(data.count) байт): \(error.description)")
            }
            blockIndex += 1
        }
        _ = version

        // Палитра: id == индекс в mats.
        var tmap: [Int16: Int] = [:]
        var palette: [StitchColor] = []
        for (i, m) in mats.enumerated() {
            tmap[m.tid] = i
            let hex = String(format: "#%06x", m.rgb & 0xFF_FFFF)
            palette.append(StitchColor(dmcNumber: Int(m.number) ?? i, hex: normalizeHex(hex),
                                       symbol: m.symbol.isEmpty ? String(i) : m.symbol))
        }

        var cells = [Int?](repeating: nil, count: max(w, 1) * max(h, 1))
        var stitchTypes: [String: Int] = [:]
        for s in stitches {
            guard s.x >= 0, s.y >= 0, s.x < w, s.y < h else { continue }
            cells[s.y * w + s.x] = tmap[s.thread] ?? Int(s.thread)
            stitchTypes[s.kind, default: 0] += 1
        }
        for k in knots {
            guard k.x >= 0, k.y >= 0, k.x < w, k.y < h else { continue }
            cells[k.y * w + k.x] = tmap[k.thread] ?? Int(k.thread)
            stitchTypes["knot", default: 0] += 1
        }

        return SagaDizeResult(w: w, h: h, palette: palette, cells: cells,
                              stitchTypes: stitchTypes, backStitchCount: backCount)
    }

    /// Порядок подблоки-заголовка: tag(4) + u16 + u32(размер); вернуть размер.
    private static func blockSize(_ r: inout ByteReader) throws -> Int {
        _ = try r.u16()
        return Int(try r.u32())
    }

    private static func expectTag(_ r: inout ByteReader, _ tag: String) throws {
        let got = try r.ascii(4)
        guard got == tag else { throw SagaDizeError.corruptData("ожидался блок \(tag), найден \(got)") }
    }

    /// Список запасных символов — точно как в эталоне dize_ref.py (SYMBOLS).
    private static let symbols: [Character] = Array(
        "●■▲◆✚✦✱✿◉□△◇+×abcdefghijklmnopqrstuvwxyz0123456789"
    )

    private static func xorDecode(_ bytes: [UInt8]) -> [UInt8] {
        var out = bytes
        for i in out.indices { out[i] ^= xorKey[i % xorKey.count] }
        return out
    }
}
