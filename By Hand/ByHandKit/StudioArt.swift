import UIKit

// Parametric paper shapes keep the cut edges sharp. Each part is a loose item.
enum StudioArt {
    static let stars = ["north", "ruby", "nova", "flash", "asterisk", "solar"]
    static let words = ["wordToday", "wordWOW", "wordSmile", "wordLook", "wordDream", "wordLove"]
    static let wordText = ["Today", "WOW!", "Smile", "Look", "Dream", "Love"]
    private static let cache = NSCache<NSString, UIImage>()

    static func image(_ key: String) -> UIImage? {
        if let hit = cache.object(forKey: key as NSString) { return hit }
        let output: UIImage
        if let n = sheetIndex(key) { output = paper(n, tone: nil) }
        else if let n = stars.firstIndex(of: key) { output = star(n) }
        else if let n = words.firstIndex(of: key) {
            output = Lettering.render(wordText[n], face: .cutouts, size: 72, ink: Pigment.choices[(n + 2) % 6])
        } else {
            switch key {
            case "UP": output = Lettering.render("UP!", face: .cutouts, size: 81, ink: .gold)
            case "launchLabel": output = Lettering.render("01   /   LIFTOFF", face: .mono, size: 28, ink: .ocean)
            case "spaceLabel": output = Lettering.render("a sky full of galaxies", face: .script, size: 40, ink: .ivory)
            case "redTape": output = Materials.tape(length: 176, pattern: 1, tone: .coral)
            case "dotTape": output = Materials.tape(length: 150, pattern: 2, tone: .ocean)
            case "printLaunch": output = printFrame("BHlaunch", size: CGSize(width: 474, height: 344))
            case "printDeep": output = printFrame("BHspace", size: CGSize(width: 446, height: 398))
            case "printCamera":
                guard let image = UIImage(named: "BHcamera") else { return nil }
                output = PrintRecipe(finish: .dots, dots: Pigment(0x1C3C72), spacing: 0.23).make(image, width: 270)
            default: return nil
            }
        }
        cache.setObject(output, forKey: key as NSString)
        return output
    }

    private static func printFrame(_ name: String, size: CGSize) -> UIImage {
        Materials.renderer(size).image { ctx in
            Pigment.ivory.ui.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let box = CGRect(x: 10, y: 10, width: size.width - 20, height: size.height - 31)
            if let photo = UIImage(named: name) {
                let factor = max(box.width / photo.size.width, box.height / photo.size.height)
                let width = photo.size.width * factor, height = photo.size.height * factor
                ctx.cgContext.clip(to: box)
                photo.draw(in: CGRect(x: box.midX - width / 2, y: box.midY - height / 2,
                                      width: width, height: height))
            }
        }
    }

    private static func star(_ index: Int) -> UIImage {
        let points = [4, 5, 8, 12, 7, 19][index]
        let color = [0x1747E8, 0xEE2641, 0xFFBB08, 0xFE5EAF, 0x0BB377, 0xFF5218][index]
        let ratios: [CGFloat] = [0.18, 0.36, 0.26, 0.52, 0.24, 0.7]
        let ratio = ratios[index]
        let size = CGSize(width: 208, height: 208)
        return Materials.renderer(size).image { output in
            let c = output.cgContext
            c.translateBy(x: 104, y: 104)
            func burst(_ r: CGFloat, fill: UIColor) {
                let path = UIBezierPath()
                for j in 0..<(points * 2) {
                    let a = CGFloat(j) * .pi / CGFloat(points) - .pi / 2
                    var radius = j.isMultiple(of: 2) ? r : r * ratio
                    if index == 2 && j % 4 == 2 { radius *= 0.69 }
                    let p = CGPoint(x: cos(a) * radius, y: sin(a) * radius)
                    if j == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                path.close()
                fill.setFill()
                path.fill()
            }
            burst(101, fill: Pigment(color).ui)
            if [0, 1, 3].contains(index) {
                burst(72, fill: .white)
                burst(52, fill: Pigment(color).ui)
            }
            if index == 5 {
                Pigment.gold.ui.setFill()
                c.fillEllipse(in: CGRect(x: -54, y: -54, width: 108, height: 108))
                UIColor.black.setFill()
                for x in [CGFloat(-20), CGFloat(10)] { c.fillEllipse(in: CGRect(x: x, y: -24, width: 10, height: 19)) }
                c.setStrokeColor(UIColor.black.cgColor)
                c.setLineWidth(4)
                c.addArc(center: .zero, radius: 29, startAngle: 0.22, endAngle: .pi - 0.22, clockwise: false)
                c.strokePath()
            }
        }
    }
}

// Pattern geometry is independent of the pigment. The white backing is
// composited last, behind the colored artwork, so highlights stay white.
extension StudioArt {
    static func sheetIndex(_ key: String) -> Int? {
        guard key.hasPrefix("sheet"), let number = Int(key.dropFirst(5)),
              Materials.papers.indices.contains(number) else { return nil }
        return number
    }

    static func paper(_ n: Int, tone: Pigment?) -> UIImage {
        let hues = [0xEF284B, 0x075AFF, 0xE92D98, 0x008D72, 0xFFB000, 0x9653EE,
                    0xFF4B14, 0x003DAC, 0xA8DA10]
        let ink = (tone ?? Pigment(hues[n])).ui
        let size = CGSize(width: 326, height: 249)
        let box = CGRect(origin: .zero, size: size)
        return Materials.renderer(size).image { output in
            let c = output.cgContext
            c.setFillColor(ink.cgColor)
            c.setStrokeColor(ink.cgColor)
            switch n {
            case 0, 3:
                let s: CGFloat = n == 0 ? 32 : 16
                let thick: CGFloat = n == 0 ? 16 : 1.5
                c.setAlpha(n == 0 ? 0.72 : 1)
                for i in 0...21 {
                    c.fill(CGRect(x: CGFloat(i) * s, y: 0, width: thick, height: 249))
                    c.fill(CGRect(x: 0, y: CGFloat(i) * s, width: 326, height: thick))
                }
                c.setAlpha(1)
            case 1:
                for i in -9...13 {
                    let x = CGFloat(i) * 27
                    c.move(to: CGPoint(x: x, y: 0))
                    c.addLine(to: CGPoint(x: x + 180, y: 249))
                }
                c.setLineWidth(11)
                c.strokePath()
            case 2:
                for y in 0...9 {
                    for x in 0...12 {
                        c.fillEllipse(in: CGRect(x: CGFloat(29 * x + y % 2 * 14),
                                                 y: CGFloat(y * 29), width: 13, height: 13))
                    }
                }
            case 4:
                for y in 0...9 {
                    for x in 0...12 where (x + y).isMultiple(of: 2) {
                        c.fill(CGRect(x: CGFloat(x * 28), y: CGFloat(y * 28), width: 28, height: 28))
                    }
                }
            case 5:
                for line in -1...10 {
                    for x in 0...163 {
                        let p = CGPoint(x: CGFloat(x * 2), y: CGFloat(line * 28) + sin(CGFloat(x) / 6) * 7)
                        if x == 0 { c.move(to: p) } else { c.addLine(to: p) }
                    }
                }
                c.setLineWidth(10)
                c.strokePath()
            default: c.fill(box)
            }
            // The paper texture is confined to the printed portion.
            UIImage(named: "BHpaper")?.draw(in: box, blendMode: .sourceAtop, alpha: 0.055)
            c.setBlendMode(.destinationOver)
            c.setFillColor(UIColor.white.cgColor)
            c.fill(box)
        }
    }
}
