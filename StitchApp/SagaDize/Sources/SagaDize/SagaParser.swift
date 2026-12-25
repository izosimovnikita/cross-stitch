import Foundation
import PatternKit

/// Парсер .saga (GalchatSaga, формат Cross Stitch Saga).
/// Порт эталона ref_parse/saga_ref.py:
///  - hoops.xpub: палитра (эталон читает её, а НЕ из каждого hoop-файла);
///  - hoop_*.xpub: base64 -> AES-256-CBC (ключ из ETAG) -> XML;
///  - размеры: атрибуты size_x / size_y у <Properties>;
///  - uid из атрибута uid (не uuid);
///  - backstitch: <line type="back">.
public enum SagaParser {
    private static let key = "i0dLlD2bl3432rMboA6YbTOYiKWtc31n"   // из <ETAG> hoops.xpub
    private static let iv = "00RWpTlqTYwxMKRU"                    // из <ETAGIV> hoops.xpub

    public static func parse(data: Data, name: String?) throws -> SagaDizeResult {
        let zip = try ZipReader(data)
        // Как в Python-эталоне: re.match(r'hoop_.*\.xpub$', n, re.I) — имена начинаются с hoop_.
        let hoopNames = zip.names()
            .filter { $0.lowercased().hasPrefix("hoop_") && $0.lowercased().hasSuffix(".xpub") }
            .sorted()
        guard !hoopNames.isEmpty else { throw SagaDizeError.notAGalchatSaga }

        // --- Палитра из hoops.xpub (тоже зашифрован), id = ColorUID ---
        let hoopsRoot = try XpubXML.parse(decryptEntry(zip, "hoops.xpub"))
        var palette: [StitchColor] = []
        let colorNodes = hoopsRoot.descendants("color")
            .filter { $0.attrs["coloruid"] != nil }
            .sorted { (Int($0.attrs["coloruid"] ?? "") ?? 0) < (Int($1.attrs["coloruid"] ?? "") ?? 0) }
        for c in colorNodes {
            let cc = c.find("concrete_color")
            let number = Int(cc?.attrs["colorid"] ?? "") ?? palette.count + 1
            let hex = cc?.attrs["rgb"] ?? "#000000"
            palette.append(StitchColor(dmcNumber: number, hex: normalizeHex(hex)))
        }
        var tmap: [Int: Int] = [:]
        for (i, c) in colorNodes.enumerated() {
            tmap[Int(c.attrs["coloruid"] ?? "") ?? i] = i
        }

        var w = 0, h = 0
        var backStitch = 0
        var stitchTypes: [String: Int] = [:]
        var stitches: [(x: Int, y: Int, uid: Int)] = []

        for hoop in hoopNames {
            let root = try XpubXML.parse(decryptEntry(zip, hoop))
            if let props = root.descendants("properties").first {
                w = max(w, intAttr(props, "size_x"))
                h = max(h, intAttr(props, "size_y"))
            }
            for b in root.descendants("block") {
                let x2 = Int(((Double(b.attrs["x"] ?? "0") ?? 0) * 2).rounded())
                let y2 = Int(((Double(b.attrs["y"] ?? "0") ?? 0) * 2).rounded())
                let raw = b.attrs["type"] ?? ""
                let t: String
                switch raw {
                case "full_cross": t = "full"
                case "half_cross_right": t = "half_r"
                case "half_cross_left": t = "half_l"
                case "pinch": t = "knot"
                case "petite": t = "petite"
                default: t = "unknown"
                }
                stitchTypes[t, default: 0] += 1
                stitches.append((x2 / 2, y2 / 2, Int(b.attrs["coloruid"] ?? "0") ?? 0))
            }
            backStitch += root.descendants("line").filter { $0.attrs["type"] == "back" }.count
        }

        let cells = [Int?](repeating: nil, count: max(w, 1) * max(h, 1))
        // Проставляем клетки в отдельный мутабельный массив (cells из эталона).
        var mutable = cells
        for s in stitches where s.x >= 0 && s.y >= 0 && s.x < w && s.y < h {
            mutable[s.y * w + s.x] = tmap[s.uid]
        }
        return SagaDizeResult(w: w, h: h, palette: palette, cells: mutable,
                              stitchTypes: stitchTypes, backStitchCount: backStitch)
    }

    // MARK: - Вспомогательное

    private static func decryptEntry(_ zip: ZipReader, _ entry: String) throws -> String {
        let raw = try zip.read(entry)
        let text = String(decoding: raw, as: UTF8.self)
        let compact = text.filter { !$0.isWhitespace }          // base64 может быть с переносами
        guard let ct = Data(base64Encoded: compact) else {
            throw SagaDizeError.decryptionFailed
        }
        let pt = try AES.cbcDecrypt(ct, key: Data(key.utf8), iv: Data(iv.utf8))
        return String(decoding: pt, as: UTF8.self)
    }

    private static func intAttr(_ node: XNode, _ name: String) -> Int {
        Int(node.attrs[name] ?? "") ?? 0
    }
}

