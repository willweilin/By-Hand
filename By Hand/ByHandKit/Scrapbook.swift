import Foundation

let pageSize = CGSize(width: 600, height: 800)

extension CGPoint {
    func distance(to point: CGPoint) -> CGFloat { hypot(x - point.x, y - point.y) }
    func shifted(_ dx: CGFloat, _ dy: CGFloat) -> CGPoint { CGPoint(x: x + dx, y: y + dy) }
    func within(_ size: CGSize) -> CGPoint {
        CGPoint(x: min(size.width, max(0, x)), y: min(size.height, max(0, y)))
    }
}

// A drawing stays as PencilKit data, with a local reference size for later resizing.
struct InkLayer: Codable, Equatable {
    var size: CGSize
    var data: Data
}

struct Piece: Codable, Identifiable, Equatable {
    var id = UUID()
    var image: String
    var label: String
    var center: CGPoint
    var size: CGSize
    var degrees: CGFloat
    var fixed: Bool
    var text: String?
    var wash: Pigment?
    var ink: Pigment?
    var drawing: InkLayer?
    var isDecal: Bool?
    var tapePattern: Int?
    var letterStyle: LetterStyle?
    var pointSize: Double?
    // Independent ink has no underlying bitmap. Ink on another piece stays local to it.
    var isLooseInk: Bool { image == "pencil-layer" }
    var opacity: Double { label == "Tape" ? 0.86 : 1 }
    var castsShadow: Bool { !["Drawing", "Note"].contains(label) }
    var angle: CGFloat { degrees * .pi / 180 }

    init(_ image: String, _ label: String, _ x: CGFloat, _ y: CGFloat,
         _ width: CGFloat, _ height: CGFloat, _ degrees: CGFloat = 0, fixed: Bool = false) {
        self.image = image
        self.label = label
        self.center = CGPoint(x: x, y: y)
        self.size = CGSize(width: width, height: height)
        self.degrees = degrees
        self.fixed = fixed
    }

    // Transforms include the current size, so the same mask works on a rotated print.
    func local(_ point: CGPoint) -> CGPoint {
        let x = point.x - center.x, y = point.y - center.y
        return CGPoint(x: x * cos(angle) + y * sin(angle) + size.width/2,
                       y: y * cos(angle) - x * sin(angle) + size.height/2)
    }

    func onPage(_ point: CGPoint) -> CGPoint {
        let x = point.x - size.width/2, y = point.y - size.height/2
        return center.shifted(x * cos(angle) - y * sin(angle), x * sin(angle) + y * cos(angle))
    }

    var handle: CGPoint { onPage(CGPoint(x: size.width, y: size.height)) }

    mutating func resize(_ scale: CGFloat, turn: CGFloat = 0) {
        let factor = max(scale, 26 / max(1, max(size.width, size.height)))
        size.width *= factor
        size.height *= factor
        degrees = (degrees + turn).truncatingRemainder(dividingBy: 360)
        constrain()
    }

    mutating func constrain() {
        let w = size.width * abs(cos(angle)) + size.height * abs(sin(angle))
        let h = size.width * abs(sin(angle)) + size.height * abs(cos(angle))
        let k = min(1, 584/max(1, w), 784/max(1, h))
        size.width *= k
        size.height *= k
        let dx = w*k/2 + 8, dy = h*k/2 + 8
        center.x = min(max(dx, center.x), pageSize.width - dx)
        center.y = min(max(dy, center.y), pageSize.height - dy)
    }
}

// Store sRGB independently from UIKit so the archive can be tested on macOS.
struct Pigment: Codable, Equatable, Hashable {
    let hex: Int
    init(_ value: Int) { hex = value & 0xFFFFFF }
    static let ocean = Pigment(0x23588D)
    static let moss = Pigment(0x385345)
    static let ivory = Pigment(0xFFF9EF)
    static let coral = Pigment(0xCC5B42)
    static let gold = Pigment(0xEBAF40)
    static let choices = [Pigment(0x118864), Pigment(0x2456DE), Pigment(0xE6333D),
                          Pigment(0xFFC124), Pigment(0xA069E6), Pigment(0xFF83A7), ivory]
}

enum LetterStyle: String, CaseIterable, Codable {
    case editorial = "Serif", modern = "Modern", mono = "Typewriter"
    case script = "Handwriting", poster = "Poster", cutouts = "Cutouts"
}

struct Jacket: Codable, Equatable {
    enum Finish: String, CaseIterable, Codable { case cloth = "Cloth", plain = "Plain", framed = "Framed" }
    var finish: Finish = .cloth
    var showTitle = true
    var titleColor: Pigment?
    var subtitle = ""
    var titleStyle: LetterStyle?
    var titleSize: Double?
    var subtitleStyle: LetterStyle?
    var subtitleSize: Double?
}

struct Leaf: Codable, Equatable, Identifiable {
    var id = UUID()
    var items: [Piece] = []
    var ink: Data?
    var caption = ""
    var paper: Pigment?
    var jacket: Jacket?
    static func cover(_ color: Pigment = .moss) -> Leaf {
        Leaf(paper: color, jacket: Jacket())
    }
    var empty: Bool { items.isEmpty && ink == nil && paper == nil && jacket == nil && caption.isEmpty }
}

struct Journal: Codable, Equatable, Identifiable {
    var id = UUID()
    var title: String
    // Index 0 is always the cover. Interior spreads are 1–2, 3–4 and so on.
    var pages: [Leaf] = [.cover(), Leaf(), Leaf()]
    var current = 0
    var scraps: [Piece] = []
    mutating func insertPage() {
        current += 1
        pages.insert(Leaf(), at: current)
    }
    mutating func deletePage(_ n: Int) {
        guard n > 0 && pages.indices.contains(n) else { return }
        pages.remove(at: n)
        if pages.count == 1 { pages.append(Leaf()) }
        if n < current { current -= 1 }
        current = min(current, pages.count - 1)
    }
    var pageCount: Int { pages.count - 1 }
    var coverColor: Pigment { pages[0].paper ?? .moss }
    func label(_ index: Int) -> String { index == 0 ? "Cover" : "Page \(index)" }
    var exportCount: Int { (pages.lastIndex(where: { !$0.empty }) ?? 0) + 1 }
}

struct LibraryState: Codable, Equatable {
    var books: [Journal]
    var active = 0
    var valid: Bool {
        if books.isEmpty { return active == 0 }
        return books.indices.contains(active) && books.allSatisfy { journal in
            journal.pages.count >= 2 &&
            journal.pages.first?.jacket != nil &&
            journal.pages.dropFirst().allSatisfy { $0.jacket == nil } &&
            journal.pages.indices.contains(journal.current)
        }
    }
    mutating func discard(_ id: UUID) {
        guard let n = books.firstIndex(where: { $0.id == id }) else { return }
        books.remove(at: n)
        if n < active { active -= 1 }
        active = max(0, min(active, books.count - 1))
    }
    var book: Journal {
        get { books[active] }
        set { books[active] = newValue }
    }
    func encoded() throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(self)
    }
    static func load(_ data: Data) throws -> LibraryState {
        var state = try PropertyListDecoder().decode(Self.self, from: data)
        // A 1.0 book always had an even number of interior pages and no jacket.
        for i in state.books.indices {
            var old = state.books[i]
            guard old.pages.indices.contains(old.current), old.pages.count.isMultiple(of: 2),
                  old.pages.allSatisfy({ $0.jacket == nil }) else { continue }
            // Retire 1.0's Stick locks while preserving fixed sample pen marks.
            for page in old.pages.indices {
                for slot in old.pages[page].items.indices where old.pages[page].items[slot].label != "Drawing" {
                    old.pages[page].items[slot].fixed = false
                }
            }
            old.pages.insert(.cover(Pigment.choices[i % Pigment.choices.count]), at: 0)
            old.current += 1
            state.books[i] = old
        }
        guard state.valid else { throw CocoaError(.fileReadCorruptFile) }
        return state
    }
}
