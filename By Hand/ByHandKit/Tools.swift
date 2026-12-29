import SwiftUI

struct Pegboard: View {
    @ObservedObject var desk: DeskStore
    let layout: DeskLayout
    @Binding var pull: StripPreview?
    let pushed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let gap = (layout.book.minX + layout.railWidth)/2
        let x = layout.book.minX - min(gap/1.5, layout.railWidth/2 + 14)
        let y = layout.book.midY
        ZStack {
            writing.frame(width: layout.railWidth, height: layout.book.height)
                .position(x: x, y: y)
                .offset(x: pushed && !reduced ? -2 * x : 0)
            supplies.frame(width: layout.railWidth, height: layout.book.height)
                .position(x: layout.size.width-x, y: y)
                .offset(x: pushed && !reduced ? 2 * x : 0)
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .opacity(pushed ? 0 : 1).allowsHitTesting(!pushed)
        .animation(reduced ? nil : Chrome.spring, value: pushed)
    }

    private var writing: some View {
        let h = layout.book.height
        let w = layout.railWidth
        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach([PenKind.pencil, .pen, .marker, .brush], id: \.self) { kind in
                    Button { desk.setPen(kind) } label: {
                        Image(kind.image).resizable().scaledToFit()
                            // The marker asset includes transparent margins around the nib.
                            .frame(width: kind == .marker ? w * 0.75 : w * 0.22,
                                   height: h * 0.51, alignment: .bottom)
                            .rotationEffect(.degrees(kind == .pencil ? -3 : (kind == .brush ? 3 : 0)))
                            .offset(y: desk.mode == .ink && desk.pen == kind ? -19 : 0)
                            .frame(width: w*0.25, height: h*0.55)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(kind.rawValue)
                }
            }
            .shadow(color: .black.opacity(0.55), radius: 4, x: 3, y: 5)
            Spacer(minLength: 6)
            Image("BHpalette").resizable()
                .frame(width: min(w*0.76, h*0.18), height: min(w*1.29, h*0.3))
                .shadow(color: .black.opacity(0.42), radius: 5, x: 3, y: 5)
                .overlay {
                    VStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { row in
                            HStack(spacing: 0) {
                                ForEach(0..<2, id: \.self) { col in
                                    let i = row*2 + col
                                    Button {
                                        if desk.pen == .eraser { desk.pen = .pen }
                                        desk.color = Pigment(Materials.colors[i])
                                        desk.tool(.ink)
                                    } label: {
                                        Color.clear.contentShape(Rectangle())
                                    }.accessibilityLabel(Materials.inkNames[i])
                                }
                            }
                        }
                    }
                }
                .rotationEffect(.degrees(-4))
                .overlay(alignment: .top) {
                    if desk.mode == .ink && desk.pen != .eraser {
                        Text("Tap a color")
                            .font(.caption2.weight(.medium)).foregroundStyle(.primary)
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .liquid(interactive: false).fixedSize()
                            .offset(y: -30).allowsHitTesting(false)
                    }
                }
            Spacer(minLength: 4)
            Button { desk.setPen(.eraser) } label: {
                Image("BHerase").resizable().scaledToFit()
                    .frame(width: w * 0.72, height: h * 0.079)
                    .shadow(color: .black.opacity(0.42), radius: 4, x: 3, y: 5)
                    .rotationEffect(.degrees(-6))
                    .frame(minHeight: 38)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Erase ink")
            Spacer(minLength: 0)
        }.deskPress()
    }

    private var supplies: some View {
        let h = layout.book.height
        let w = layout.railWidth
        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            Button { desk.tool(.cut) } label: {
                Image("BHscissors").resizable().scaledToFit().frame(width: w*0.73, height: h*0.235)
                    .scaleEffect(x: 1.18, y: 1)
                    .rotationEffect(.degrees(9)).contentShape(Rectangle())
            }.accessibilityLabel("Cut a shape")
            Spacer(minLength: 3)
            Button { desk.showTray(.paper) } label: {
                ZStack {
                    ForEach([2, 1, 0], id: \.self) { i in
                        Image(uiImage: StudioArt.image("sheet\(i)") ?? UIImage()).resizable().scaledToFit()
                            .frame(width: w*0.82, height: h*0.15)
                            .rotationEffect(.degrees(9-Double(i)*11))
                            .offset(y: CGFloat(i-1)*h*0.021)
                    }
                }.frame(width: w, height: h*0.183).contentShape(Rectangle())
            }.accessibilityLabel("Paper and saved scraps")
            Spacer(minLength: 3)
            ForEach(Materials.rolls.indices, id: \.self) { i in
                let extra = pull?.pattern == i ? (pull?.rotation ?? 0) : 0
                WashiRoll(pattern: i, tone: desk.tapeColors[i], turn: desk.rollTurns[i] + extra)
                    .equatable()
                    .frame(width: min(w * 0.84, h * 0.113), height: h * 0.073)
                    .rotationEffect(.degrees(i.isMultiple(of: 2) ? -5 : 4))
                    .opacity(pull?.pattern == i ? 0.32 : 1)
                    .shadow(color: .black.opacity(0.4), radius: 1.5, y: 2)
                    .frame(width: w, height: h*0.074)
                    .contentShape(Rectangle())
                    .gesture(rollGesture(i))
                    .accessibilityLabel(Materials.rolls[i] + " tape")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { desk.chooseTape(i) }
            }
            Spacer(minLength: 0)
            Button { desk.showTray(.stickers) } label: {
                ZStack {
                    Image("BHsmile").resizable().scaledToFit().frame(width: w*0.53)
                        .rotationEffect(.degrees(-14)).offset(x: -w*0.11, y: -4)
                    Image("BHstar").resizable().scaledToFit().frame(width: w*0.44)
                        .rotationEffect(.degrees(12)).offset(x: w*0.21, y: 10)
                }.frame(width: w, height: h*0.136).contentShape(Rectangle())
            }.accessibilityLabel("Stickers")
            Spacer(minLength: 0)
        }
        .deskPress()
        .shadow(color: .black.opacity(0.39), radius: 4, x: 3, y: 5)
    }

    private func rollGesture(_ pattern: Int) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("desk"))
            .onChanged { value in
                guard let n = layout.page(at: value.location) else { return }
                let p = layout.point(value.location, on: n)
                if pull?.page != n { pull = StripPreview(page: n, a: p, b: p, pattern: pattern) }
                pull?.b = p
            }
            .onEnded { value in
                let last = pull
                pull = nil
                if let last, layout.page(at: value.location) == last.page {
                    desk.pattern = pattern
                    desk.strip(from: last.a, to: last.b, page: last.page)
                } else if value.startLocation.distance(to: value.location) < 15 {
                    desk.chooseTape(pattern)
                }
            }
    }
}

extension DeskStore {
    func showTray(_ next: Tray) {
        let previous = tray
        tool()
        tray = previous == next ? nil : next
    }
    func chooseTape(_ index: Int) {
        pattern = index
        tool(.tape)
        hint("Drag to pull the tape. Lift to tear.")
    }
}

// MARK: - Washi rolls
// Each band is projected around a cylinder. As the paper comes off the
// roll its pattern and seam turn, while the light stays fixed to the desk.
struct WashiRoll: View, Equatable {
    let pattern: Int
    let tone: Pigment?
    var turn: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduced

    static func == (a: Self, b: Self) -> Bool {
        a.pattern == b.pattern && a.tone == b.tone && a.turn == b.turn
    }

    var body: some View {
        let sample = Materials.tapeSample(pattern, tone: tone)
        let angle = reduced ? 0 : turn
        Canvas { context, size in
            context.withCGContext { c in
                guard let texture = sample.cgImage else { return }
                let scale = min(size.width / 100, size.height / 66)
                c.translateBy(x: (size.width - 100 * scale) / 2, y: (size.height - 66 * scale) / 2)
                c.scaleBy(x: scale, y: scale)
                RollPainter.draw(in: c, texture: texture, angle: angle)
            }
        }.aspectRatio(100.0 / 66.0, contentMode: .fit)
    }
}

private enum RollPainter {
    static func draw(in c: CGContext, texture: CGImage, angle: CGFloat) {
        let radius: CGFloat = 49, depth: CGFloat = 15, top: CGFloat = 16, band: CGFloat = 33
        func oval(_ fraction: CGFloat, offset: CGFloat = 0) -> CGRect {
            CGRect(x: 50 - radius * fraction, y: top + offset - depth * fraction,
                   width: radius * fraction * 2, height: depth * fraction * 2)
        }
        func shade(_ colors: [UIColor], from a: CGPoint, to b: CGPoint) {
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                            colors: colors.map(\.cgColor) as CFArray,
                                            locations: nil) else { return }
            c.drawLinearGradient(gradient, start: a, end: b,
                                 options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        func brown(_ alpha: CGFloat) -> UIColor {
            UIColor(red: 0.14, green: 0.066, blue: 0.019, alpha: alpha)
        }
        func white(_ alpha: CGFloat) -> UIColor { UIColor(white: 1, alpha: alpha) }
        func rim(_ fraction: CGFloat, _ color: UIColor, _ width: CGFloat, offset: CGFloat = 0) {
            c.setStrokeColor(color.cgColor)
            c.setLineWidth(width)
            c.strokeEllipse(in: oval(fraction, offset: offset))
        }

        // A semicircular cross-section seen obliquely. Projecting from the
        // inverse sine keeps the pattern compressed at the two curved edges.
        let face = CGMutablePath()
        face.move(to: CGPoint(x: 1, y: top))
        face.addLine(to: CGPoint(x: 99, y: top))
        face.addLine(to: CGPoint(x: 99, y: top + band))
        face.addCurve(to: CGPoint(x: 1, y: top + band),
                      control1: CGPoint(x: 99, y: top + band + 20),
                      control2: CGPoint(x: 1, y: top + band + 20))
        face.closeSubpath()
        c.saveGState()
        c.addPath(face)
        c.clip()
        let repeatWidth = band * CGFloat(texture.width) / CGFloat(texture.height)
        c.interpolationQuality = .low
        for col in 0..<64 {
            let x = 1 + CGFloat(col) * 98 / 64
            let unit = ((x + 0.765625) - 50) / radius
            let theta = asin(unit)
            let y = top + depth * cos(theta)
            let u = (theta - angle) * radius
            let phase = u - floor(u / repeatWidth) * repeatWidth
            c.saveGState()
            c.clip(to: CGRect(x: x, y: 0, width: 1.92, height: 66))
            c.translateBy(x: x - phase, y: y + band + 2)
            c.scaleBy(x: 1, y: -1)
            let box = CGRect(x: 0, y: 0, width: repeatWidth, height: band + 4)
            c.draw(texture, in: box)
            if phase + 2 > repeatWidth { c.draw(texture, in: box.offsetBy(dx: repeatWidth, dy: 0)) }
            c.restoreGState()
        }
        // A moving lap joint makes a solid-color roll visibly unwind, too.
        let seam = angle - 0.65
        if cos(seam) >= 0 {
            let x = 50 + radius * sin(seam)
            c.setFillColor(brown(0.30).cgColor)
            c.fill(CGRect(x: x, y: top, width: 1.3, height: 54))
            c.setFillColor(white(0.63).cgColor)
            c.fill(CGRect(x: x - 1, y: top, width: 1, height: 54))
        }
        shade([brown(0.58), brown(0.09), white(0.27), white(0.03), brown(0.08), brown(0.28), brown(0.61)],
              from: CGPoint(x: 1, y: 0), to: CGPoint(x: 99, y: 0))
        shade([brown(0), brown(0.06), brown(0.33)], from: CGPoint(x: 50, y: 35), to: CGPoint(x: 50, y: 65))
        c.restoreGState()

        c.saveGState()
        c.addEllipse(in: oval(1))
        c.clip()
        shade([white(1), UIColor(red: 0.96, green: 0.90, blue: 0.77, alpha: 1),
               UIColor(red: 0.74, green: 0.65, blue: 0.53, alpha: 1)],
              from: CGPoint(x: 26, y: 3), to: CGPoint(x: 70, y: 33))
        for i in 0..<10 {
            rim(0.60 + CGFloat(i) * 0.04, brown(i.isMultiple(of: 3) ? 0.27 : 0.16), 0.38)
        }
        let mark = CGPoint(x: 50 + radius * sin(seam), y: top + depth * cos(seam))
        c.setStrokeColor(brown(0.40).cgColor)
        c.setLineWidth(0.85)
        c.move(to: CGPoint(x: 50 + (mark.x - 50) * 0.58, y: top + (mark.y - top) * 0.58))
        c.addLine(to: mark)
        c.strokePath()
        rim(0.99, white(0.86), 1.45)
        rim(0.57, UIColor(red: 0.66, green: 0.49, blue: 0.32, alpha: 1), 2.0)
        rim(0.54, white(0.84), 0.95)
        c.addEllipse(in: oval(0.52))
        c.clip()
        shade([brown(1), UIColor(red: 0.41, green: 0.29, blue: 0.20, alpha: 1),
               UIColor(red: 0.76, green: 0.61, blue: 0.43, alpha: 1)],
              from: CGPoint(x: 43, y: 10), to: CGPoint(x: 52, y: 25))
        shade([brown(0.56), brown(0), brown(0.62)], from: CGPoint(x: 24, y: 0), to: CGPoint(x: 76, y: 0))
        c.restoreGState()
    }
}
