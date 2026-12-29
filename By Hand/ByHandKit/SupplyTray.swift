import SwiftUI

private struct Peel {
    let name: String
    let position: CGPoint
    let distance: CGFloat
}

struct SupplyTray: View {
    @State private var collection = 0
    @State private var stickerPage = 0
    @State private var saved = false
    @State private var managing = false
    @State private var deleting: String?
    @State private var word = ""
    @ObservedObject var desk: DeskStore
    let layout: DeskLayout
    let kind: Tray
    var bottomExtension: CGFloat = 0
    @State private var peel: Peel?
    private var lifted: Bool { (peel?.distance ?? 0) >= 52 }

    var body: some View {
        let w = min(415, layout.size.width - 16)
        let contentHeight: CGFloat = kind == .paper ? 420 : (collection == 1 ? 380 : (collection == 2 ? 350 : 335))
        let h = min(max(120, layout.size.height - 10), contentHeight)
        ZStack {
            Color.clear.contentShape(Rectangle()).onTapGesture { desk.tray = nil }
            VStack(spacing: 9) {
                HStack {
                    Text(kind == .paper ? "Paper & scraps" : "Stickers").font(.title3.bold())
                    Spacer()
                    Button { managing.toggle() } label: {
                        DeskIcon(managing ? "checkmark" : "checkmark.circle", 38).deskBar(prominent: managing)
                    }.accessibilityLabel(managing ? "Finish selecting" : "Select supplies to remove")
                    Button { desk.tray = nil } label: { DeskIcon("xmark", 39).deskBar() }
                        .accessibilityLabel("Close tray")
                }
                ScrollView {
                    VStack(spacing: 10) {
                        if kind == .stickers { stickerTray }
                        else { paperTray }
                        if managing {
                            Button("Restore built-in " + (kind == .paper ? "paper" : "stickers")) {
                                let presets = kind == .paper ? Materials.papers.indices.map { "sheet\($0)" } + (0..<6).map { "stock\($0)" }
                                    : StudioArt.stars + StudioArt.words + Materials.stickers
                                desk.hiddenSupplies.subtract(presets)
                            }.font(.footnote).foregroundStyle(Chrome.accent)
                        }
                    }
                }.scrollBounceBehavior(.basedOnSize)
            }
            .deskPress()
            .padding(14)
            .frame(width: w, height: h)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26))
            .shadow(color: .black.opacity(0.22), radius: 14, y: 5)
            .opacity(lifted ? 0.12 : 1)
            .position(x: layout.size.width / 2, y: layout.size.height + bottomExtension - h / 2 - 5)
            if let peel, lifted {
                artwork(peel.name)
                    .frame(width: 115, height: 115)
                    .rotationEffect(.degrees(-8)).shadow(radius: 8, y: 8)
                    .position(peel.position).allowsHitTesting(false)
            }
        }.frame(width: layout.size.width, height: layout.size.height + bottomExtension)
        .alert("Remove from this tray?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { key in
            Button("Remove", role: .destructive) { desk.discardSupply(key); stickerPage = 0 }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("Copies already on a page will stay there.") }
    }

    @ViewBuilder private var stickerTray: some View {
        Picker("Sticker collection", selection: $collection) {
            Text("Studio").tag(0)
            Text("Words").tag(1)
            Text("Mine").tag(2)
        }.pickerStyle(.segmented).onChange(of: collection) { _, _ in stickerPage = 0 }
        if collection == 2 && !managing {
            HStack(spacing: 12) {
                Button {
                    desk.tool()
                    desk.sheet = .keyboard
                } label: { DeskIcon("keyboard").deskBar() }
                .accessibilityLabel("Keyboard stickers")
                Button {
                    desk.tool()
                    desk.sheet = .stickerPhoto
                } label: { DeskIcon("photo.badge.plus").deskBar() }
                .accessibilityLabel("Make a photo sticker")
            }
        }
        if !managing {
            Swatches(label: "Sticker wash", color: $desk.stickerColor)
            if collection == 1 { wordMaker }
        }
        let inventory = [StudioArt.stars + Materials.stickers, StudioArt.words, desk.personalStickers]
        let stickers = inventory[collection].filter { !desk.hiddenSupplies.contains($0) }
        if stickers.isEmpty {
            Text("Use the keyboard, make a print or save a scrap as a sticker.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(12)
        }
        let start = stickerPage * 6
        let batch = Array(stickers.dropFirst(start).prefix(6))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 7) {
            ForEach(batch, id: \.self) { name in
                if managing {
                    Button { deleting = name } label: {
                        artwork(name).frame(height: 65).overlay(alignment: .topTrailing) { trash }
                    }
                } else { decal(name, height: 68) }
            }
        }
        if stickers.count > 6 {
            HStack {
                Button { stickerPage -= 1 } label: { DeskIcon("chevron.left") }.disabled(stickerPage == 0)
                Text("\(stickerPage + 1) / \((stickers.count + 5) / 6)").font(.footnote)
                Button { stickerPage += 1 } label: { DeskIcon("chevron.right") }
                    .disabled(start + 6 >= stickers.count)
            }
        } else if !managing && collection != 1 {
            Text("Drag to peel or tap to place.").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var trash: some View {
        Image(systemName: "minus.circle.fill").foregroundStyle(.white, .red).font(.title3)
    }

    private var wordMaker: some View {
        let clean = word.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(spacing: 8) {
            HStack {
                TextField("Your own words", text: $word)
                    .textFieldStyle(.plain).submitLabel(.done)
                    .onChange(of: word) { _, text in word = String(text.prefix(18)) }
                    .onSubmit { if !clean.isEmpty { desk.makeWord(clean) } }
                Button { desk.makeWord(clean) } label: {
                    Text("Add word").padding(.horizontal, 14).deskBar(prominent: true)
                }.disabled(clean.isEmpty)
            }.padding(.leading, 10)
            if !clean.isEmpty {
                Image(uiImage: Lettering.render(clean, face: .cutouts, size: 52,
                                                 ink: desk.stickerColor ?? .coral))
                    .resizable().scaledToFit().frame(height: 63)
            }
        }
    }

    private func artwork(_ name: String) -> some View {
        let image = desk.decal(name).flatMap { Materials.preview($0) }
        return Image(uiImage: image ?? UIImage()).resizable().scaledToFit()
    }

    private func decal(_ name: String, height: CGFloat) -> some View {
        let fraction = peel?.name == name ? min(1, (peel?.distance ?? 0)/52) : 0
        return artwork(name)
            .frame(maxWidth: .infinity).frame(height: height)
            .mask(alignment: .top) { Rectangle().frame(height: height*(1-fraction)) }
            .overlay(alignment: .top) {
                if fraction > 0 && fraction < 1 {
                    Capsule().fill(LinearGradient(colors: [.gray, .white], startPoint: .bottom, endPoint: .top))
                        .frame(width: 54, height: 4+15*fraction)
                        .offset(y: max(0, height*(1-fraction)-9))
                }
            }
            .shadow(color: .black.opacity(0.22), radius: 3, y: 2)
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("desk"))
                .onChanged { value in
                    peel = Peel(name: name, position: value.location,
                                distance: value.location.distance(to: value.startLocation))
                }
                .onEnded { value in
                    peel = nil
                    let d = value.location.distance(to: value.startLocation)
                    if d < 9 { desk.sticker(name, page: desk.index, at: CGPoint(x: 300, y: 405)) }
                    else if d >= 52, let n = layout.page(at: value.location) {
                        desk.sticker(name, page: n, at: layout.point(value.location, on: n))
                    }
                })
            .accessibilityLabel(name.hasSuffix(".png") ? "Place personal sticker" : "Peel " + name)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { desk.sticker(name, page: desk.index, at: CGPoint(x: 300, y: 405)) }
    }

    @ViewBuilder private var paperTray: some View {
        Picker("Source", selection: $saved) {
            Text("New paper").tag(false)
            Text("Mine (\(desk.book.scraps.count))").tag(true)
        }.pickerStyle(.segmented)
        if saved && desk.book.scraps.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "tray.and.arrow.down").font(.largeTitle)
                Text("Select a loose piece and tap Save scrap to keep it here.")
                    .font(.subheadline).multilineTextAlignment(.center)
            }.foregroundStyle(.secondary).padding(24)
        } else if saved {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 14) {
                ForEach(desk.book.scraps) { item in
                    Button {
                        if managing { deleting = item.id.uuidString } else { desk.retrieve(item.id) }
                    } label: {
                        Image(uiImage: Materials.preview(item) ?? UIImage())
                            .resizable().scaledToFit().frame(width: 78, height: 72)
                            .overlay(alignment: .topTrailing) { if managing { trash } }
                            .shadow(color: .black.opacity(0.17), radius: 3, y: 2)
                    }.accessibilityLabel("Place " + item.label)
                }
            }.padding(.vertical, 9)
        } else {
            if !managing { Swatches(label: "Paper pigment", color: $desk.paperColor) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 11) {
                ForEach(Materials.papers.indices, id: \.self) { i in
                    let key = "sheet\(i)"
                    if !desk.hiddenSupplies.contains(key) {
                        Button {
                            if managing { deleting = key } else { desk.takePaper(i) }
                        } label: {
                            VStack(spacing: 4) {
                                Image(uiImage: Materials.artwork(paperSample(i)) ?? UIImage())
                                    .resizable().scaledToFit().frame(height: 59)
                                    .shadow(color: .black.opacity(0.22), radius: 3, y: 2)
                                    .overlay(alignment: .topTrailing) { if managing { trash } }
                                Text(Materials.papers[i]).font(.caption)
                            }
                        }
                    }
                }
                ForEach(0..<6, id: \.self) { i in
                    let key = "stock\(i)"
                    if !desk.hiddenSupplies.contains(key) {
                        Button {
                            if managing { deleting = key } else { desk.takeTornPaper(i) }
                        } label: {
                            VStack(spacing: 4) {
                                Image(uiImage: Materials.artwork(tornPaperSample(i)) ?? UIImage())
                                    .resizable().scaledToFit().frame(height: 59)
                                    .shadow(color: .black.opacity(0.22), radius: 3, y: 2)
                                    .overlay(alignment: .topTrailing) { if managing { trash } }
                                Text("Torn \(i + 1)").font(.caption)
                            }
                        }
                    }
                }
            }
        }
    }

    private func tornPaperSample(_ index: Int) -> Piece {
        var sample = Piece("BHstock\(index)", "Paper", 0, 0, 326, 249)
        sample.wash = desk.paperColor
        return sample
    }

    private func paperSample(_ index: Int) -> Piece {
        var sample = Piece("BHsheet\(index)", "Paper", 0, 0, 326, 249)
        sample.wash = desk.paperColor
        return sample
    }
}
