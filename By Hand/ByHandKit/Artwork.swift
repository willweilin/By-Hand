import SwiftUI
import CoreImage
import PencilKit

extension Pigment {
    var ui: UIColor {
        UIColor(red: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    var color: Color { Color(uiColor: ui) }
    var contrast: UIColor {
        let r = (hex >> 16) & 255, g = (hex >> 8) & 255, b = hex & 255
        return (r * 299 + g * 587 + b * 114) > 154000 ? .black : .white
    }
    init(_ color: Color) { self.init(UIColor(color)) }
    init(_ color: UIColor) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
        self.init((byte(r) << 16) | (byte(g) << 8) | byte(b))
    }
}

// All views, page turns and exports share this rendering pipeline.
extension Materials {
    private static let blank = renderer(CGSize(width: 2, height: 2)).image { _ in }
    private static let images = NSCache<NSString, UIImage>()

    private static func cached(_ key: String, make: () -> UIImage) -> UIImage {
        if let old = images.object(forKey: key as NSString) { return old }
        let image = make()
        images.totalCostLimit = 48 * 1024 * 1024
        let cost = (image.cgImage?.bytesPerRow ?? 0) * (image.cgImage?.height ?? 0)
        images.setObject(image, forKey: key as NSString, cost: cost)
        return image
    }

    // Preserve dark detail and paper texture. Tinting never rewrites the original PNG.
    static func artwork(_ item: Piece) -> UIImage? {
        if item.isLooseInk { return blank }
        guard let source = load(item.image) else { return nil }
        guard item.wash != nil || item.isDecal == true else { return source }
        let key = "\(item.image)-\(item.wash?.hex ?? -1)-\(item.isDecal == true)"
        return cached(key) {
            var result = source
            if let color = item.wash {
                if item.image.hasPrefix("BHsheet"), let n = StudioArt.sheetIndex(String(item.image.dropFirst(2))) {
                    result = StudioArt.paper(n, tone: color)
                } else if let pattern = item.tapePattern, let cg = source.cgImage {
                    // Render at original scale, then keep the two torn ends of this strip.
                    let size = CGSize(width: CGFloat(cg.width) / 2, height: CGFloat(cg.height) / 2)
                    let rect = CGRect(origin: .zero, size: size)
                    result = renderer(size).image { _ in
                        tape(length: size.width, pattern: pattern, tone: color, torn: false).draw(in: rect)
                        source.draw(in: rect, blendMode: .destinationIn, alpha: 1)
                    }
                } else {
                    result = wash(source, with: color, kind: item.label)
                }
            }
            if item.isDecal == true { result = outlined(result) }
            return result
        }
    }

    static func tapeSample(_ pattern: Int, tone: Pigment?) -> UIImage {
        cached("roll/\(pattern)/\(tone?.hex ?? -1)") {
            tape(length: pattern == 1 ? 84 : (pattern == 4 ? 120 : 114), pattern: pattern, tone: tone, torn: false)
        }
    }

    // The light endpoint is white. No color layer sits on top of a white pixel.
    // The soft gray ramp keeps texture and makes tints consistent across hue families.
    static func tintImage(_ input: CIImage, tone: Pigment, strength: Double = 1) -> CIImage {
        let ink = CIColor(cgColor: tone.ui.cgColor)
        let white = CIColor(red: 1, green: 1, blue: 1)
        let mapped = input.applyingFilter("CIFalseColor", parameters: [
            "inputColor0": ink, "inputColor1": white
        ])
        if strength >= 1 { return mapped }
        return input.applyingFilter("CIDissolveTransition", parameters: [
            kCIInputTargetImageKey: mapped, kCIInputTimeKey: strength
        ])
    }

    private static func wash(_ original: UIImage, with tone: Pigment, kind: String) -> UIImage {
        guard let source = original.cgImage else { return original }
        let image = CIImage(cgImage: source)
        if kind == "Note" || kind == "Drawing" {
            let size = original.size
            return renderer(size, scale: original.scale).image { draw in
                let rect = CGRect(origin: .zero, size: size)
                original.draw(in: rect)
                draw.cgContext.setBlendMode(.sourceAtop)
                tone.ui.setFill()
                draw.cgContext.fill(rect)
            }
        }
        if kind == "Paper" {
            // Older and torn stock contains raster artwork. Map pigment density
            // to the new ink, keeping paper white and the original cut edge.
            let coverage = image.applyingFilter("CIMinimumComponent")
                .applyingFilter("CIColorControls", parameters: ["inputContrast": 1.8, "inputBrightness": -0.33])
                .applyingFilter("CIColorClamp")
            let tinted = tintImage(coverage, tone: tone)
                .applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: image])
            if let cg = context.createCGImage(tinted, from: image.extent) {
                return UIImage(cgImage: cg, scale: original.scale, orientation: .up)
            }
        }
        let contrast = 1.22
        let light = image.applyingFilter("CIColorControls", parameters: [
            "inputSaturation": 0, "inputContrast": contrast
        ])
        let output = tintImage(light, tone: tone)
        guard let cg = context.createCGImage(output, from: image.extent) else { return original }
        return UIImage(cgImage: cg, scale: original.scale, orientation: .up)
    }

    // Dilate the alpha channel on a padded canvas to follow transparent edges.
    // Padding keeps a complete white keyline even on rectangular photographs.
    static func outlined(_ original: UIImage) -> UIImage {
        guard let cg = original.cgImage else { return original }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let radius = max(2, (min(w, h) * 0.038).rounded())
        let art = CIImage(cgImage: cg)
        let area = art.extent.insetBy(dx: -radius - 2, dy: -radius - 2)
        let clear = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: area)
        let alpha = art.composited(over: clear)
            .applyingFilter("CIMorphologyMaximum", parameters: ["inputRadius": radius])
            .cropped(to: area)
        let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: area)
        let stroke = white.applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: alpha])
        let composite = art.composited(over: stroke)
        guard let result = context.createCGImage(composite, from: area) else { return original }
        return UIImage(cgImage: result, scale: original.scale, orientation: .up)
    }

    // A transparent preview is disposable. The stored layer is always PKDrawing data.
    private static let inkImages = NSCache<NSData, UIImage>()

    static func inkImage(_ layer: InkLayer) -> UIImage? {
        let key = layer.data as NSData
        if let cached = inkImages.object(forKey: key), cached.size == layer.size { return cached }
        guard let ink = try? PKDrawing(data: layer.data) else { return nil }
        let image = ink.image(from: CGRect(origin: .zero, size: layer.size), scale: 2)
        inkImages.totalCostLimit = 32 * 1024 * 1024
        let pixels = Int(layer.size.width * layer.size.height * 16)
        inkImages.setObject(image, forKey: key, cost: pixels)
        return image
    }

    static func preview(_ piece: Piece) -> UIImage? {
        guard let image = artwork(piece) else { return nil }
        guard let ink = piece.drawing, let overlay = inkImage(ink) else { return image }
        return renderer(piece.size).image { _ in
            let rect = CGRect(origin: .zero, size: piece.size)
            image.draw(in: rect)
            overlay.draw(in: rect)
        }
    }

    static func background(_ page: Leaf, title: String) -> UIImage {
        let cloth = page.jacket
        let paper = load("BHpaper") ?? UIImage()
        guard page.paper != nil || cloth != nil else { return paper }
        let key = "page/\(page.paper?.hex ?? -1)/\(String(describing: cloth))/\(title)"
        return cached(key) {
            renderer(pageSize).image { draw in
                let box = CGRect(origin: .zero, size: pageSize)
                let tone = page.paper ?? .ivory
                tone.ui.setFill()
                draw.fill(box)
                if cloth?.finish != .plain {
                    paper.draw(in: box, blendMode: .multiply, alpha: 0.72)
                }
                guard let style = cloth else { return }
                let ink = style.titleColor?.ui ?? tone.contrast
                let edge = UIBezierPath(roundedRect: box.insetBy(dx: 24, dy: 24), cornerRadius: 10)
                if style.finish != .plain {
                    ink.withAlphaComponent(0.48).setStroke()
                    edge.lineWidth = style.finish == .cloth ? 1.5 : 3
                    if style.finish == .cloth { edge.setLineDash([6, 5], count: 2, phase: 0) }
                    edge.stroke()
                    if style.finish == .framed {
                        UIBezierPath(rect: box.insetBy(dx: 34, dy: 34)).stroke()
                    }
                }
                if style.showTitle {
                    let lettering = Pigment(ink)
                    Lettering.draw(title, face: style.titleStyle ?? .editorial, size: style.titleSize ?? 48,
                                   ink: lettering, in: CGRect(x: 43, y: 65, width: 514, height: 158))
                    Lettering.draw(style.subtitle, face: style.subtitleStyle ?? .modern, size: style.subtitleSize ?? 24,
                                   ink: lettering, in: CGRect(x: 48, y: 222, width: 504, height: 86))
                }
            }
        }
    }

    static func pageImage(_ leaf: Leaf, title: String, scale: CGFloat) throws -> UIImage {
        let rect = CGRect(origin: .zero, size: pageSize)
        let drawing = try leaf.ink.map { try PKDrawing(data: $0) }
        let pieces = try leaf.items.map { item -> (Piece, UIImage, UIImage?) in
            guard let image = artwork(item) else { throw CocoaError(.fileReadCorruptFile) }
            let ink = try item.drawing.map { try $0.localDrawing(at: item.size) }
            let overlay = ink?.image(from: CGRect(origin: .zero, size: item.size), scale: scale)
            return (item, image, overlay)
        }
        return renderer(pageSize, scale: scale).image { output in
            let c = output.cgContext
            background(leaf, title: title).draw(in: rect)
            drawing?.image(from: rect, scale: scale).draw(in: rect)
            for (item, image, overlay) in pieces {
                c.saveGState()
                c.translateBy(x: item.center.x, y: item.center.y)
                c.rotate(by: item.angle)
                if item.castsShadow {
                    c.setShadow(offset: CGSize(width: 1, height: item.fixed ? 1 : 3), blur: item.fixed ? 2 : 5,
                                color: UIColor.black.withAlphaComponent(0.26).cgColor)
                }
                let s = item.size
                let box = CGRect(x: -s.width/2, y: -s.height/2, width: s.width, height: s.height)
                image.draw(in: box, blendMode: .normal, alpha: CGFloat(item.opacity))
                c.setShadow(offset: .zero, blur: 0, color: nil)
                overlay?.draw(in: box)
                c.restoreGState()
            }
        }
    }

    static func render(_ leaf: Leaf, title: String) throws -> Data {
        let image = try pageImage(leaf, title: title, scale: 2)
        guard let data = image.pngData() else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
}
