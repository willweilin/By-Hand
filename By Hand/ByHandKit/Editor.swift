import SwiftUI

struct Editor: View {
    @ObservedObject var desk: DeskStore
    let closeBook: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Namespace private var headerGlass
    @State private var pull: StripPreview?
    @State private var title = ""
    @State private var rename = false
    @State private var switchingMode = false
    @State private var transitionFirst = 0
    @State private var transitionIsBack = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let metrics = EditorMetrics(size, reading: desk.reading)
            let readerIndex = desk.reading && desk.readingBackCover ? desk.backCoverIndex : desk.index
            let base = DeskLayout(metrics.area, index: readerIndex, read: desk.reading,
                                  last: desk.reading ? desk.backCoverIndex : desk.book.pageCount)
            let layout = DeskLayout(metrics.area, index: desk.index, read: false,
                                    last: desk.book.pageCount)
            ZStack(alignment: .topLeading) {
                workspace(layout, base: base)
                    .allowsHitTesting(!switchingMode)
                    .frame(width: metrics.area.width, height: metrics.area.height)
                    .offset(y: metrics.top)
                if !desk.reading, let tray = desk.tray {
                    SupplyTray(desk: desk, layout: layout, kind: tray, bottomExtension: metrics.options)
                        .id(tray)
                        .coordinateSpace(name: "desk")
                        .offset(y: metrics.top)
                }
                header(metrics.compact, editLayout: layout)
                    .frame(width: size.width, height: metrics.top)
                if !desk.reading {
                    ToolOptions(desk: desk, hasSideTools: base.rails)
                        .animation(reducedMotion ? nil : .easeInOut(duration: 0.2), value: desk.mode)
                        .animation(reducedMotion ? nil : .easeInOut(duration: 0.2), value: desk.tray)
                        .animation(reducedMotion ? nil : .easeInOut(duration: 0.2), value: desk.selected != nil)
                        .frame(width: size.width, height: metrics.options)
                        .offset(y: metrics.top + metrics.area.height)
                }
                ToolDock(desk: desk, layout: base, stacked: metrics.stacked)
                    .disabled(switchingMode)
                    .frame(width: size.width, height: metrics.bottom)
                    .offset(y: size.height - metrics.bottom)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .deskPress()
        }
        .sheet(item: $desk.sheet) { sheet in
            Group {
            switch sheet {
            case .photo, .stickerPhoto:
                Printer(sticker: sheet == .stickerPhoto) { image, isSticker in
                    desk.printImage(image, sticker: isSticker)
                }
            case .note: NoteEditor(desk: desk, original: desk.selection)
            case .export: ExportPanel(book: desk.book, current: desk.index)
            case .keyboard: StickerKeyboard { image in desk.printImage(image, sticker: true) }
            case .help: Instructions()
            case .pages: PageList(desk: desk)
            case .paper: PaperInspector(desk: desk)
            case .wash:
                if let item = desk.selection { WashInspector(desk: desk, piece: item) }
            }
            }
            .preferredColorScheme(.light)
        }
        .alert("Scrapbook title", isPresented: $rename) {
            TextField("Title", text: $title)
            Button("Save") {
                let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { desk.rename(String(name.prefix(48))) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func header(_ compact: Bool, editLayout: DeskLayout) -> some View {
        GlassFamily(spacing: 24) {
            ZStack {
                Button {
                    if desk.index == 0 { desk.sheet = .paper }
                    else { title = desk.book.title; rename = true }
                } label: {
                    Text(desk.book.title).font(.system(size: compact ? 15 : 19, weight: .medium, design: .serif))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: compact ? 130 : 260)
                        .padding(.horizontal, compact ? 7 : 14).deskBar()
                }.allowsHitTesting(!desk.reading && !switchingMode)
                HStack(spacing: compact ? 5 : 10) {
                    Button { closeBook() } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "books.vertical")
                            if !compact { Text("Scrapbooks") }
                        }.padding(.horizontal, compact ? 0 : 14)
                            .frame(minWidth: compact ? Chrome.height : 42).deskBar()
                    }.morphingGlass("shelf", in: headerGlass)
                        .accessibilityLabel("Scrapbooks").disabled(switchingMode)
                    Spacer(minLength: 0)
                    if !desk.reading {
                        HStack(spacing: 0) {
                            Button { desk.undo() } label: { DeskIcon("arrow.uturn.backward", compact ? 35 : 44) }
                                .disabled(desk.history.isEmpty).accessibilityLabel("Undo")
                                .keyboardShortcut("z", modifiers: .command)
                            Button { desk.undo(true) } label: { DeskIcon("arrow.uturn.forward", compact ? 35 : 44) }
                                .disabled(desk.redoStack.isEmpty).accessibilityLabel("Redo")
                                .keyboardShortcut("z", modifiers: [.command, .shift])
                        }.deskBar().morphingGlass("undo", in: headerGlass)
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                    }
                    Button { switchMode(editLayout: editLayout) } label: {
                        Text(desk.reading ? "Edit" : "Done").font(.body.weight(.semibold))
                            .padding(.horizontal, compact ? 11 : 19).deskBar(prominent: true)
                    }.morphingGlass("mode", in: headerGlass).disabled(switchingMode)
                }
            }
            .font(.body.weight(.medium))
            .padding(.horizontal, compact ? 8 : 24)
        }
    }

    private func transitionBounds(edit: DeskLayout, reader: DeskLayout) -> CGRect {
        guard desk.reading else { return edit.book }
        guard reader.count == 2 && (transitionFirst == 0 || transitionIsBack) else { return reader.book }
        let width = reader.book.width / 2
        let x = transitionIsBack ? reader.book.minX : reader.book.midX
        return CGRect(x: x, y: reader.book.minY, width: width, height: reader.book.height)
    }

    private func switchMode(editLayout: DeskLayout) {
        guard !switchingMode else { return }
        pull = nil
        desk.turning = false
        let nextMode: DeskMode = desk.reading ? .move : .read
        guard !reducedMotion else { desk.tool(nextMode); return }
        transitionFirst = editLayout.first
        transitionIsBack = desk.readingBackCover
        switchingMode = true
        DispatchQueue.main.async {
            withAnimation(.smooth(duration: 0.42)) {
                desk.tool(nextMode)
            } completion: {
                withAnimation(.easeInOut(duration: 0.12)) { switchingMode = false }
            }
        }
    }

    private func workspace(_ layout: DeskLayout, base: DeskLayout) -> some View {
        ZStack {
            if desk.reading {
                ReadingDesk(desk: desk, layout: base)
                    .opacity(switchingMode ? 0 : 1)
            } else {
                BookSurface(desk: desk, layout: layout, pulled: $pull, zooming: false)
                    .opacity(switchingMode ? 0 : 1)
                    .coordinateSpace(name: "desk")
                    .environment(\.colorScheme, .light)
                    .frame(width: layout.size.width, height: layout.size.height)
            }
            if layout.rails {
                Pegboard(desk: desk, layout: layout, pull: $pull, pushed: desk.reading)
            }
            if switchingMode {
                let bounds = transitionBounds(edit: layout, reader: base)
                TransitionBookSnapshot(book: desk.book, first: transitionFirst,
                                       count: transitionFirst == 0 || transitionIsBack ? 1 : layout.count,
                                       backCover: transitionIsBack)
                    .frame(width: bounds.width, height: bounds.height)
                    .position(x: bounds.midX, y: bounds.midY)
                    .allowsHitTesting(false)
            }
            if let message = desk.message {
                VStack {
                    Spacer()
                    Text(message).font(.callout.weight(.medium)).multilineTextAlignment(.center)
                        .padding(.horizontal, 17).padding(.vertical, 9)
                        .foregroundStyle(.primary).liquid(interactive: false)
                }.padding(12).allowsHitTesting(false)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .coordinateSpace(name: "desk")
        .onChange(of: desk.mode) { _, _ in pull = nil }
        .onChange(of: base.first) { _, _ in pull = nil }
        .onChange(of: layout.size) { _, _ in pull = nil; desk.turning = false }
    }
}

private struct TransitionBookSnapshot: View {
    let book: Journal
    let first: Int
    let count: Int
    let backCover: Bool

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                if backCover {
                    book.coverColor.color
                } else {
                    ForEach(0..<count, id: \.self) { offset in
                        let page = first + offset
                        Group {
                            if book.pages.indices.contains(page) {
                                PagePreview(page: book.pages[page], title: book.title, scale: 0.8).equatable()
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: geometry.size.width / CGFloat(count), height: geometry.size.height)
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .background(book.coverColor.color, in: RoundedRectangle(cornerRadius: 7))
            .shadow(color: .black.opacity(0.3), radius: 8, y: 6)
        }
        .accessibilityHidden(true)
    }
}

#Preview("Editing") {
    Editor(desk: DeskStore(), closeBook: {})
}

#Preview("Reading") {
    let desk = DeskStore()
    desk.tool(.read)
    return Editor(desk: desk, closeBook: {})
}

struct EditorMetrics {
    let compact: Bool
    let stacked: Bool
    let top: CGFloat
    let bottom: CGFloat
    let options: CGFloat
    let area: CGSize

    init(_ size: CGSize, reading: Bool) {
        compact = size.width < 760
        stacked = compact && size.height > 490
        top = size.height < 490 ? 48 : (compact ? 58 : 66)
        bottom = stacked ? 115 : (size.height < 490 ? 58 : 76)
        options = 58
        area = CGSize(width: size.width, height: max(1, size.height - top - bottom - options))
    }
}


