import CoreGraphics
import Foundation
import GlideCore
import XCTest

final class MatTests: XCTestCase {
    /// Render the checked-in PDF itself. These are synthetic views, with
    /// fresh edges entering the camera field of view for every translation.
    func testPrintedTextureAtMultipleScales() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("docs/DeskGlide-Mat.pdf")
        let pdf = try XCTUnwrap(CGPDFDocument(url as CFURL))
        XCTAssertEqual(pdf.numberOfPages, 1)
        let page = try XCTUnwrap(pdf.page(at: 1))
        XCTAssertEqual(page.getBoxRect(.mediaBox).size, CGSize(width: 612, height: 792))

        let n = Luma.side
        func crop(center: CGPoint, mm: Double, dx: Int = 0, dy: Int = 0) throws -> Luma {
            var pixels = [UInt8](repeating: 255, count: n * n)
            let scale = Double(n) * 25.4 / (mm * 72)
            try pixels.withUnsafeMutableBytes { bytes in
                let g = try XCTUnwrap(
                    CGContext(
                        data: bytes.baseAddress, width: n, height: n, bitsPerComponent: 8,
                        bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(),
                        bitmapInfo: CGImageAlphaInfo.none.rawValue))
                g.translateBy(x: CGFloat(n / 2 + dx), y: CGFloat(n / 2 - dy))
                g.scaleBy(x: scale, y: scale)
                g.translateBy(x: -center.x, y: -center.y)
                g.drawPDFPage(page)
            }
            return try XCTUnwrap(Luma(pixels))
        }

        for field in [24.0, 45, 70, 100] {
            for center in [CGPoint(x: 238, y: 308), CGPoint(x: 392, y: 530)] {
                let first = try crop(center: center, mm: field)
                for (x, y) in [(0, 0), (7, -5), (-14, 16)] {
                    let second = try crop(center: center, mm: field, dx: x, dy: y)
                    let flow = first.flow(to: second)
                    XCTAssertEqual(flow.issue, .none, "\(field) mm field")
                    XCTAssertEqual(flow.shift.x, Double(x), accuracy: 0.35)
                    XCTAssertEqual(flow.shift.y, Double(y), accuracy: 0.35)
                }
            }
        }
    }
}
