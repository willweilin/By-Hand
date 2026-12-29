import Foundation

// A seam is generated once, then reused for both masks.
struct Seam {
    let outline: [CGPoint]
    let fibers: [CGPoint]

    static func rough(_ points: [CGPoint], seed: UInt64) -> [CGPoint] {
        guard let first = points.first else { return [] }
        var result = [first], state = seed
        func segment(_ a: CGPoint, _ b: CGPoint, _ depth: Int) {
            let d = a.distance(to: b)
            guard d > 1.45, depth < 12 else { result.append(b); return }
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let noise = CGFloat(state >> 40) / 16777216 - 0.5
            let m = min(11, pow(d, 0.66)) * noise / d
            let middle = CGPoint(x: (a.x+b.x)/2 - (b.y-a.y)*m,
                                 y: (a.y+b.y)/2 + (b.x-a.x)*m)
            segment(a, middle, depth+1)
            segment(middle, b, depth+1)
        }
        for i in points.indices.dropFirst() { segment(points[i-1], points[i], 0) }
        return result
    }

    // Walk clockwise around the rectangular image boundary to close the first side.
    static func build(_ input: [CGPoint], size: CGSize, seed: UInt64, roughen: Bool = true) -> Seam? {
        let points = input.map { $0.within(size) }
        guard let start = points.first, let end = points.last else { return nil }
        guard start.distance(to: end) > 12 else { return nil }
        let w = size.width, h = size.height, around = 2*(w+h)
        func border(_ p: CGPoint) -> (CGPoint, CGFloat) {
            let d = [p.y, w-p.x, h-p.y, p.x]
            let nearest = d.min() ?? 0
            if d[0] == nearest { return (CGPoint(x: p.x, y: 0), p.x) }
            if d[1] == nearest { return (CGPoint(x: w, y: p.y), w+p.y) }
            if d[2] == nearest { return (CGPoint(x: p.x, y: h), 2*w+h-p.x) }
            return (CGPoint(x: 0, y: p.y), around-p.y)
        }
        let a = border(start), b = border(end)
        let path = [a.0] + points + [b.0]
        let edge = roughen ? rough(path, seed: seed) : path
        var shape = edge
        let corners: [(CGPoint, CGFloat)] = [
            (.zero, 0), (CGPoint(x: w, y: 0), w), (CGPoint(x: w, y: h), w+h), (CGPoint(x: 0, y: h), 2*w+h)
        ]
        let stop = a.1 < b.1 ? a.1 + around : a.1
        for lap in [CGFloat.zero, around] {
            for (p, t) in corners where b.1 < t+lap && t+lap < stop { shape.append(p) }
        }
        return Seam(outline: shape, fibers: edge)
    }
}
