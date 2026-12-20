import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

/// Render at integer module scale with an explicit four-module quiet zone.
public enum PairingImage {
    public static func generate(_ code: String) -> CGImage? {
        let generator = CIFilter.qrCodeGenerator()
        generator.message = Data(code.utf8)
        generator.correctionLevel = "M"
        guard let source = generator.outputImage else { return nil }
        let paper = CIImage(color: .white).cropped(to: source.extent.insetBy(dx: -4, dy: -4))
        let output = source.composited(over: paper).transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        return CIContext().createCGImage(output, from: output.extent)
    }
}
