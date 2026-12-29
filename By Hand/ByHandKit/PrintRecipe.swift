import CoreImage
import UIKit

enum Finish: String, CaseIterable { case original = "Original", dots = "Halftone", wash = "Color wash" }
enum Film: String, CaseIterable { case clean = "None", instant = "Vintage", negative = "Film", noir = "Noir" }

struct PrintRecipe {
    var film: Film = .clean
    var finish: Finish = .original
    var wash: Pigment = .coral
    var dots: Pigment = .ocean
    var strength = 1.0
    var spacing = 0.5
    var wear = 0.0

    func make(_ image: UIImage, width: CGFloat) -> UIImage {
        let scale = width / max(1, max(image.size.width, image.size.height))
        let size = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
        let frame = CGRect(origin: .zero, size: size)
        let base = Materials.renderer(size).image { _ in image.draw(in: frame) }
        guard let cg = base.cgImage else { return base }
        let original = CIImage(cgImage: cg)
        var output = original
        switch film {
        case .clean: break
        case .instant: output = output.applyingFilter("CIPhotoEffectInstant")
        case .negative:
            output = output.applyingFilter("CIPhotoEffectTransfer")
                .applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: 0.83, kCIInputRadiusKey: 1.5])
        case .noir: output = output.applyingFilter("CIPhotoEffectNoir")
        }
        switch finish {
        case .original: break
        case .dots:
            output = output.applyingFilter("CIDotScreen", parameters: [
                "inputWidth": 4 + 18 * spacing, "inputAngle": 0.43, "inputSharpness": 0.82
            ])
            output = Materials.tintImage(output, tone: dots)
        case .wash:
            output = Materials.tintImage(output, tone: wash, strength: strength)
        }
        if wear > 0, let noise = CIFilter(name: "CIRandomGenerator")?.outputImage {
            let grain = noise.cropped(to: original.extent)
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
            let texture = grain.applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: output])
            output = output.applyingFilter("CIDissolveTransition", parameters: [
                kCIInputTargetImageKey: texture, kCIInputTimeKey: wear * 0.65
            ])
        }
        guard let pixels = Materials.context.createCGImage(output, from: original.extent) else { return base }
        let result = UIImage(cgImage: pixels, scale: 2, orientation: .up)
        return Materials.renderer(size).image { render in
            result.draw(in: frame)
            if wear > 0 { imperfections(render.cgContext, size) }
            base.draw(in: frame, blendMode: .destinationIn, alpha: 1)
        }
    }

    // Stable positions prevent the spots and scratches jumping while adjusting a filter.
    private func imperfections(_ ctx: CGContext, _ size: CGSize) {
        ctx.setBlendMode(.screen)
        ctx.setFillColor(UIColor(white: 1, alpha: CGFloat(wear) * 0.65).cgColor)
        var seed: UInt64 = 1417
        func unit() -> CGFloat {
            seed = 6364136223846793005 &* seed &+ 1
            return CGFloat(seed >> 44) / 1048576
        }
        for _ in 0..<Int(190 * wear) {
            let d = 0.4 + unit() * 1.2
            ctx.fillEllipse(in: CGRect(x: size.width * unit(), y: size.height * unit(), width: d, height: d))
        }
        ctx.setStrokeColor(UIColor(white: 1, alpha: CGFloat(wear) * 0.39).cgColor)
        ctx.setLineWidth(0.65)
        for x in [size.width * 0.14, size.width * 0.82] {
            ctx.move(to: CGPoint(x: x, y: size.height * 0.15))
            ctx.addLine(to: CGPoint(x: x + 1.5, y: size.height * 0.91))
        }
        ctx.strokePath()
    }
}
