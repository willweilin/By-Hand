import UIKit
import PencilKit

// Run on an iOS simulator. Deliberately use an untextured rectangular piece so
// these geometry tests are independent of the app bundle and the user's library.
@main
struct InkChecks {
    static func line(_ x0: CGFloat, _ x1: CGFloat, y: CGFloat = 400) -> PKDrawing {
        let points = (0...16).map { n -> PKStrokePoint in
            let x = x0 + (x1 - x0) * CGFloat(n) / 16
            return PKStrokePoint(location: CGPoint(x: x, y: y), timeOffset: Double(n) / 60,
                                 size: CGSize(width: 7, height: 7), opacity: 1, force: 1,
                                 azimuth: 0, altitude: .pi / 2)
        }
        let path = PKStrokePath(controlPoints: points, creationDate: Date())
        let stroke = PKStroke(ink: PKInk(.pen, color: .black), path: path, transform: .identity, mask: nil)
        return PKDrawing(strokes: [stroke])
    }

    static func marked(_ drawing: PKDrawing, _ x: CGFloat, _ y: CGFloat) -> Bool {
        let area = CGRect(x: x - 8, y: y - 8, width: 16, height: 16)
        let image = drawing.image(from: area, scale: 2)
        return AlphaMap(image)?.contains(CGPoint(x: 8, y: 8), area.size) == true
    }

    @MainActor static func main() throws {
        let paper = Piece("test-rectangle", "Paper", 300, 400, 200, 120)
        let across = line(100, 500)
        var page = Leaf(items: [paper])
        let split = InkSession(page).distribute(across)
        split.apply(to: &page)
        let floor = try PKDrawing(data: split.pageInk!)
        let patch = try page.items[0].drawing!.localDrawing(at: paper.size)
        precondition(marked(floor, 150, 400) && !marked(floor, 300, 400))
        precondition(marked(patch, 100, 60))
        page.items[0].center = CGPoint(x: 260, y: 240)
        page.items[0].resize(1.5, turn: 90)
        let moved = InkSession(page).visible
        precondition(marked(moved, 260, 240) && marked(moved, 260, 325))
        precondition(!marked(moved, 300, 400) && marked(moved, 150, 400))

        // Erasing every exposed stroke must preserve the line hidden by paper.
        var hidden = Leaf(items: [paper], ink: line(245, 355).dataRepresentation())
        InkSession(hidden).distribute(PKDrawing()).apply(to: &hidden)
        let intact = try PKDrawing(data: hidden.ink!)
        precondition(marked(intact, 300, 400))

        // A pen stroke placed across a cut must still have two editable halves.
        let rect = CGRect(x: 100, y: 0, width: 100, height: 120)
        let slice = try split.pieces[paper.id]!.fragment(in: rect, originalSize: paper.size,
                                      inside: CGPath(rect: rect, transform: nil), remainder: false)
        let half = try slice!.localDrawing(at: rect.size)
        precondition(marked(half, 50, 60) && !marked(half, -50, 60))

        let eraser = PenKind.eraser.tool(.black, 1) as? PKEraserTool
        precondition(eraser?.eraserType == .bitmap)
        print("PencilKit marks follow their surfaces and survive resizing, covering and cutting.")
    }
}
