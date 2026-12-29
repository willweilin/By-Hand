import SwiftUI
import PencilKit

enum PenKind: String, CaseIterable {
    case pencil = "Pencil", pen = "Pen", marker = "Marker", brush = "Watercolor", eraser = "Eraser"

    var image: String {
        switch self {
        case .pencil: return "BHpencil"
        case .pen: return "BHpen"
        case .marker: return "BHmarker"
        case .brush: return "BHbrush"
        case .eraser: return ""
        }
    }
    var symbol: String {
        switch self {
        case .pencil: return "pencil"
        case .pen: return "pencil.tip"
        case .marker: return "highlighter"
        case .brush: return "paintbrush.pointed"
        case .eraser: return "eraser"
        }
    }
    var colorIndex: Int {
        switch self {
        case .pen: return 1
        case .marker: return 2
        case .brush: return 4
        default: return 0
        }
    }

    var baseWidth: CGFloat {
        switch self {
        case .pencil: return 5
        case .pen: return 3.2
        case .marker: return 20
        case .brush: return 36
        case .eraser: return 0
        }
    }

    func tool(_ color: UIColor, _ factor: CGFloat) -> any PKTool {
        switch self {
        case .pencil: return PKInkingTool(.pencil, color: color, width: baseWidth * factor)
        case .pen: return PKInkingTool(.pen, color: color, width: baseWidth * factor)
        case .marker: return PKInkingTool(.marker, color: color, width: baseWidth * factor)
        case .brush: return PKInkingTool(.watercolor, color: color, width: baseWidth * factor)
        case .eraser: return PKEraserTool(.bitmap)
        }
    }
}

struct DrawingSurface: UIViewRepresentable {
    let page: Leaf
    let kind: PenKind
    let color: Pigment
    let factor: Double
    let onChange: (InkUpdate) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(page: page, onChange: onChange) }
    func makeUIView(context: Context) -> PKCanvasView {
        let view = PKCanvasView(frame: CGRect(origin: .zero, size: pageSize))
        view.drawingPolicy = .anyInput
        view.overrideUserInterfaceStyle = .light
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isScrollEnabled = false
        view.bounces = false
        view.contentSize = pageSize
        view.minimumZoomScale = 1
        view.maximumZoomScale = 1
        view.contentOffset = .zero
        view.contentInsetAdjustmentBehavior = .never
        view.showsHorizontalScrollIndicator = false
        view.showsVerticalScrollIndicator = false
        view.drawing = context.coordinator.session.visible
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: PKCanvasView, context: Context) {
        let key = "\(kind.rawValue)-\(color)-\(factor)"
        if context.coordinator.key != key {
            context.coordinator.key = key
            view.tool = kind.tool(color.ui, CGFloat(factor))
        }
    }

    @MainActor final class Coordinator: NSObject, PKCanvasViewDelegate {
        var key = ""
        let session: InkSession
        let onChange: (InkUpdate) -> Void
        private var usingTool = false
        private var dirty = false

        init(page: Leaf, onChange: @escaping (InkUpdate) -> Void) {
            self.session = InkSession(page)
            self.onChange = onChange
        }

        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
            usingTool = true
        }
        func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
            usingTool = false
            saveIfNeeded(canvasView)
        }
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            dirty = true
            if !usingTool { saveIfNeeded(canvasView) }
        }
        private func saveIfNeeded(_ view: PKCanvasView) {
            guard dirty else { return }
            dirty = false
            onChange(session.distribute(view.drawing))
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let files: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: files, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

// MARK: - Editable ink on paper and loose pieces

extension InkLayer {
    func localDrawing(at target: CGSize) throws -> PKDrawing {
        let source = try PKDrawing(data: data)
        let scale = CGAffineTransform(scaleX: target.width / max(size.width, 0.001),
                                      y: target.height / max(size.height, 0.001))
        return source.transformed(using: scale)
    }

    // A cut moves the origin of each fragment. Keep real strokes on each side.
    func fragment(in rect: CGRect, originalSize: CGSize, inside path: CGPath,
                  remainder: Bool) throws -> InkLayer? {
        let source = try localDrawing(at: originalSize)
        let kept = source.strokes.compactMap { $0.portion(in: path, outside: remainder) }
        guard !kept.isEmpty else { return nil }
        let shift = CGAffineTransform(translationX: -rect.minX, y: -rect.minY)
        let drawing = PKDrawing(strokes: kept).transformed(using: shift)
        return InkLayer(size: rect.size, data: drawing.dataRepresentation())
    }
}

private extension Piece {
    var placement: CGAffineTransform {
        CGAffineTransform(translationX: center.x, y: center.y)
            .rotated(by: angle)
            .translatedBy(x: -size.width / 2, y: -size.height / 2)
    }
}

private extension CGPath {
    func moved(by transform: CGAffineTransform) -> CGPath {
        var matrix = transform
        return copy(using: &matrix) ?? self
    }
}

private extension PKStroke {
    // PencilKit masks are in pre-transform coordinates. Intersect the old mask,
    // including holes made by the bitmap eraser, before converting back.
    func portion(in shape: CGPath, outside: Bool = false) -> PKStroke? {
        let bounds = renderBounds
        guard !bounds.isEmpty && !bounds.isInfinite else { return nil }
        if shape.isEmpty || !bounds.intersects(shape.boundingBoxOfPath) {
            return outside ? self : nil
        }
        let region = CGPath(rect: bounds.insetBy(dx: -1, dy: -1), transform: nil)
        let prior: CGPath
        if let mask {
            let rule: CGPathFillRule = mask.usesEvenOddFillRule ? .evenOdd : .winding
            prior = mask.cgPath.normalized(using: rule).moved(by: transform).intersection(region)
        } else {
            prior = region
        }
        let kept = outside ? prior.subtracting(shape) : prior.intersection(shape)
        guard !kept.isEmpty, !kept.boundingBoxOfPath.isEmpty else { return nil }
        if kept == prior { return self }
        var copy = self
        copy.mask = UIBezierPath(cgPath: kept.moved(by: transform.inverted()))
        return copy
    }
}

struct InkUpdate {
    let pageInk: Data?
    var pieces: [UUID: InkLayer]

    func apply(to leaf: inout Leaf) {
        leaf.ink = pageInk
        for i in leaf.items.indices {
            let id = leaf.items[i].id
            leaf.items[i].drawing = pieces[id]
        }
        leaf.items.removeAll { $0.isLooseInk && $0.drawing == nil }
    }
}

// Only the exposed part of each surface enters the interactive PencilKit canvas.
// A mark under a print is kept apart so the eraser can't touch it through the print.
struct InkSession {
    private struct Surface {
        let id: UUID?
        let size: CGSize
        let placement: CGAffineTransform
        let exposed: CGPath
        let hidden: [PKStroke]
    }

    private let surfaces: [Surface]
    let visible: PKDrawing

    init(_ page: Leaf) {
        var available = CGPath(rect: CGRect(origin: .zero, size: pageSize), transform: nil)
        var layers = [Surface]()
        var live = [PKStroke]()

        func add(id: UUID?, size: CGSize, transform: CGAffineTransform,
                 shape: CGPath, drawing: PKDrawing?, uncovered: CGPath? = nil) {
            let strokes = drawing?.transformed(using: transform).strokes ?? []
            let hidden = strokes.compactMap { $0.portion(in: uncovered ?? shape, outside: true) }
            live.append(contentsOf: strokes.compactMap { $0.portion(in: shape) })
            layers.append(Surface(id: id, size: size, placement: transform,
                                  exposed: shape, hidden: hidden))
        }
        for item in page.items.reversed() {
            let mask = Materials.mask(item)?.silhouette(in: item.size)
                ?? CGPath(rect: CGRect(origin: .zero, size: item.size), transform: nil)
            let footprint = mask.moved(by: item.placement)
            let exposed = available.intersection(footprint)
            let drawing = try? item.drawing?.localDrawing(at: item.size)
            add(id: item.id, size: item.size, transform: item.placement,
                shape: exposed, drawing: drawing, uncovered: item.isLooseInk ? available : nil)
            available = available.subtracting(footprint)
        }
        let paper = page.ink.flatMap { try? PKDrawing(data: $0) }
        add(id: nil, size: pageSize, transform: .identity, shape: available, drawing: paper)
        surfaces = layers
        visible = PKDrawing(strokes: live)
    }

    func distribute(_ canvas: PKDrawing) -> InkUpdate {
        var paper: Data?
        var pieces = [UUID: InkLayer]()
        for surface in surfaces {
            let exposed = canvas.strokes.compactMap { $0.portion(in: surface.exposed) }
            let strokes = surface.hidden + exposed
            guard !strokes.isEmpty else { continue }
            let drawing = PKDrawing(strokes: strokes).transformed(using: surface.placement.inverted())
            if let id = surface.id {
                pieces[id] = InkLayer(size: surface.size, data: drawing.dataRepresentation())
            } else {
                paper = drawing.dataRepresentation()
            }
        }
        return InkUpdate(pageInk: paper, pieces: pieces)
    }
}

extension LibraryState {
    // In 1.2 all ink was above the whole collage. The current visible surfaces
    // are the best evidence of which object each part belongs to.
    mutating func attachEarlierInk() throws {
        for b in books.indices {
            for p in books[b].pages.indices {
                var leaf = books[b].pages[p]
                guard let bytes = leaf.ink, !leaf.items.isEmpty,
                      leaf.items.allSatisfy({ $0.drawing == nil }) else { continue }
                let old = try PKDrawing(data: bytes)
                leaf.ink = nil
                let split = InkSession(leaf).distribute(old)
                split.apply(to: &leaf)
                books[b].pages[p] = leaf
            }
        }
    }
}
