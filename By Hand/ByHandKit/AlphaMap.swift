import UIKit

// A one-channel lookup prevents an invisible corner of a sticker from grabbing the finger.
final class AlphaMap {
    let width: Int
    let height: Int
    let bytes: [UInt8]

    init?(_ image: UIImage) {
        guard let source = image.cgImage else { return nil }
        let w = source.width, h = source.height
        guard w > 0, h > 0 else { return nil }
        var samples = [UInt8](repeating: 0, count: w*h*4)
        let ok = samples.withUnsafeMutableBytes { p -> Bool in
            guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                    bytesPerRow: w*4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            else { return false }
            c.draw(source, in: CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h)))
            return true
        }
        guard ok else { return nil }
        width = w
        height = h
        bytes = stride(from: 3, to: samples.count, by: 4).map { samples[$0] }
    }

    func contains(_ p: CGPoint, _ size: CGSize) -> Bool {
        guard CGRect(origin: .zero, size: size).contains(p) else { return false }
        let x = min(width-1, Int(p.x/size.width*CGFloat(width)))
        let y = min(height-1, Int(p.y/size.height*CGFloat(height)))
        return bytes[y*width+x] > 28
    }
    func ring(_ p: CGPoint, _ size: CGSize, _ r: CGFloat, lookingForInk: Bool) -> Bool {
        for i in 0..<16 {
            let a = CGFloat(i) * .pi/8
            if contains(p.shifted(r*cos(a), r*sin(a)), size) == lookingForInk { return true }
        }
        return false
    }
    var bounds: CGRect? {
        var left = width, right = -1, top = height, bottom = -1, count = 0
        for y in 0..<height {
            let offset = y*width
            for x in 0..<width where bytes[offset+x] > 30 {
                count += 1
                left = min(left, x)
                right = max(right, x)
                top = min(top, y)
                bottom = max(bottom, y)
            }
        }
        guard count > 200, right-left > 8, bottom-top > 8 else { return nil }
        return CGRect(x: CGFloat(left), y: CGFloat(top), width: CGFloat(right-left+1), height: CGFloat(bottom-top+1))
    }
}

// The hit map doubles as the ink stencil. Runs are joined vertically so a
// rectangular photograph costs one rectangle, even at camera resolution.
extension AlphaMap {
    func silhouette(in size: CGSize) -> CGPath {
        let columns = max(1, min(width, Int(ceil(size.width * 1.4))))
        let rows = max(1, min(height, Int(ceil(size.height * 1.4))))
        let dx = size.width / CGFloat(columns), dy = size.height / CGFloat(rows)
        var active = [Range<Int>: Int]()
        let shape = CGMutablePath()
        for y in 0...rows {
            var next = [Range<Int>: Int]()
            if y < rows {
                let offset = min(height - 1, (2 * y + 1) * height / (2 * rows)) * width
                var first: Int?
                for x in 0...columns {
                    let pixel = min(width - 1, (2 * x + 1) * width / (2 * columns))
                    if x < columns && bytes[offset + pixel] > 28 {
                        if first == nil { first = x }
                    } else if let start = first {
                        let run = start..<x
                        next[run] = active[run] ?? y
                        first = nil
                    }
                }
            }
            for (run, start) in active where next[run] == nil {
                let x0 = CGFloat(run.lowerBound) * dx
                let y0 = CGFloat(start) * dy
                shape.addRect(CGRect(x: x0, y: y0,
                                     width: CGFloat(run.upperBound) * dx - x0,
                                     height: CGFloat(y) * dy - y0))
            }
            active = next
        }
        return shape.normalized(using: .winding)
    }
}
