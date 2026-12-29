import Foundation

// This file only sees finished page images and their descriptions.
// The original photo, desk controls and loose pieces never enter the archive.
enum BookExport {
    static func write(to url: URL, title: String, descriptions: [String], render: (Int) throws -> Data) throws {
        guard !descriptions.isEmpty, descriptions.count < 1000 else { throw CocoaError(.fileWriteUnknown) }
        var zip = StoredZIP()
        zip.text("mimetype", "application/epub+zip")
        zip.text("META-INF/container.xml", """
        <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
          <rootfiles><rootfile full-path="book.opf" media-type="application/oebps-package+xml"/></rootfiles>
        </container>
        """)
        var items = "", spine = "", links = ""
        for i in descriptions.indices {
            let n = i + 1
            let alt = escape(descriptions[i].isEmpty ? "Scrapbook page \(n)" : descriptions[i])
            let cover = n == 1 ? " properties=\"cover-image\"" : ""
            items += """
            <item id="img\(n)" href="art\(n).png" media-type="image/png"\(cover)/>
            <item id="p\(n)" href="p\(n).xhtml" media-type="application/xhtml+xml"/>
            """
            spine += "<itemref idref=\"p\(n)\"/>"
            links += "<li><a href=\"p\(n).xhtml\">Page \(n)</a></li>"
            zip.add("art\(n).png", try render(i))
            zip.text("p\(n).xhtml", """
            <html xmlns="http://www.w3.org/1999/xhtml" xml:lang="en">
            <head><title>Page \(n)</title>
            <meta name="viewport" content="width=1200,height=1600"/>
            <style>html,body,img {margin:0;padding:0;width:1200px;height:1600px;display:block}</style>
            </head><body><img src="art\(n).png" alt="\(alt)"/></body></html>
            """)
        }
        zip.text("nav.xhtml", """
        <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">
        <head><title>Contents</title></head>
        <body><nav epub:type="toc"><h1>\(escape(title))</h1><ol>\(links)</ol></nav></body></html>
        """)
        let date = ISO8601DateFormatter().string(from: Date())
        zip.text("book.opf", """
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid">
        <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
        <dc:identifier id="uid">urn:uuid:\(UUID().uuidString)</dc:identifier>
        <dc:title>\(escape(title))</dc:title><dc:language>en</dc:language>
        <meta property="dcterms:modified">\(date)</meta>
        <meta property="rendition:layout">pre-paginated</meta>
        </metadata>
        <manifest><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
        \(items)</manifest><spine>\(spine)</spine></package>
        """)
        try zip.finish().write(to: url, options: .atomic)
    }

    static func escape(_ text: String) -> String {
        text.components(separatedBy: .controlCharacters).joined(separator: " ")
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

// EPUB is a ZIP with an uncompressed first entry. PNGs are already compressed.
// This small writer only creates archives of known local files, with ASCII paths.
private struct StoredZIP {
    private var bytes = Data()
    private var directory = Data()
    private var count: UInt16 = 0

    mutating func text(_ path: String, _ text: String) { add(path, Data(text.utf8)) }

    mutating func add(_ path: String, _ data: Data) {
        let name = Data(path.utf8), offset = UInt32(bytes.count)
        let size = UInt32(data.count)
        var info = Data()
        info.put16(20) // ZIP version
        info.put16(0)  // flags
        info.put16(0)  // stored
        info.put16(0)  // midnight
        info.put16(33) // Jan 1, 1980
        info.put32(Self.checksum(data))
        info.put32(size)
        info.put32(size)
        info.put16(UInt16(name.count))
        info.put16(0)  // no extra fields
        bytes.put32(0x04034b50)
        bytes.append(info)
        bytes.append(name)
        bytes.append(data)
        directory.put32(0x02014b50)
        directory.put16(20)
        directory.append(info)
        directory.append(Data(repeating: 0, count: 10))
        directory.put32(offset)
        directory.append(name)
        count += 1
    }

    mutating func finish() -> Data {
        let offset = UInt32(bytes.count)
        bytes.append(directory)
        bytes.put32(0x06054b50)
        bytes.put32(0)
        bytes.put16(count)
        bytes.put16(count)
        bytes.put32(UInt32(directory.count))
        bytes.put32(offset)
        bytes.put16(0)
        return bytes
    }

    private static let table: [UInt32] = (0..<256).map { n in
        var x = UInt32(n)
        for _ in 0..<8 { x = x & 1 == 0 ? x >> 1 : (x >> 1) ^ 0xedb88320 }
        return x
    }

    private static func checksum(_ data: Data) -> UInt32 {
        var value = UInt32.max
        for byte in data { value = (value >> 8) ^ table[Int((value ^ UInt32(byte)) & 255)] }
        return ~value
    }
}

private extension Data {
    mutating func put16(_ n: UInt16) {
        append(UInt8(truncatingIfNeeded: n))
        append(UInt8(truncatingIfNeeded: n >> 8))
    }

    mutating func put32(_ n: UInt32) {
        put16(UInt16(truncatingIfNeeded: n))
        put16(UInt16(truncatingIfNeeded: n >> 16))
    }
}
