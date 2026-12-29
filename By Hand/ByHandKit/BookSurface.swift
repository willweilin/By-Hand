import SwiftUI

struct StripPreview {
    var page: Int
    var a: CGPoint
    var b: CGPoint
    var pattern: Int
    var length: CGFloat { a.distance(to: b) }
    // Arc length = radius × angle. A backward drag rewinds the same roll.
    static let radius: CGFloat = 64
    var rotation: CGFloat { length / Self.radius }
}

private struct TouchAction {
    var page: Int
    var start: CGPoint
    var original: Piece?
    var resize = false
    var moving: Piece?
    var destination: Int
    var points: [CGPoint] = []
}

struct BookSurface: View {
    @ObservedObject var desk: DeskStore
    let layout: DeskLayout
    @Binding var pulled: StripPreview?
    let zooming: Bool
    @State private var action: TouchAction?
    @State private var vanishing: (piece: Piece, position: CGPoint)?
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @State private var ignoreUntilLift = false
    @GestureState private var touching = false

    var body: some View {
        ZStack {
            backing
            ForEach(layout.pages.filter { desk.book.pages.indices.contains($0) }, id: \.self) { n in
                leaf(n)
                    .frame(width: 600, height: 800)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .shadow(color: .black.opacity(0.2), radius: 2, x: 0, y: 2)
                    .scaleEffect(layout.scale)
                    .position(layout.middle(n))
                    .id(desk.book.pages[n].id)
            }
            if let drag = action, let moving = drag.moving {
                floating(moving, on: drag.destination)
            }
            if let vanishing {
                ScrapView(item: vanishing.piece, selected: false, lifted: true)
                    .scaleEffect(layout.scale)
                    .position(vanishing.position)
                    .transition(.scale(scale: 0.65).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
            if let strip = pulled, layout.pages.contains(strip.page) {
                // The tape stops at the page edge, but the physical roll can overhang it.
                let pageCenter = layout.middle(strip.page)
                let end = pageCenter.shifted((strip.b.x - 300) * layout.scale,
                                             (strip.b.y - 400) * layout.scale)
                let direction = atan2(strip.b.y - strip.a.y, strip.b.x - strip.a.x)
                WashiRoll(pattern: strip.pattern, tone: desk.tapeColors[strip.pattern],
                          turn: desk.rollTurns[strip.pattern] + strip.rotation)
                    .frame(width: 130 * layout.scale, height: 86 * layout.scale)
                    .rotationEffect(.radians(Double(direction)))
                    .shadow(color: .black.opacity(0.27), radius: 2, y: 2)
                    .shadow(color: .black.opacity(0.36), radius: 8, x: 4, y: 9)
                    .position(end)
                    .allowsHitTesting(false)
            }
            if desk.mode != .ink {
                Color.clear
                    .frame(width: layout.book.width, height: layout.book.height)
                    .contentShape(Rectangle())
                    .gesture(manipulation)
                    .position(x: layout.book.midX, y: layout.book.midY)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .onChange(of: touching) { _, pressed in if !pressed {
            DispatchQueue.main.async {
                if !touching { ignoreUntilLift = false }
                if !touching && action != nil {
                    if desk.mode == .tape { pulled = nil }
                    action = nil
                }
            }
        } }
        .onChange(of: desk.mode) { _, _ in action = nil }
        .onChange(of: desk.revision) { _, _ in action = nil }
        .onChange(of: zooming) { _, active in if active { ignoreUntilLift = touching; action = nil; pulled = nil } }
        .onChange(of: layout.size) { _, _ in action = nil }
    }

    // MARK: - Book and live gesture previews

    private var backing: some View {
        let w = layout.book.width, h = layout.book.height
        let r = max(7, 16*layout.scale)
        return ZStack {
            RoundedRectangle(cornerRadius: r+5).fill(desk.book.coverColor.color)
                .overlay(RoundedRectangle(cornerRadius: r+4).inset(by: 3)
                    .stroke(Color.white.opacity(0.4), style: StrokeStyle(lineWidth: 0.8, dash: [3, 2])))
                .frame(width: w+28*layout.scale, height: h+31*layout.scale)
                .shadow(color: .black.opacity(0.47), radius: 14, x: 3, y: 12)
                .shadow(color: .black.opacity(0.36), radius: 2, x: 0, y: 3)
            if layout.first != 0 {
                ForEach([9, 6, 3], id: \.self) { d in
                RoundedRectangle(cornerRadius: r)
                    .fill(Color(red: 0.97, green: 0.91, blue: 0.81))
                    .overlay(RoundedRectangle(cornerRadius: r).stroke(.brown.opacity(0.38), lineWidth: 0.8))
                    .frame(width: w+CGFloat(d)*layout.scale*1.6, height: h)
                    .offset(y: CGFloat(d)*layout.scale)
                }
            }
        }
        .position(x: layout.book.midX, y: layout.book.midY+2)
        .allowsHitTesting(false)
    }

    private func leaf(_ n: Int) -> some View {
        let page = desk.book.pages[n]
        let turn = layout.count == 2 && n == layout.first
        let revision = desk.revision
        return ZStack(alignment: .topLeading) {
            Image(uiImage: Materials.background(page, title: desk.book.title))
                .resizable().frame(width: 600, height: 800)
            if desk.mode != .ink, let data = page.ink,
               let ink = Materials.inkImage(InkLayer(size: pageSize, data: data)) {
                Image(uiImage: ink).resizable().frame(width: 600, height: 800)
            }
            ForEach(page.items) { item in
                if action?.moving?.id != item.id {
                    ScrapView(item: item, selected: desk.selected == item.id && desk.mode == .move,
                              lifted: false, showInk: desk.mode != .ink).position(item.center)
                }
            }
            if desk.mode == .ink {
                DrawingSurface(page: page, kind: desk.pen, color: desk.color, factor: desk.width) { ink in
                    desk.draw(ink, leaf: page.id, revision: revision)
                }
                .frame(width: 600, height: 800)
                .id(revision)
            }
            LinearGradient(colors: [.brown.opacity(0.32), .brown.opacity(0.055), .clear],
                           startPoint: turn ? .trailing : .leading,
                           endPoint: turn ? .leading : .trailing)
                .frame(width: 48, height: 800)
                .offset(x: turn ? 552 : 0)
                .allowsHitTesting(false)
            if let touch = action, touch.page == n {
                if desk.mode == .tear || desk.mode == .cut {
                    seamPreview(touch)
                }
            }
            if let pulled, pulled.page == n {
                StripView(strip: pulled, tone: desk.tapeColors[pulled.pattern])
            }
        }
        .frame(width: 600, height: 800)
        .allowsHitTesting(desk.mode == .ink)
    }

    private func floating(_ item: Piece, on page: Int) -> some View {
        let center = layout.middle(page)
        return ScrapView(item: item, selected: false, lifted: true)
            .frame(width: item.size.width, height: item.size.height)
            .scaleEffect(layout.scale)
            .position(x: center.x + (item.center.x - 300) * layout.scale,
                      y: center.y + (item.center.y - 400) * layout.scale)
            .allowsHitTesting(false)
    }

    @ViewBuilder private func seamPreview(_ touch: TouchAction) -> some View {
        if let item = touch.original, let last = touch.points.last {
            let trace = Path { path in
                path.addLines(touch.points.map { item.onPage($0) })
            }
            trace.stroke(.black.opacity(0.5), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            trace.stroke(.white, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round,
                                                   dash: desk.mode == .cut ? [7, 5] : []))
            Circle().fill(.orange).frame(width: 13, height: 13).position(item.onPage(last))
        }
    }

    // MARK: - Move, resize, tear and lay tape in page coordinates

    private var manipulation: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("desk"))
            .updating($touching) { _, pressed, _ in pressed = true }
            .onChanged { value in
                guard !zooming && !ignoreUntilLift else { return }
                guard let startPage = layout.page(at: value.startLocation) else { return }
                let p = layout.point(value.startLocation, on: startPage)
                if action == nil {
                    if desk.tray != nil { desk.tray = nil; return }
                    let original = pick(on: startPage, at: p)
                    let resize = original != nil && desk.selected == original?.id &&
                        (original?.handle.distance(to: p) ?? 999) < 22/layout.scale
                    action = TouchAction(page: startPage, start: p, original: original,
                                         resize: resize, destination: startPage)
                }
                update(value)
            }
            .onEnded { value in
                guard !zooming && !ignoreUntilLift else { action = nil; return }
                update(value)
                guard let touch = action else { return }
                action = nil
                if desk.mode == .tape { pulled = nil }
                finish(touch, value: value)
            }
    }

    private func pick(on n: Int, at p: CGPoint) -> Piece? {
        guard [.move, .tear, .cut].contains(desk.mode) else { return nil }
        let tolerance = desk.mode == .move ? 6/layout.scale : min(41, 20/layout.scale)
        if n == desk.index, let chosen = desk.selection {
            if desk.mode == .move && chosen.handle.distance(to: p) < 22/layout.scale { return chosen }
        }
        let available = desk.book.pages[n].items.reversed().filter { !$0.fixed && (desk.mode == .move || !$0.isLooseInk) }
        return available.first { Materials.hit($0, point: p) } ??
               available.first { Materials.hit($0, point: p, tolerance: tolerance) }
    }

    private func update(_ value: DragGesture.Value) {
        guard var touch = action else { return }
        let p = layout.point(value.location, on: touch.page)
        switch desk.mode {
        case .move:
            guard var piece = touch.original, value.startLocation.distance(to: value.location) >= 2 else { return }
            if touch.resize {
                let a = touch.start, c = piece.center
                let scale = p.distance(to: c)/max(1, a.distance(to: c))
                let delta = atan2(p.y-c.y, p.x-c.x) - atan2(a.y-c.y, a.x-c.x)
                piece.resize(scale, turn: delta * 180 / .pi)
            } else {
                let destination = layout.page(at: value.location) ?? touch.destination
                let q = layout.point(value.location, on: destination)
                touch.destination = destination
                piece.center = piece.center.shifted(q.x-touch.start.x, q.y-touch.start.y)
            }
            touch.moving = piece
        case .tear, .cut:
            if touch.original == nil { touch.original = pick(on: touch.page, at: p) }
            if let item = touch.original {
                if touch.points.isEmpty { touch.points = [item.local(touch.start)] }
                let next = item.local(p)
                if (touch.points.last?.distance(to: next) ?? 99) > 1.4 { touch.points.append(next) }
            }
        case .tape:
            let end = p.within(pageSize)
            touch.points = [end]
            pulled = StripPreview(page: touch.page, a: touch.start, b: end, pattern: desk.pattern)
        default: return
        }
        action = touch
    }

    private func finish(_ touch: TouchAction, value: DragGesture.Value) {
        switch desk.mode {
        case .placeText:
            desk.focus(touch.page)
            desk.textPoint = touch.start
            desk.tool()
            desk.sheet = .note
        case .read: return // Reading gestures belong to PageReader.
        case .move:
            if let item = touch.moving {
                if !touch.resize && !layout.book.contains(value.location) {
                    let center = layout.middle(touch.destination)
                    vanishing = (item, CGPoint(x: center.x + (item.center.x - 300) * layout.scale,
                                               y: center.y + (item.center.y - 400) * layout.scale))
                    desk.discardPiece(item.id, from: touch.page)
                    DispatchQueue.main.async {
                        withAnimation(reducedMotion ? nil : .easeOut(duration: 0.2)) { vanishing = nil }
                    }
                } else {
                    desk.place(item, from: touch.page, to: touch.destination)
                }
            } else {
                desk.focus(touch.page)
                desk.selected = touch.original?.id
            }
        case .tear, .cut:
            guard let piece = touch.original else {
                desk.hint("Try a loose print, paper, sticker or tape.")
                return
            }
            desk.divide(piece, page: touch.page, points: touch.points, tolerance: min(42, 21/layout.scale))
        case .tape:
            desk.strip(from: touch.start, to: touch.points.last ?? touch.start, page: touch.page)
        case .ink: break
        }
    }
}

struct ScrapView: View {
    let item: Piece
    let selected: Bool
    let lifted: Bool
    var showInk = true

    var body: some View {
        Image(uiImage: Materials.artwork(item) ?? UIImage())
            .resizable()
            .frame(width: item.size.width, height: item.size.height)
            .opacity(item.opacity)
            .overlay {
                if showInk, let layer = item.drawing, let ink = Materials.inkImage(layer) {
                    Image(uiImage: ink).resizable().allowsHitTesting(false)
                }
            }
            .shadow(color: .black.opacity(item.castsShadow ? 0.29 : 0),
                    radius: lifted ? 13 : (item.fixed ? 1 : 4), x: 1, y: lifted ? 10 : (item.fixed ? 1 : 3))
            .overlay {
                if selected {
                    Rectangle().stroke(Chrome.accent, style: StrokeStyle(lineWidth: 1.7, dash: [7, 4]))
                        .overlay(alignment: .bottomTrailing) {
                            Circle().fill(.white).overlay(Circle().stroke(Chrome.accent, lineWidth: 2))
                                .frame(width: 21, height: 21).offset(x: 10, y: 10)
                        }
                }
            }
            .rotationEffect(.degrees(Double(item.degrees)))
            .accessibilityLabel(item.label)
    }
}

struct StripView: View {
    let strip: StripPreview
    let tone: Pigment?
    var body: some View {
        let d = max(12, strip.length)
        let center = CGPoint(x: (strip.a.x+strip.b.x)/2, y: (strip.a.y+strip.b.y)/2)
        let angle = atan2(strip.b.y-strip.a.y, strip.b.x-strip.a.x)
        ZStack {
            Image(uiImage: Materials.tapeSample(strip.pattern, tone: tone)).resizable(resizingMode: .tile)
                .frame(width: d, height: 43)
                .opacity(0.83)
                .rotationEffect(.radians(Double(angle))).position(center)
        }
        .frame(width: 600, height: 800).allowsHitTesting(false)
    }
}
