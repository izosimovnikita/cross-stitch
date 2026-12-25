
import XCTest
@testable import PDFPattern

final class PDFPatternTests: XCTestCase {
    func testPlaceholder() {
        // Пока модуль в разработке — базовый smoke-тест импорта пакета.
        XCTAssertNotNil(PixelBuffer(width: 2, height: 2, data: [0,0,0,255]))
    }
}
