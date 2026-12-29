import SwiftUI
import Combine
import PencilKit

enum DeskMode: Hashable {
    case move, cut, tear, tape, ink, read, placeText
}
enum Tray { case paper, stickers }
enum PopSheet: String, Identifiable {
    case pages, photo, stickerPhoto, note, help, paper, wash, export, keyboard
    var id: String { rawValue }
}
struct ShareItem: Identifiable {
    let id = UUID()
    let files: [URL]
}

@MainActor final class DeskStore: ObservableObject {
    @Published private(set) var library = LibraryState(books: [.firstBook()])
    @Published private(set) var history: [Journal] = []
    @Published private(set) var redoStack: [Journal] = []
    @Published private(set) var revision = UUID()
    @Published private(set) var protected = false
    @Published var selected: UUID?
    @Published var mode = DeskMode.move
    @Published var tray: Tray?
    @Published var sheet: PopSheet?
    @Published var message: String?
    @Published var error: String?
    @Published var pattern = 0
    @Published var rollTurns = [CGFloat](repeating: 0, count: Materials.rolls.count)
    @Published var pen = PenKind.pen
    @Published var color = Pigment.ocean
    @Published var tapeColors: [Int: Pigment] = [:] {
        didSet {
            if let data = try? JSONEncoder().encode(tapeColors) {
                UserDefaults.standard.set(data, forKey: "ByHand.RollColors")
            }
        }
    }
    var textPoint = CGPoint(x: 300, y: 400)
    var tapeColor: Pigment? {
        get { tapeColors[pattern] }
        set { tapeColors[pattern] = newValue }
    }
    @Published var paperColor: Pigment?
    @Published var stickerColor: Pigment?
    @Published var turning = false
    @Published var readingBackCover = false
    @Published var personalStickers: [String] = []
    @Published var width = 1.0
    @Published var hiddenSupplies = Set(UserDefaults.standard.stringArray(forKey: "ByHand.Hidden") ?? []) {
        didSet { UserDefaults.standard.set(Array(hiddenSupplies), forKey: "ByHand.Hidden") }
    }
    private var notice: Task<Void, Never>?
    private let writer = DispatchQueue(label: "ByHand.write", qos: .utility)
    // Import once and leave prior shelves intact for a possible rollback.
    private let file = Materials.folder.appendingPathComponent("Shelf-1.3.plist")
    var book: Journal { library.book }
    var index: Int { book.current }
    var activeLeaf: Leaf { book.pages[index] }
    var selection: Piece? { activeLeaf.items.first { $0.id == selected } }
    var reading: Bool { mode == .read }
    var backCoverIndex: Int { book.pageCount + (book.pageCount.isMultiple(of: 2) ? 1 : 2) }

    // MARK: - Files and import from earlier versions

    init() {
        personalStickers = UserDefaults.standard.stringArray(forKey: "ByHand.StickerRoll") ?? []
        if let data = UserDefaults.standard.data(forKey: "ByHand.RollColors"),
           let choices = try? JSONDecoder().decode([Int: Pigment].self, from: data) { tapeColors = choices }
        let previous = Materials.folder.appendingPathComponent("Shelf-1.2.plist")
        let attached = Materials.folder.appendingPathComponent("Shelf-1.2.1.plist")
        let candidates = [file, attached, previous, Materials.folder.appendingPathComponent("Shelf-1.1.plist"),
                          Materials.folder.appendingPathComponent("Shelf.plist")]
        guard let source = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else { return }
        do {
            var loaded = try LibraryState.load(Data(contentsOf: source))
            if source != file && source != attached {
                try loaded.attachEarlierInk()
                if source != previous { loaded.books.append(.firstBook()) }
            }
            library = loaded
        }
        catch {
            protected = true
            self.error = "The saved book could not be loaded. Saving is paused to protect the original."
        }
    }

    func save() {
        guard !protected else { return }
        let destination = file
        let snapshot = library
        writer.async { [weak self] in
            do {
                let bytes = try snapshot.encoded()
                try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try bytes.write(to: destination, options: .atomic)
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.error = "The last edit could not be saved. Check storage space."
                }
            }
        }
    }

    func flush() { writer.sync {} }

    // MARK: - Active tool and history

    func hint(_ text: String) {
        notice?.cancel()
        message = text
        notice = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            self?.message = nil
        }
    }

    func tool(_ new: DeskMode = .move) {
        if new != .read { readingBackCover = false }
        tray = nil
        selected = nil
        message = nil
        mode = new
    }

    func setPen(_ kind: PenKind) {
        pen = kind
        color = Pigment(Materials.colors[kind.colorIndex])
        tool(.ink)
    }

    func commit(_ updated: Journal) {
        guard !protected, updated != book else { return }
        history.append(book)
        if history.count > 32 { history.removeFirst() }
        redoStack.removeAll()
        library.book = updated
        save()
    }

    func undo(_ redo: Bool = false) {
        if redo {
            guard let next = redoStack.popLast() else { return }
            history.append(book)
            library.book = next
        } else {
            guard let old = history.popLast() else { return }
            redoStack.append(book)
            library.book = old
        }
        revision = UUID()
        let drawing = mode == .ink
        tool(drawing ? .ink : .move)
        save()
    }

    // MARK: - Scrapbook and page navigation

    func open(_ n: Int) {
        guard library.books.indices.contains(n) else { return }
        turning = false
        tool()
        library.active = n
        history.removeAll()
        redoStack.removeAll()
        revision = UUID()
        save()
    }
    func create(_ title: String, cover: Pigment) {
        library.books.append(Journal(title: title, pages: [.cover(cover), Leaf(), Leaf()]))
        open(library.books.count - 1)
    }
    func rename(_ title: String) {
        var next = book
        next.title = title
        commit(next)
    }
    func focus(_ n: Int) {
        if reading && n == backCoverIndex {
            readingBackCover = true
            return
        }
        guard book.pages.indices.contains(n) else { return }
        readingBackCover = false
        guard n != index else { return }
        let currentBook = library.active
        library.books[currentBook].current = n
        selected = nil
        save()
    }
    func go(_ n: Int) {
        guard book.pages.indices.contains(n) || (reading && n == backCoverIndex) else { return }
        tool(reading ? .read : .move)
        focus(n)
    }
    func discardBook(_ id: UUID) {
        guard !protected else { return }
        tool()
        history.removeAll()
        redoStack.removeAll()
        library.discard(id)
        save()
    }

    func addPage() {
        var next = book
        let afterSpread = next.current == 0 ? 1 : next.current + (next.current.isMultiple(of: 2) ? 1 : 2)
        let lastSpreadBoundary = next.pageCount.isMultiple(of: 2) ? next.pages.count : next.pages.count - 1
        let insertion = min(afterSpread, lastSpreadBoundary)
        next.pages.insert(contentsOf: [Leaf(), Leaf()], at: insertion)
        next.current = insertion
        tool()
        commit(next)
        hint("Inserted pages \(insertion)–\(insertion + 1)")
    }

    func deletePage(_ number: Int) {
        var next = book
        next.deletePage(number)
        tool()
        commit(next)
    }

    func describe(_ text: String) {
        var next = book
        next.pages[index].caption = text
        commit(next)
    }

    // MARK: - Create and edit loose artwork

    func put(_ object: Piece, page: Int? = nil) {
        var item = object
        item.constrain()
        var next = book
        next.current = page ?? index
        let target = next.current
        next.pages[target].items.append(item)
        tool()
        commit(next)
        selected = item.id
    }

    // The page inspector commits all changes as a single undo step.
    func setPaper(_ color: Pigment?, jacket: Jacket?, title: String) {
        var next = book
        next.pages[index].paper = color
        if index == 0 {
            next.pages[0].jacket = jacket ?? Jacket()
            next.title = title
        }
        commit(next)
    }

    func styleSelection(wash: Pigment?, sticker: Bool) {
        guard let i = activeLeaf.items.firstIndex(where: { $0.id == selected }) else { return }
        var next = book
        if let roll = next.pages[index].items[i].tapePattern {
            tapeColors[roll] = wash
        }
        next.pages[index].items[i].wash = wash
        next.pages[index].items[i].isDecal = sticker
        commit(next)
    }

    func printImage(_ image: UIImage, sticker: Bool) {
        do {
            let ref = try Materials.save(image)
            if sticker {
                personalStickers.insert(ref, at: 0)
                UserDefaults.standard.set(personalStickers, forKey: "ByHand.StickerRoll")
                var item = Piece(ref, "Sticker", 300, 390, image.size.width, image.size.height, -6)
                item.isDecal = true
                put(item)
            } else {
                put(Piece(ref, "Photo", 300, 390, image.size.width, image.size.height, -4))
            }
        } catch { self.error = "Unable to save the print." }
    }

    func takePaper(_ i: Int) {
        var piece = Piece("BHsheet\(i)", "Paper", 300, 390, 326, 249, -5)
        piece.wash = paperColor
        put(piece)
    }

    func takeTornPaper(_ i: Int) {
        var piece = Piece("BHstock\(i)", "Paper", 300, 390, 326, 249, -5)
        piece.wash = paperColor
        put(piece)
    }

    func sticker(_ key: String, page: Int, at point: CGPoint) {
        guard let item = decal(key, at: point) else { return }
        put(item, page: page)
    }

    func decal(_ key: String, at point: CGPoint = .zero) -> Piece? {
        let personal = key.hasSuffix(".png")
        let name = personal ? key : "BH" + key
        guard let image = Materials.load(name) else { return nil }
        let size: CGFloat = personal || key.hasPrefix("word") ? 215 : (key == "disc" ? 196 : 136)
        let scale = size / max(1, max(image.size.width, image.size.height))
        var piece = Piece(name, "Sticker", point.x, point.y, image.size.width * scale,
                          image.size.height * scale, -6)
        if personal { piece.drawing = Materials.stickerInk(name) }
        if let word = UserDefaults.standard.string(forKey: "ByHand.Word." + name) {
            piece.text = word
            piece.letterStyle = .cutouts
            piece.ink = stickerColor ?? .coral
            piece.pointSize = 52
        }
        piece.wash = stickerColor
        piece.isDecal = true
        return piece
    }

    func write(_ text: String, style: LetterStyle, size: Double, editing original: Piece?) {
        let data = Lettering.render(text, face: style, size: size, ink: color)
        do {
            let name = try Materials.save(data)
            var note = Piece(name, "Note", textPoint.x, textPoint.y, data.size.width, data.size.height)
            note.text = text
            note.ink = color
            note.letterStyle = style
            note.pointSize = size
            if let original {
                note.label = original.label
                note.id = original.id
                note.drawing = original.drawing
                note.center = original.center
                note.degrees = original.degrees
                note.isDecal = original.isDecal
                place(note, from: index, to: index)
            } else { put(note) }
        } catch { self.error = "Unable to save the note." }
    }

    func place(_ item: Piece, from source: Int, to destination: Int) {
        var next = book
        var copy = item
        guard let i = next.pages[source].items.firstIndex(where: { $0.id == copy.id && !$0.fixed }) else { return }
        next.current = destination
        copy.constrain()
        next.pages[source].items.remove(at: i)
        next.pages[destination].items.append(copy)
        commit(next)
        selected = copy.id
    }

    func discardPiece(_ id: UUID, from page: Int) {
        guard book.pages.indices.contains(page) else { return }
        var next = book
        guard let index = next.pages[page].items.firstIndex(where: { $0.id == id && !$0.fixed }) else { return }
        next.pages[page].items.remove(at: index)
        selected = nil
        commit(next)
    }

    func makeWord(_ word: String) {
        let ink = stickerColor ?? .coral
        let picture = Lettering.render(word, face: .cutouts, size: 52, ink: ink)
        do {
            let name = try Materials.save(picture)
            UserDefaults.standard.set(word, forKey: "ByHand.Word." + name)
            personalStickers.insert(name, at: 0)
            UserDefaults.standard.set(personalStickers, forKey: "ByHand.StickerRoll")
            var item = Piece(name, "Sticker", 300, 390, picture.size.width, picture.size.height, -4)
            item.text = word
            item.letterStyle = .cutouts
            item.pointSize = 52
            item.ink = ink
            item.isDecal = true
            put(item)
        } catch { self.error = "Couldn’t save this word sticker." }
    }

    func discardSupply(_ key: String) {
        if let id = UUID(uuidString: key) {
            var next = book
            next.scraps.removeAll { $0.id == id }
            commit(next)
        } else if key.hasSuffix(".png") {
            // An existing page or undo record may still refer to the underlying file.
            personalStickers.removeAll { $0 == key }
            UserDefaults.standard.set(personalStickers, forKey: "ByHand.StickerRoll")
        } else { hiddenSupplies.insert(key) }
    }

    func reorder(_ id: UUID, by delta: Int) {
        var next = book
        guard let from = activeLeaf.items.firstIndex(where: { $0.id == id }) else { return }
        let to = min(activeLeaf.items.count - 1, max(0, from + delta))
        guard from != to else { return }
        let piece = next.pages[index].items.remove(at: from)
        next.pages[index].items.insert(piece, at: to)
        commit(next)
        selected = id
    }

    func liftInk(from parent: UUID?) {
        var next = book
        var leaf = activeLeaf
        let drawing: PKDrawing
        let at: Int
        if let parent, let i = leaf.items.firstIndex(where: { $0.id == parent }) {
            let item = leaf.items[i]
            guard !item.isLooseInk, let ink = item.drawing,
                  let strokes = try? ink.localDrawing(at: item.size) else { return }
            let placement = CGAffineTransform(translationX: item.center.x, y: item.center.y)
                .rotated(by: item.angle).translatedBy(x: -item.size.width / 2, y: -item.size.height / 2)
            drawing = strokes.transformed(using: placement)
            leaf.items[i].drawing = nil
            at = i + 1
        } else {
            guard parent == nil, let data = leaf.ink, let strokes = try? PKDrawing(data: data) else { return }
            drawing = strokes
            leaf.ink = nil
            at = 0
        }
        let box = drawing.bounds.insetBy(dx: -3, dy: -3).intersection(CGRect(origin: .zero, size: pageSize))
        guard !box.isEmpty else { return }
        let shift = CGAffineTransform(translationX: -box.minX, y: -box.minY)
        var piece = Piece("pencil-layer", "Drawing", box.midX, box.midY, box.width, box.height)
        piece.drawing = InkLayer(size: box.size, data: drawing.transformed(using: shift).dataRepresentation())
        leaf.items.insert(piece, at: at)
        next.pages[index] = leaf
        commit(next)
        selected = piece.id
    }

    func saveAsSticker() {
        guard var item = selection else { return }
        item.isDecal = false
        guard let art = Materials.artwork(item) else { return }
        do {
            let name = try Materials.save(art)
            if let layer = item.drawing { try Materials.saveStickerInk(layer, name: name) }
            personalStickers.insert(name, at: 0)
            UserDefaults.standard.set(personalStickers, forKey: "ByHand.StickerRoll")
            remove(keep: false)
            hint("Saved in Stickers → Mine.")
        } catch { self.error = "Couldn’t save this sticker." }
    }

    func remove(keep: Bool) {
        guard let i = activeLeaf.items.firstIndex(where: { $0.id == selected }) else { return }
        var next = book
        let item = next.pages[index].items.remove(at: i)
        if keep { next.scraps.append(item) }
        tool()
        commit(next)
        if keep { hint("Find it in Paper → Mine.") }
    }

    func retrieve(_ id: UUID) {
        guard let i = book.scraps.firstIndex(where: { $0.id == id }) else { return }
        var next = book
        var item = next.scraps.remove(at: i)
        item.center = CGPoint(x: 300, y: 400)
        next.pages[index].items.append(item)
        tool()
        commit(next)
        selected = item.id
    }

    // MARK: - Tape, cuts and PencilKit

    func strip(from start: CGPoint, to end: CGPoint, page: Int) {
        let d = start.distance(to: end)
        let length = d < 20 ? 165 : d
        let angle: CGFloat = d < 20 ? -4 : atan2(end.y-start.y, end.x-start.x)*180 / .pi
        let image = Materials.tape(length: length, pattern: pattern)
        do {
            let ref = try Materials.save(image)
            var piece = Piece(ref, "Tape", (start.x+end.x)/2, (start.y+end.y)/2,
                              image.size.width, image.size.height, angle)
            piece.wash = tapeColor
            piece.tapePattern = pattern
            let turn = rollTurns[pattern] + length / StripPreview.radius
            rollTurns[pattern] = turn.truncatingRemainder(dividingBy: 2 * .pi)
            put(piece, page: page)
        } catch { self.error = "Unable to save that strip." }
    }

    func divide(_ item: Piece, page: Int, points: [CGPoint], tolerance: CGFloat) {
        let tear = mode == .tear
        guard let i = book.pages[page].items.firstIndex(where: { $0.id == item.id && !$0.fixed }) else { return }
        do {
            guard let parts = try Materials.split(item, points: points, tear: tear, tolerance: tolerance) else {
                hint("Start at one edge and finish at another.")
                return
            }
            var next = book
            next.current = page
            next.pages[page].items.replaceSubrange(i...i, with: parts)
            selected = nil
            commit(next)
            hint("Choose another piece to cut or tear.")
        } catch { self.error = "Couldn't separate the pieces. Your original is untouched." }
    }

    func draw(_ update: InkUpdate, leaf: UUID, revision: UUID) {
        guard revision == self.revision, let i = book.pages.firstIndex(where: { $0.id == leaf }) else { return }
        var next = book
        update.apply(to: &next.pages[i])
        guard next.pages[i] != book.pages[i] else { return }
        next.current = i
        commit(next)
    }
}
