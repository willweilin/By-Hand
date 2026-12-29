import SwiftUI

struct ExportPanel: View {
    @Environment(\.dismiss) private var dismiss
    let book: Journal
    @State private var selected: Set<Int>
    @State private var epub = true
    @State private var result: ShareItem?
    @State private var busy = false
    @State private var failure: String?

    init(book: Journal, current: Int) {
        self.book = book
        _selected = State(initialValue: [current])
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Picker("Format", selection: $epub) {
                    Text("EPUB").tag(true)
                    Text("PNG pages").tag(false)
                }.pickerStyle(.segmented)
                if epub {
                    ScrollView {
                        VStack(spacing: 20) {
                            PagePreview(page: book.pages[0], title: book.title, scale: 0.85)
                                .frame(width: 177, height: 236)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .shadow(color: .black.opacity(0.22), radius: 8, y: 5)
                            Label("Read in Apple Books", systemImage: "book")
                                .font(.system(.title2, design: .serif, weight: .semibold))
                            Text("Share the whole scrapbook as a fixed-layout EPUB. Choose Books from the share sheet to flip through it, or save the file for later.")
                                .multilineTextAlignment(.center)
                            Text("Includes the cover. Empty pages at the end are skipped.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }.padding(.vertical, 18).frame(maxWidth: 390).frame(maxWidth: .infinity)
                    }
                } else {
                    HStack {
                        Text("\(selected.count) selected").font(.headline)
                        Spacer()
                        Button(selected.count == book.pages.count ? "Clear" : "Select all") {
                            selected = selected.count == book.pages.count ? [] : Set(book.pages.indices)
                        }.foregroundStyle(Chrome.accent).deskPress()
                    }
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100, maximum: 162), spacing: 13)], spacing: 16) {
                            ForEach(book.pages.indices, id: \.self) { i in
                                Button {
                                    if selected.contains(i) { selected.remove(i) }
                                    else { selected.insert(i) }
                                } label: {
                                    VStack {
                                        PagePreview(page: book.pages[i], title: book.title)
                                            .equatable().aspectRatio(0.75, contentMode: .fit)
                                            .clipShape(RoundedRectangle(cornerRadius: 5))
                                            .overlay(alignment: .topTrailing) {
                                                Image(systemName: selected.contains(i) ? "checkmark.circle.fill" : "circle")
                                                    .foregroundStyle(Chrome.accent).background(.white, in: Circle())
                                                    .font(.title2).padding(6)
                                            }
                                        Text(book.label(i)).font(.caption)
                                    }
                                }.deskPress().accessibilityValue(selected.contains(i) ? "Selected" : "Unselected")
                            }
                        }.padding(4)
                    }
                }
                if let failure { Text(failure).font(.footnote).foregroundStyle(.red) }
                Button {
                    busy = true
                    failure = nil
                    Task { @MainActor in
                        await Task.yield()
                        defer { busy = false }
                        do { result = ShareItem(files: try makeFiles()) }
                        catch { failure = "Couldn’t create the files. Try fewer pages or check device storage." }
                    }
                } label: {
                    HStack {
                        if busy { ProgressView().tint(.white) }
                        Text(busy ? "Preparing…" : (epub ? "Share EPUB" : "Share PNG files")).font(.headline)
                    }.frame(maxWidth: .infinity).deskBar(prominent: true)
                }.deskPress().disabled(!epub && selected.isEmpty)
            }
            .padding(20).disabled(busy)
            .background { PaperWall() }
            .navigationTitle("Share book").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .sheet(item: $result) { item in ShareSheet(files: item.files).preferredColorScheme(.light) }
        }
    }

    private func makeFiles() throws -> [URL] {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = book.title.replacingOccurrences(of: "/", with: "-")
        if epub {
            let file = folder.appendingPathComponent("\(name).epub")
            let descriptions = book.pages.prefix(book.exportCount).enumerated().map { i, leaf in
                leaf.caption.isEmpty ? (i == 0 ? book.title : book.label(i)) : leaf.caption
            }
            try BookExport.write(to: file, title: book.title, descriptions: descriptions) { i in
                try autoreleasepool { try Materials.render(book.pages[i], title: book.title) }
            }
            return [file]
        }
        return try selected.sorted().map { i in
            let file = folder.appendingPathComponent("\(name) \(book.label(i)).png")
            try autoreleasepool {
                try Materials.render(book.pages[i], title: book.title).write(to: file, options: .atomic)
            }
            return file
        }
    }
}
