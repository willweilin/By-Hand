import SwiftUI

// ColorPicker may emit many intermediate values. Edit a local copy and save once.
struct PaperInspector: View {
    @ObservedObject var desk: DeskStore
    @Environment(\.dismiss) private var dismiss
    @State private var stock: Pigment?
    @State private var jacket: Jacket
    @State private var title: String
    @State private var smallType = false
    @FocusState private var typing: Bool
    private let cover: Bool

    init(desk: DeskStore) {
        self.desk = desk
        cover = desk.index == 0
        _title = State(initialValue: desk.book.title)
        _stock = State(initialValue: desk.activeLeaf.paper)
        _jacket = State(initialValue: desk.activeLeaf.jacket ?? Jacket())
    }

    private var preview: Leaf {
        var leaf = desk.activeLeaf
        leaf.paper = stock
        if cover { leaf.jacket = jacket }
        return leaf
    }

    var body: some View {
        let clean = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    PagePreview(page: preview, title: clean, scale: 0.68)
                        .frame(width: typing ? 108 : 156, height: typing ? 144 : 208).clipShape(RoundedRectangle(cornerRadius: 8))
                        .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
                    group(cover ? "Cover color" : "Page color") {
                        Swatches(label: "Paper color", color: $stock, allowReset: !cover)
                    }
                    if cover {
                        Picker("Finish", selection: $jacket.finish) {
                            ForEach(Jacket.Finish.allCases, id: \.self) { style in Text(style.rawValue).tag(style) }
                        }.pickerStyle(.segmented)
                        VStack(alignment: .leading, spacing: 14) {
                            Toggle("Show lettering", isOn: $jacket.showTitle)
                            if jacket.showTitle {
                                Picker("Edit", selection: $smallType) {
                                    Text("Title").tag(false)
                                    Text("Subtitle").tag(true)
                                }.pickerStyle(.segmented)
                            }
                            if smallType && jacket.showTitle {
                                TextField("A line underneath", text: $jacket.subtitle)
                                    .font(.system(.title2, design: .serif))
                                    .focused($typing)
                                    .onChange(of: jacket.subtitle) { _, v in jacket.subtitle = String(v.prefix(40)) }
                            } else {
                                TextField("Scrapbook title", text: $title)
                                    .font(.system(.title2, design: .serif))
                                    .focused($typing)
                                    .onChange(of: title) { _, v in title = String(v.prefix(48)) }
                            }
                            Divider()
                            if jacket.showTitle {
                                TypeControls(face: Binding(get: {
                                    smallType ? (jacket.subtitleStyle ?? .modern) : (jacket.titleStyle ?? .editorial)
                                }, set: { value in
                                    if smallType { jacket.subtitleStyle = value } else { jacket.titleStyle = value }
                                }), size: Binding(get: {
                                    smallType ? (jacket.subtitleSize ?? 24) : (jacket.titleSize ?? 48)
                                }, set: { value in
                                    if smallType { jacket.subtitleSize = value } else { jacket.titleSize = value }
                                }))
                                Swatches(label: "Letter color", color: $jacket.titleColor)
                            }
                        }
                        .textFieldStyle(.plain)
                        .padding(16).background(.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 21))
                        Text("Use any desk tool on the cover to add photos, stickers and handwriting.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: 430).padding(.horizontal, 20).padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }
            .background { PaperWall() }
            .navigationTitle(cover ? "Cover" : desk.book.label(desk.index))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        jacket.subtitle = String(jacket.subtitle.prefix(40))
                        desk.setPaper(stock, jacket: cover ? jacket : nil, title: clean)
                        dismiss()
                    }.disabled(clean.isEmpty)
                }
            }
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder contents: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.medium))
            contents()
        }
    }
}

struct WashInspector: View {
    @ObservedObject var desk: DeskStore
    @Environment(\.dismiss) private var dismiss
    @State private var piece: Piece
    init(desk: DeskStore, piece: Piece) {
        self.desk = desk
        _piece = State(initialValue: piece)
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Image(uiImage: Materials.preview(piece) ?? UIImage())
                        .resizable().scaledToFit().frame(height: 196)
                        .shadow(color: .black.opacity(0.2), radius: 4, y: 3)
                    Swatches(label: "Color wash", color: $piece.wash)
                    Toggle("White sticker border", isOn: Binding(
                        get: { piece.isDecal == true }, set: { piece.isDecal = $0 }
                    ))
                    Button("Restore original color") { piece.wash = nil }
                        .disabled(piece.wash == nil).deskPress()
                }.frame(maxWidth: 380).padding(22).frame(maxWidth: .infinity)
            }
            .background { PaperWall() }
            .navigationTitle("Color wash").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        desk.styleSelection(wash: piece.wash, sticker: piece.isDecal == true)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
