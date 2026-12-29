import Foundation

func run() throws {
    let sample = Journal.firstBook()
    precondition(sample.pages.count == 5 && sample.exportCount == 3)
    precondition(sample.pages[1].items.count == 9 && sample.pages[2].items.count == 7)
    var shelf = LibraryState(books: [sample])
    shelf.books[0].current = 1
    shelf.books[0].scraps = [Piece("BHdisc", "Sticker", 40, 50, 110, 73)]
    shelf.books[0].pages[0].jacket?.finish = .framed
    shelf.books[0].pages[0].jacket?.titleColor = .coral
    shelf.books[0].pages[0].items[0].isDecal = true
    shelf.books[0].pages[1].items[0].wash = Pigment(0x28BDEC)
    shelf.books[0].pages[2].paper = .ivory
    shelf.books[0].pages[0].jacket?.titleStyle = .poster
    shelf.books[0].pages[0].jacket?.titleSize = 52
    shelf.books[0].pages[0].jacket?.subtitleStyle = .script
    shelf.books[0].pages[0].jacket?.subtitleSize = 26
    shelf.books[0].pages[1].items[2].tapePattern = 1
    shelf.books[0].pages[1].items[7].letterStyle = .cutouts
    shelf.books[0].pages[1].items[7].pointSize = 38
    let sampleLayer = InkLayer(size: CGSize(width: 140, height: 62), data: Data([1, 2, 3]))
    shelf.books[0].pages[1].items[0].drawing = sampleLayer
    shelf.books[0].scraps[0].drawing = sampleLayer
    let roundTrip = try LibraryState.load(shelf.encoded())
    precondition(shelf == roundTrip)
    // A 1.1 file lacks all these optional fields. Encoding nil omits their keys.
    var oldShelf = shelf
    oldShelf.books[0].pages[1].items[0].drawing = nil
    oldShelf.books[0].scraps[0].drawing = nil
    oldShelf.books[0].pages[0].jacket = Jacket()
    oldShelf.books[0].pages[1].items[2].tapePattern = nil
    oldShelf.books[0].pages[1].items[7].letterStyle = nil
    oldShelf.books[0].pages[1].items[7].pointSize = nil
    let oldRoundTrip = try LibraryState.load(oldShelf.encoded())
    precondition(oldRoundTrip == oldShelf)
    var legacy = shelf
    legacy.books[0].pages.removeFirst()
    legacy.books[0].pages[0].items[0].fixed = true
    let originalPage = legacy.book.pages[legacy.book.current].id
    let migrated = try LibraryState.load(legacy.encoded())
    precondition(migrated.book.pages.count == 5)
    precondition(migrated.book.pages[migrated.book.current].id == originalPage)
    precondition(!migrated.book.pages[1].items[0].fixed)
    precondition(migrated.book.scraps == legacy.book.scraps)
    let reopened = try LibraryState.load(migrated.encoded())
    precondition(reopened == migrated)
    for size in [CGSize(width: 1024, height: 600), CGSize(width: 768, height: 880),
                 CGSize(width: 390, height: 624), CGSize(width: 1366, height: 890)] {
        for read in [false, true] {
            for index in sample.pages.indices {
                let view = DeskLayout(size, index: index, read: read)
                precondition(view.pages.contains(index))
                precondition(view.pages.allSatisfy { sample.pages.indices.contains($0) })
                if size.width < size.height { precondition(view.count == 1) }
                if index == 0 { precondition(view.destination(1) == 1) }
                if view.first == 1 { precondition(view.destination(-1) == 0) }
                if index > 0 && view.count == 2 { precondition(view.first % 2 == 1) }
                if !read {
                    let p = view.middle(index)
                    precondition(view.page(at: p) == index)
                    precondition(view.point(p, on: index).distance(to: CGPoint(x: 300, y: 400)) < 0.01)
                }
            }
        }
    }
    var working = sample
    working.current = 2
    let pageBefore = working.pages[2].id
    let pageAfter = working.pages[3].id
    working.insertPage()
    precondition(working.current == 3 && working.pageCount == 5)
    precondition(working.pages[2].id == pageBefore && working.pages[4].id == pageAfter)
    let savedOdd = try LibraryState.load(LibraryState(books: [working]).encoded())
    precondition(savedOdd.book == working)
    working.deletePage(3)
    precondition(working.pages == sample.pages)
    working.deletePage(0)
    precondition(working.pages == sample.pages)
    for _ in 0...5 { working.deletePage(1) }
    precondition(working.pageCount == 1 && working.current == 1)
    var empty = savedOdd
    empty.discard(empty.book.id)
    let reopenedEmpty = try LibraryState.load(empty.encoded())
    precondition(reopenedEmpty.valid && reopenedEmpty.books.isEmpty)
    let spread = CGSize(width: 1180, height: 600)
    let last = DeskLayout(spread, index: 5, read: false, last: 5)
    precondition(last.count == 1 && last.destination(-1) == 3)
    let anchor = CGPoint(x: 600, y: 309)
    let base = DeskLayout(spread, index: 1, read: false, last: 5)
    let camera = DeskZoom().adjusted(by: 2.5, start: anchor, end: anchor, base: base)
    let enlarged = DeskLayout(spread, index: 1, read: false, last: 5, camera: camera)
    let initialPoint = base.point(anchor, on: 2)
    precondition(enlarged.point(anchor, on: 2).distance(to: initialPoint) < 0.01)
    precondition(camera.adjusted(by: 0.2, start: anchor, end: anchor, base: base) == DeskZoom())
    var bad = shelf
    bad.books[0].current = -1
    precondition(!bad.valid)
    for degrees in stride(from: -360, through: 360, by: 7) {
        var item = Piece("BHlaunch","Photo",-123,990,440,326,CGFloat(degrees))
        item.resize(1.8,turn: 5)
        let corners = [CGPoint.zero,CGPoint(x: item.size.width,y: 0),
                       CGPoint(x: 0,y: item.size.height),CGPoint(x: item.size.width,y: item.size.height)]
        for p in corners {
            let q = item.onPage(p)
            precondition(q.x >= 7.99 && q.x <= 592.01 && q.y >= 7.99 && q.y <= 792.01)
            precondition(item.local(q).distance(to: p) < 0.0001)
        }
    }
    let path = [CGPoint(x: 0,y: 121),CGPoint(x: 134,y: 150),CGPoint(x: 320,y: 145)]
    let size = CGSize(width: 320,height: 260)
    let tear = Seam.build(path,size: size,seed: 204)!
    let same = Seam.build(path,size: size,seed: 204)!
    let different = Seam.build(path,size: size,seed: 205)!
    precondition(tear.fibers == same.fibers && tear.fibers != different.fibers)
    precondition(tear.fibers.count > path.count && tear.outline.starts(with: tear.fibers))
    let cut = Seam.build(path, size: size, seed: 204, roughen: false)!
    let cutWithAnotherSeed = Seam.build(path, size: size, seed: 205, roughen: false)!
    precondition(Array(cut.fibers.dropFirst().dropLast()) == path)
    precondition(cut.fibers == cutWithAnotherSeed.fibers)
    precondition(cut.outline.starts(with: cut.fibers))
    precondition(Seam.build([],size: size,seed: 42) == nil)
    precondition(Seam.build([.zero,.zero],size: size,seed: 42) == nil)
    precondition(BookExport.escape("a & <b>") == "a &amp; &lt;b&gt;")
    let directory = URL(fileURLWithPath: CommandLine.arguments[1],isDirectory: true)
    let art = URL(fileURLWithPath: CommandLine.arguments[2],isDirectory: true)
    try BookExport.write(to: directory.appendingPathComponent("Sample.epub"),title: "Sun & Water",descriptions: ["Sky","Lake"]) { _ in
        let name = "BHcamera"
        return try Data(contentsOf: art.appendingPathComponent("\(name).imageset/\(name).png"))
    }
    print("Passed • model, covers, migration, navigation, transforms, tear geometry and EPUB creation")
}

try run()
