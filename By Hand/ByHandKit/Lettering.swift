import UIKit
import SwiftUI

extension LetterStyle {
    func font(_ size: CGFloat) -> UIFont {
        let system = UIFont.systemFont(ofSize: size, weight: .medium)
        switch self {
        case .editorial:
            let bold = UIFont.boldSystemFont(ofSize: size)
            return UIFont(descriptor: bold.fontDescriptor.withDesign(.serif) ?? bold.fontDescriptor, size: size)
        case .modern: return system
        case .mono: return UIFont(name: "AmericanTypewriter", size: size) ?? .monospacedSystemFont(ofSize: size, weight: .medium)
        case .script: return UIFont(name: "Noteworthy-Bold", size: size) ?? .italicSystemFont(ofSize: size)
        case .poster: return UIFont(name: "AvenirNextCondensed-Heavy", size: size) ?? .systemFont(ofSize: size, weight: .black)
        case .cutouts: return .boldSystemFont(ofSize: size)
        }
    }
}

enum Lettering {
    static func render(_ text: String, face: LetterStyle, size: Double, ink: Pigment) -> UIImage {
        let point = CGFloat(size)
        if face == .cutouts { return cutouts(text, size: point, ink: ink) }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byCharWrapping
        let attributes: [NSAttributedString.Key: Any] = [
            .font: face.font(point), .foregroundColor: ink.ui, .paragraphStyle: style
        ]
        let options: NSStringDrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let bounds = (text as NSString).boundingRect(with: CGSize(width: 510, height: 3200),
            options: options, attributes: attributes, context: nil)
        let canvas = CGSize(width: ceil(bounds.width) + 20, height: ceil(bounds.height) + 16)
        return Materials.renderer(canvas).image { _ in
            (text as NSString).draw(with: CGRect(x: 10, y: 8, width: 510, height: canvas.height - 8),
                                    options: options, attributes: attributes, context: nil)
        }
    }

    // The same word always has the same ragged edges, tile positions and type choices.
    private static func cutouts(_ text: String, size: CGFloat, ink: Pigment) -> UIImage {
        let palette: [Pigment] = [ink, .ivory, Pigment(0xF03A54), Pigment(0xFF8BC6), Pigment(0xFFCA00), Pigment(0x0FA074), Pigment(0x35CBEA), Pigment(0x1C1920)]
        let fonts = ["Georgia-Bold", "HelveticaNeue-CondensedBlack", "AmericanTypewriter-Bold",
                     "AvenirNext-Heavy", "TimesNewRomanPS-BoldItalicMT", "Courier-Bold"]
        let tile = size * 0.86
        let step = size * 1.30
        let columns = max(1, Int(510 / tile))
        var letters: [(String, Int, Int, Int)] = []
        var row = 0, col = 0, width = 0
        for (i, c) in text.prefix(100).enumerated() {
            if c == "\n" || col == columns { row += 1; col = 0 }
            if row >= 14 { break }
            if c == "\n" { continue }
            if !c.isWhitespace { letters.append((String(c), i, col, row)) }
            col += 1
            width = max(width, col)
        }
        let canvas = CGSize(width: tile * CGFloat(width) + size * 0.4, height: step * CGFloat(row+1) + size * 0.25)
        return Materials.renderer(canvas).image { output in
            let ctx = output.cgContext
            for (letter, i, column, line) in letters {
                ctx.saveGState()
                let offset = CGFloat((i * 17) % 7 - 3) * size * 0.018
                ctx.translateBy(x: size * 0.20 + (CGFloat(column) + 0.5) * tile,
                                y: (CGFloat(line) + 0.59) * step + offset)
                ctx.rotate(by: CGFloat((i * 11 + 5) % 17 - 8) * .pi / 180)
                let paper = palette[i % palette.count]
                let x = tile * 0.48, y = size * 0.56
                let path = UIBezierPath()
                path.move(to: CGPoint(x: -x, y: -y + offset))
                path.addLine(to: CGPoint(x: x, y: -y))
                path.addLine(to: CGPoint(x: x - offset, y: y))
                path.addLine(to: CGPoint(x: -x, y: y - offset))
                path.close()
                paper.ui.setFill()
                path.fill()
                let face = UIFont(name: fonts[i % fonts.count], size: size) ?? .boldSystemFont(ofSize: size)
                let glyph = letter as NSString
                let amount = glyph.size(withAttributes: [.font: face])
                let factor = min(1, tile * 0.88 / max(1, amount.width))
                ctx.scaleBy(x: factor, y: factor)
                glyph.draw(at: CGPoint(x: -amount.width / 2, y: -amount.height / 2),
                           withAttributes: [.font: face, .foregroundColor: paper.contrast])
                ctx.restoreGState()
            }
        }
    }

    static func draw(_ text: String, face: LetterStyle, size: Double, ink: Pigment, in slot: CGRect) {
        guard !text.isEmpty else { return }
        let art = render(text, face: face, size: size, ink: ink)
        let ratio = min(1, slot.width / art.size.width, slot.height / art.size.height)
        let w = art.size.width * ratio, h = art.size.height * ratio
        art.draw(in: CGRect(x: slot.midX - w / 2, y: slot.midY - h / 2, width: w, height: h))
    }
}

struct TypeControls: View {
    @Binding var face: LetterStyle
    @Binding var size: Double

    var body: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(LetterStyle.allCases, id: \.self) { choice in
                        Button { face = choice } label: {
                            Text(choice.rawValue).font(Font(choice.font(17)))
                                .padding(.horizontal, 14).frame(height: 44)
                                .foregroundStyle(face == choice ? Color.white : .primary)
                                .background(face == choice ? Chrome.accent : Color.primary.opacity(0.06), in: Capsule())
                        }
                    }
                }
            }.deskPress()
            HStack(spacing: 14) {
                Image(systemName: "textformat.size")
                Slider(value: $size, in: 14...88, step: 1).accessibilityLabel("Letter size")
                Text("\(Int(size)) pt").font(.subheadline.monospacedDigit()).frame(width: 52)
            }
        }
    }
}
