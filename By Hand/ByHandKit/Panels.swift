import SwiftUI

struct PageList: View {
    @ObservedObject var desk: DeskStore
    @Environment(\.dismiss) private var dismiss
    @State private var caption = ""
    @State private var deletion: Int?
    @State private var appearance = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        desk.go(0)
                        dismiss()
                    } label: {
                        HStack(spacing: 14) {
                            PagePreview(page: desk.book.pages[0], title: desk.book.title)
                                .frame(width: 57, height: 76).clipShape(RoundedRectangle(cornerRadius: 4))
                            Text("Cover").font(.headline)
                            Spacer()
                            if desk.index == 0 { Image(systemName: "checkmark") }
                        }
                    }
                }
                if !desk.reading {
                    Section {
                        Button {
                            desk.addPage()
                            dismiss()
                        } label: { Label("Insert page after " + desk.book.label(desk.index), systemImage: "doc.badge.plus") }
                    }
                    if desk.index > 0 {
                        Section {
                            Button(role: .destructive) { deletion = desk.index } label: {
                                Label("Delete page \(desk.index)", systemImage: "trash")
                            }
                        }
                    }
                    Section {
                        Button {
                            appearance = true
                        } label: {
                            Label(desk.index == 0 ? "Design cover" : "Page appearance", systemImage: "paintpalette")
                        }
                    }
                    Section("\(desk.book.label(desk.index)) description for EPUB") {
                        TextField("What’s on this page?", text: $caption, axis: .vertical).lineLimit(1...5)
                        Button("Save description") {
                            desk.describe(caption)
                            dismiss()
                        }.disabled(caption == desk.activeLeaf.caption)
                    }
                }
                Section("Contents") {
                    ForEach(1..<desk.book.pages.count, id: \.self) { i in
                        let leaf = desk.book.pages[i]
                        Button {
                            desk.go(i)
                            dismiss()
                        } label: {
                            HStack(spacing: 16) {
                                PagePreview(page: leaf, title: desk.book.title)
                                    .frame(width: 57, height: 76).clipShape(RoundedRectangle(cornerRadius: 4))
                                VStack(alignment: .leading) {
                                    Text("Page \(i)").font(.headline)
                                    if !leaf.caption.isEmpty {
                                        Text(leaf.caption).foregroundStyle(.secondary).font(.footnote).lineLimit(3)
                                    }
                                }
                                Spacer()
                                if desk.index == i { Image(systemName: "checkmark") }
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if !desk.reading {
                                Button("Delete", role: .destructive) { deletion = i }
                            }
                        }
                    }
                }
            }
            .alert("Delete page \(deletion ?? 0)?", isPresented: Binding(
                get: { deletion != nil }, set: { if !$0 { deletion = nil } }
            ), presenting: deletion) { number in
                Button("Delete", role: .destructive) { desk.deletePage(number); dismiss() }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("You can undo this in the editor. A scrapbook keeps at least one blank page.")
            }
            .sheet(isPresented: $appearance) { PaperInspector(desk: desk).preferredColorScheme(.light) }
            .onAppear { caption = desk.activeLeaf.caption }
            .navigationTitle("Pages")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
    }
}


struct NoteEditor: View {
    @ObservedObject var desk: DeskStore
    let original: Piece?
    @State private var note: String
    @State private var color: Pigment?
    @State private var face: LetterStyle
    @State private var size: Double
    @FocusState private var active: Bool
    @Environment(\.dismiss) private var dismiss

    init(desk: DeskStore, original: Piece?) {
        self.desk = desk
        self.original = original
        _note = State(initialValue: original?.text ?? "")
        _color = State(initialValue: original?.wash ?? original?.ink ?? desk.color)
        _face = State(initialValue: original?.letterStyle ?? .script)
        _size = State(initialValue: original?.pointSize ?? 38)
    }

    var body: some View {
        let clean = note.trimmingCharacters(in: .whitespacesAndNewlines)
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    TextField("Write something…", text: $note, axis: .vertical)
                        .textFieldStyle(.plain).font(.title2).focused($active).lineLimit(1...4)
                        .onChange(of: note) { _, v in note = String(v.prefix(100)) }
                    Divider()
                    let preview = Lettering.render(clean.isEmpty ? "By Hand" : clean, face: face,
                                                   size: size, ink: color ?? desk.color)
                    Image(uiImage: preview).resizable().scaledToFit()
                        .frame(maxWidth: preview.size.width, maxHeight: 120)
                        .frame(maxWidth: .infinity, minHeight: 95)
                        .background(.secondary.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
                    TypeControls(face: $face, size: $size)
                    Swatches(label: "Letter color", color: $color, allowReset: false)
                    if face == .cutouts {
                        Text("Each letter gets its own piece of paper. Short words work best.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }.padding(24).frame(maxWidth: 490).frame(maxWidth: .infinity)
            }
            .background { PaperWall() }
            .navigationTitle("Text").navigationBarTitleDisplayMode(.inline)
            .onAppear { active = true }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(original == nil ? "Place" : "Save") {
                        desk.color = color ?? desk.color
                        desk.write(clean, style: face, size: size, editing: original)
                        dismiss()
                    }.disabled(clean.isEmpty)
                }
            }
        }
    }
}


// The page draws back to front, while the list presents the frontmost item first.
struct LayerList: View {
    @ObservedObject var desk: DeskStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(desk.activeLeaf.items.reversed())) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Button {
                                    desk.selected = item.id
                                    dismiss()
                                } label: {
                                    HStack {
                                        Image(uiImage: Materials.preview(item) ?? UIImage())
                                            .resizable().scaledToFit().frame(width: 44, height: 48)
                                        Text(item.text ?? (item.label == "Photo" ? "Print" : item.label))
                                            .lineLimit(2).foregroundStyle(Color.primary)
                                    }
                                }
                                Spacer()
                                Button { desk.reorder(item.id, by: 1) } label: { DeskIcon("chevron.up") }
                                    .disabled(desk.activeLeaf.items.last?.id == item.id)
                                    .accessibilityLabel("Bring forward")
                                Button { desk.reorder(item.id, by: -1) } label: { DeskIcon("chevron.down") }
                                    .disabled(desk.activeLeaf.items.first?.id == item.id)
                                    .accessibilityLabel("Send backward")
                            }
                            if item.drawing != nil && !item.isLooseInk {
                                Button("Separate drawing") { desk.liftInk(from: item.id) }
                            }
                        }.buttonStyle(.borderless)
                    }
                    if desk.activeLeaf.ink != nil {
                        Button { desk.liftInk(from: nil) } label: {
                            Label("Lift drawing from page", systemImage: "scribble.variable")
                        }
                    }
                    if desk.activeLeaf.items.isEmpty && desk.activeLeaf.ink == nil {
                        Text("Add a print, some lettering or a drawing to start layering.")
                    }
                } header: {
                    Text("Front to back")
                } footer: {
                    Text("The top item appears in front. Drawings travel with their surface until you separate them. You can still erase them afterwards.")
                }
            }
            .navigationTitle("Layers").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
