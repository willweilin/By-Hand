import UIKit
import CoreImage

enum Materials {
    static let folder = URL.applicationSupportDirectory.appendingPathComponent("ByHandV1", isDirectory: true)
    static let colors: [UIColor] = [
        UIColor(red: 0.08, green: 0.26, blue: 0.57, alpha: 1), .black,
        UIColor(red: 0.82, green: 0.24, blue: 0.12, alpha: 1), .systemOrange,
        UIColor(red: 0.13, green: 0.36, blue: 0.26, alpha: 1), .systemPurple
    ]
    static let inkNames = ["Cobalt", "Black", "Vermilion", "Ochre", "Forest", "Violet"]
    static let stickers = ["smile", "disc", "star", "flower", "wave", "gull"]
    static let rolls = ["Wide stripe", "Gingham", "Polka dot", "Solid", "Fine stripe"]
    static let rollDefaults = [Pigment(0x039981), Pigment(0xED2447), Pigment(0x305BFF),
                               Pigment(0xFFBD09), Pigment(0xAC47F5)]
    static let papers = ["Picnic", "Azure", "Berry", "Graph", "Citrus", "Lilac", "Flame", "Marine", "Lime"]
    private static let cache = NSCache<NSString, UIImage>()
    private static let masks = NSCache<NSString, AlphaMap>()
    static let context = CIContext()

    static func renderer(_ size: CGSize, scale: CGFloat = 2) -> UIGraphicsImageRenderer {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format)
    }

    static func load(_ name: String) -> UIImage? {
        if name.hasPrefix("BH") {
            let key = String(name.dropFirst(2))
            return StudioArt.image(key) ?? UIImage(named: name)
        }
        if let cached = cache.object(forKey: name as NSString) { return cached }
        guard name.hasSuffix(".png"), UUID(uuidString: String(name.dropLast(4))) != nil,
              let image = UIImage(contentsOfFile: folder.appendingPathComponent(name).path)
        else { return nil }
        cache.countLimit = 40
        cache.setObject(image, forKey: name as NSString)
        return image
    }

    // The artwork is immutable. Moving an item only changes a few numbers in the book.
    static func save(_ image: UIImage) throws -> String {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = UUID().uuidString + ".png"
        guard let png = image.pngData() else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: folder.appendingPathComponent(name), options: .atomic)
        cache.countLimit = 40
        cache.setObject(image, forKey: name as NSString)
        return name
    }

    // The reusable image and its editable ink have separate files.
    private static var stickerInkCache = [String: InkLayer]()
    static func saveStickerInk(_ ink: InkLayer, name: String) throws {
        let bytes = try PropertyListEncoder().encode(ink)
        try bytes.write(to: folder.appendingPathComponent(name + ".ink"), options: .atomic)
        stickerInkCache[name] = ink
    }
    static func stickerInk(_ name: String) -> InkLayer? {
        if let cached = stickerInkCache[name] { return cached }
        guard UUID(uuidString: String(name.dropLast(4))) != nil,
              let data = try? Data(contentsOf: folder.appendingPathComponent(name + ".ink")),
              let layer = try? PropertyListDecoder().decode(InkLayer.self, from: data) else { return nil }
        stickerInkCache[name] = layer
        return layer
    }

    // MARK: - Hit testing and complementary cuts

    static func mask(_ item: Piece) -> AlphaMap? {
        if item.isLooseInk {
            guard let layer = item.drawing, let image = inkImage(layer) else { return nil }
            return AlphaMap(image)
        }
        let name = item.image + (item.isDecal == true ? "/decal" : "")
        if let m = masks.object(forKey: name as NSString) { return m }
        guard let image = artwork(item), let m = AlphaMap(image) else { return nil }
        masks.countLimit = 24
        masks.setObject(m, forKey: name as NSString)
        return m
    }

    static func hit(_ piece: Piece, point: CGPoint, tolerance: CGFloat = 0) -> Bool {
        let p = piece.local(point)
        let rect = CGRect(origin: .zero, size: piece.size).insetBy(dx: -tolerance, dy: -tolerance)
        guard rect.contains(p) else { return false }
        if piece.label == "Note" { return true }
        guard let m = mask(piece) else { return false }
        if m.contains(p, piece.size) { return true }
        return tolerance > 0 && m.ring(p, piece.size, tolerance, lookingForInk: true)
    }

    static func split(_ item: Piece, points: [CGPoint], tear: Bool,
                      tolerance: CGFloat) throws -> [Piece]? {
        guard let image = artwork(item), let alpha = mask(item),
              let a = points.first, let b = points.last else { return nil }
        let size = item.size
        for p in [a, b] where alpha.contains(p, size) {
            guard alpha.ring(p, size, tolerance, lookingForInk: false) else { return nil }
        }
        guard let seam = Seam.build(points, size: size,
                                    seed: UInt64.random(in: 1...UInt64.max), roughen: tear) else { return nil }
        let rect = CGRect(origin: .zero, size: size)
        let path = CGMutablePath()
        path.addLines(between: seam.outline)
        path.closeSubpath()
        var output: [(UIImage, CGRect)] = []
        for other in [false, true] {
            let side = renderer(size).image { drawing in
                let c = drawing.cgContext
                c.addPath(path)
                if other { c.addRect(rect.insetBy(dx: -2, dy: -2)) }
                c.clip(using: .evenOdd)
                image.draw(in: rect)
                if tear {
                    c.setBlendMode(.sourceAtop)
                    c.setLineCap(.round)
                    c.setLineJoin(.round)
                    c.setStrokeColor(UIColor(red: 1, green: 0.97, blue: 0.91, alpha: 0.93).cgColor)
                    c.setLineWidth(4.4)
                    c.addLines(between: seam.fibers)
                    c.strokePath()
                    c.setLineWidth(1.1)
                    for (i, p) in seam.fibers.enumerated() where i % 3 == 1 {
                        c.move(to: p)
                        c.addLine(to: p.shifted(CGFloat(i % 7)-3, CGFloat(i % 9)-4))
                    }
                    c.strokePath()
                }
            }
            guard let map = AlphaMap(side), let box = map.bounds,
                  let cg = side.cgImage?.cropping(to: box) else { return nil }
            let region = CGRect(x: box.minX/2, y: box.minY/2, width: box.width/2, height: box.height/2)
            output.append((UIImage(cgImage: cg, scale: 2, orientation: .up), region))
        }
        let centers = output.map { item.onPage(CGPoint(x: $0.1.midX, y: $0.1.midY)) }
        let d = centers[0].distance(to: centers[1])
        let dx = d > 0.1 ? (centers[0].x-centers[1].x)/d : 0
        let dy = d > 0.1 ? (centers[0].y-centers[1].y)/d : 1
        var parts: [Piece] = []
        for i in 0...1 {
            let delta: CGFloat = i == 0 ? 15 : -15
            let center = centers[i].shifted(delta*dx, delta*dy)
            let s = output[i].1.size
            var piece = Piece(try save(output[i].0), item.label, center.x, center.y, s.width, s.height, item.degrees)
            if let ink = item.drawing {
                let seamMask = path.normalized(using: .evenOdd)
                piece.drawing = try ink.fragment(in: output[i].1, originalSize: size,
                                                 inside: seamMask, remainder: i == 1)
            }
            piece.constrain()
            parts.append(piece)
        }
        return parts
    }

    // MARK: - Tape and notes

    static func tape(length: CGFloat, pattern: Int, tone: Pigment? = nil, torn: Bool = true) -> UIImage {
        let w = max(34, length), h: CGFloat = 43
        let size = CGSize(width: w, height: h)
        return renderer(size).image { draw in
            let c = draw.cgContext
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 4, y: 0))
            path.addLine(to: CGPoint(x: w-4, y: 0))
            for y in stride(from: 1, through: 43, by: 2) {
                path.addLine(to: CGPoint(x: w-CGFloat.random(in: 0.5...6), y: CGFloat(y)))
            }
            path.addLine(to: CGPoint(x: 4, y: h))
            for y in stride(from: 42, through: 0, by: -2) {
                path.addLine(to: CGPoint(x: CGFloat.random(in: 0.5...6), y: CGFloat(y)))
            }
            path.close()
            if torn { path.addClip() }
            let frame = CGRect(origin: .zero, size: size)
            UIColor.white.setFill()
            draw.fill(frame)
            let color = (tone ?? rollDefaults[pattern]).ui
            switch pattern {
            case 0, 4:
                c.setStrokeColor(color.cgColor)
                c.setLineWidth(pattern == 0 ? 9 : 4)
                for i in stride(from: 0, through: Int(w)+50, by: pattern == 0 ? 19 : 12) {
                    c.move(to: CGPoint(x: CGFloat(i), y: 0))
                    c.addLine(to: CGPoint(x: CGFloat(i)-32, y: h))
                }
                c.strokePath()
            case 1:
                color.withAlphaComponent(0.63).setFill()
                for x in stride(from: 0, through: Int(w), by: 14) {
                    draw.fill(CGRect(x: CGFloat(x), y: 0, width: 6.5, height: h))
                }
                for y in stride(from: 0, through: 43, by: 14) {
                    draw.fill(CGRect(x: 0, y: CGFloat(y), width: w, height: 6.5))
                }
            case 2:
                color.setFill()
                for x in stride(from: 0, through: Int(w), by: 19) {
                    for j in 0...2 {
                        c.fillEllipse(in: CGRect(x: CGFloat(x+9*(j%2)), y: CGFloat(j*15+2), width: 8, height: 8))
                    }
                }
            default:
                color.setFill()
                draw.fill(frame)
            }
            load("BHpaper")?.draw(in: CGRect(x: 0, y: 0, width: 770, height: 240), blendMode: .multiply, alpha: 0.33)
        }
    }
}
