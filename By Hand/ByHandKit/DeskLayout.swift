import Foundation

// All hit tests, paper cuts and saved positions use the same 600 x 800 page.
struct DeskLayout {
    let size: CGSize
    let first: Int
    let count: Int
    let scale: CGFloat
    let book: CGRect
    let rails: Bool
    let railWidth: CGFloat
    let strideSize: Int
    let last: Int
    var pages: Range<Int> { first..<(min(first + count - 1, last) + 1) }

    init(_ size: CGSize, index: Int, read: Bool, last: Int = 999, camera: DeskZoom = DeskZoom()) {
        self.size = size
        let wide = size.width >= 850 && size.width > size.height * 1.30
        // In the reader, an empty left side lets the cover turn into the first spread.
        self.last = last
        let paired = wide && (read || index > 0)
        strideSize = paired ? 2 : 1
        let singleEnd = !read && index == last && !last.isMultiple(of: 2)
        let columns = paired && !singleEnd ? 2 : 1
        let show = size.width > 630 && size.height > 385 && !read
        let spaces: CGFloat = show ? (columns == 2 ? 0.68 : 0.62) : 0.89
        let zoom = max(0.03, min(size.height*0.925/800, size.width*spaces/(600*CGFloat(columns))))
        let width = 600*CGFloat(columns)*zoom * camera.factor
        let height = 800*zoom * camera.factor
        book = CGRect(x: (size.width-width)/2 + camera.offset.x, y: (size.height-height)/2 + camera.offset.y, width: width, height: height)
        first = columns == 2 && index > 0 ? index - (index - 1) % 2 : index
        count = columns
        rails = show
        scale = zoom * camera.factor
        railWidth = max(0, min((size.width-width)/2-22, height*0.27))
    }

    func page(at point: CGPoint) -> Int? {
        guard book.contains(point) else { return nil }
        return first + (count == 2 && point.x >= book.midX ? 1 : 0)
    }
    func point(_ position: CGPoint, on page: Int) -> CGPoint {
        CGPoint(x: (position.x-book.minX)/scale - CGFloat(page-first)*600,
                y: (position.y-book.minY)/scale)
    }
    func middle(_ page: Int) -> CGPoint {
        CGPoint(x: book.minX+(CGFloat(page-first)*600+300)*scale, y: book.midY)
    }
    func destination(_ step: Int) -> Int {
        if first == 0 && step > 0 { return 1 }
        if first == 1 && step < 0 { return 0 }
        return first + step * strideSize
    }
}

// Anchoring and panning share the page geometry used for drawing and hit testing.
struct DeskZoom: Equatable {
    static let enlargedFactor: CGFloat = 2
    var factor: CGFloat = 1
    var offset: CGPoint = .zero

    func adjusted(to next: CGFloat, start: CGPoint, end: CGPoint, base: DeskLayout) -> DeskZoom {
        guard next > 1 else { return DeskZoom() }
        func axis(_ from: CGFloat, _ to: CGFloat, _ previous: CGFloat,
                  _ length: CGFloat, _ paper: CGFloat) -> CGFloat {
            let limit = max(0, (paper * next - length) / 2 + 24)
            let value = to - length / 2 - (from - length / 2 - previous) * next / factor
            return min(limit, max(-limit, value))
        }
        let x = axis(start.x, end.x, offset.x, base.size.width, base.book.width)
        let y = axis(start.y, end.y, offset.y, base.size.height, base.book.height)
        return DeskZoom(factor: next, offset: CGPoint(x: x, y: y))
    }
}
