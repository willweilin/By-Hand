import SwiftUI

// The primary row is never replaced while editing. Only the selected
// background moves. Labels keep the same size and position throughout.
struct ToolDock: View {
    @ObservedObject var desk: DeskStore
    let layout: DeskLayout
    let stacked: Bool

    var body: some View {
        GlassFamily {
            if stacked {
                VStack(spacing: 5) {
                    primary
                    HStack { help; Spacer(); paging }
                }.padding(.horizontal, 10)
            } else {
                HStack(spacing: 10) {
                    help
                    Spacer(minLength: 0)
                    primary
                    Spacer(minLength: 0)
                    paging
                }.padding(.horizontal, 17)
            }
        }
    }

    private var primary: some View {
        DockStrip {
            PrimaryTools(desk: desk, wide: layout.size.width >= 1240)
        }
    }

    private var help: some View {
        Button { desk.sheet = .help } label: { DeskIcon("questionmark").deskBar() }
            .accessibilityLabel("Illustrated guide")
    }

    private var paging: some View {
        HStack(spacing: 0) {
            Button {
                let destination = desk.reading && desk.readingBackCover && layout.count == 1
                    ? desk.book.pageCount : layout.destination(-1)
                desk.go(destination)
            } label: { DeskIcon("chevron.left") }
                .disabled(layout.first == 0).accessibilityLabel("Previous")
            Button { desk.sheet = .pages } label: {
                Text(pageLabel).font(.subheadline.monospacedDigit().weight(.medium))
                    .lineLimit(1).frame(height: 44).padding(.horizontal, 3)
            }.accessibilityLabel("Pages, " + pageLabel)
            Button {
                let destination = desk.reading && layout.count == 1 && layout.first == desk.book.pageCount
                    ? desk.backCoverIndex : layout.destination(1)
                desk.go(destination)
            } label: { DeskIcon("chevron.right") }
                .disabled(desk.readingBackCover || (!desk.reading && layout.destination(1) > desk.book.pageCount)).accessibilityLabel("Next")
        }
        .fixedSize().deskBar().disabled(desk.turning)
    }

    private var pageLabel: String {
        if desk.readingBackCover { return "Back cover" }
        if layout.first == 0 { return "Cover" }
        let pair = layout.count == 2 && layout.first < desk.book.pageCount
        let range = pair ? "\(layout.first)–\(layout.first + 1)" : "\(desk.index)"
        return range + " / \(desk.book.pageCount)"
    }
}

private struct DockStrip<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        ViewThatFits(in: .horizontal) {
            content().fixedSize(horizontal: true, vertical: false).padding(.horizontal, 14)
            ScrollView(.horizontal, showsIndicators: false) {
                content().padding(.horizontal, 14)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .scrollClipDisabled()
            .padding(.horizontal, 5)
        }
        .frame(height: 55)
        .foregroundStyle(Color.primary)
        .liquid()
        .layoutPriority(0.7)
    }
}

private struct PrimaryTools: View {
    @ObservedObject var desk: DeskStore
    let wide: Bool
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var cutting: Bool { desk.mode == .tear || desk.mode == .cut }
    private var active: String {
        if desk.tray == .paper { return "Paper" }
        if desk.tray == .stickers { return "Stickers" }
        if cutting { return "Cut & Tear" }
        switch desk.mode {
        case .placeText: return "Text"
        case .ink: return "Draw"
        case .tape: return "Tape"
        default: return ""
        }
    }
    var body: some View {
        HStack(spacing: wide ? 4 : 1) {
            if desk.reading {
                tool("Cover", "book.closed") { desk.go(0) }
                tool("Pages", "rectangle.grid.2x2") { desk.sheet = .pages }
                tool("Share book", "square.and.arrow.up") { desk.sheet = .export }
            } else {
                tool("Add print", "photo.badge.plus") { desk.tool(); desk.sheet = .photo }
                tool("Draw", "pencil.tip") {
                    if desk.mode == .ink { desk.tool() } else { desk.tool(.ink) }
                }
                tool("Cut & Tear", "scissors") {
                    if cutting { desk.tool() }
                    else if desk.selection != nil && desk.selection?.isLooseInk != true { desk.mode = .tear }
                    else { desk.tool(.tear) }
                }
                tool("Stickers", "face.smiling") { desk.showTray(.stickers) }
                tool("Paper", "square.stack") { desk.showTray(.paper) }
                tool("Tape", "bandage") {
                    if desk.mode == .tape { desk.tool() } else { desk.chooseTape(desk.pattern) }
                }
                tool("Add page", "doc.badge.plus") { desk.addPage() }
            }
        }
        .animation(reduced ? nil : Chrome.spring, value: active)
        .animation(reduced ? nil : .smooth(duration: 0.42), value: desk.reading)
    }

    private func tool(_ title: String, _ icon: String, perform: @escaping () -> Void) -> some View {
        let chosen = active == title
        return Button(action: perform) {
            Group {
                if wide || desk.reading {
                    HStack(spacing: 5) {
                        Image(systemName: icon)
                        Text(title).font(.system(size: 13, weight: .medium))
                    }.padding(.horizontal, 8)
                } else {
                    VStack(spacing: 3) {
                        Image(systemName: icon)
                        Text(title).font(.system(size: 11, weight: .medium))
                    }.padding(.horizontal, 6)
                }
            }
            .font(.system(size: 16, weight: .medium))
            .lineLimit(1).fixedSize()
            .frame(minWidth: 45, minHeight: 44)
            .foregroundStyle(Color.primary)
            .contentTransition(.identity)
            .background {
                if chosen {
                    Capsule().fill(Color.primary.opacity(0.12))
                        .matchedGeometryEffect(id: "tool", in: highlight)
                }
            }.contentShape(Capsule())
        }.accessibilityLabel(title).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct ToolOptions: View {
    @ObservedObject var desk: DeskStore
    let hasSideTools: Bool
    @State private var storePiece = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        if !desk.reading && desk.tray == nil && (desk.mode != .move || desk.selection != nil) {
            DockStrip {
                HStack(spacing: 6) {
                    Button { desk.tool() } label: { DeskIcon("xmark") }.accessibilityLabel("Close tool")
                    Divider().frame(height: 23)
                    switch desk.mode {
                    case .ink: InkControls(desk: desk, hasSideTools: hasSideTools)
                    case .tape: tape
                    case .tear, .cut: cut
                    case .placeText: Text("Tap the page to place text.").padding(.horizontal, 8)
                    case .move:
                        if let piece = desk.selection { actions(piece) }
                    case .read: EmptyView()
                    }
                }.font(.system(size: 14, weight: .medium))

            }
            .padding(.horizontal, 12)
            .id(desk.mode)
            .transition(.opacity)
        }
    }

    private var cut: some View {
        HStack(spacing: 6) {
            choice("Tear", "bolt", active: desk.mode == .tear) { desk.mode = .tear }
            choice("Cut", "scissors", active: desk.mode == .cut) { desk.mode = .cut }
            if horizontalSizeClass == .regular {
                Text("Drag edge to edge")
                    .font(.footnote).foregroundStyle(.secondary).frame(width: 128)
                    .transaction { $0.animation = nil }
            }
        }
    }

    @ViewBuilder private func actions(_ item: Piece) -> some View {
        if !item.isLooseInk {
            choice("Color", "paintpalette") { desk.sheet = .wash }
            if item.text != nil { choice("Edit", "textformat") { desk.sheet = .note } }
        }
        if !item.isLooseInk {
            choice("Save scrap", "tray.and.arrow.down") { storePiece = true }
                .confirmationDialog("Move this scrap to", isPresented: $storePiece, titleVisibility: .visible) {
                    Button("Stickers") { desk.saveAsSticker() }
                    Button("Paper & scraps") { desk.remove(keep: true) }
                    Button("Cancel", role: .cancel) {}
                }
        }
        Button { desk.remove(keep: false) } label: { DeskIcon("trash").foregroundStyle(.red) }
            .accessibilityLabel("Delete piece")
    }

    private func choice(_ title: String, _ icon: String, active: Bool = false,
                        go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Label(title, systemImage: icon).lineLimit(1)
                .padding(.horizontal, 10).frame(minHeight: 42)
                .foregroundStyle(active ? Color.white : .primary)
                .background { if active { Capsule().fill(Chrome.accent) } }
        }
    }

    @ViewBuilder private var tape: some View {
        ForEach(Materials.rolls.indices, id: \.self) { i in
            Button { desk.pattern = i } label: {
                WashiRoll(pattern: i, tone: desk.tapeColors[i], turn: desk.rollTurns[i])
                    .equatable().frame(width: 37, height: 26)
                    .shadow(color: .black.opacity(0.32), radius: 2, y: 2)
                    .frame(width: 46, height: 43)
                    .background { if desk.pattern == i { Capsule().fill(Chrome.accent) } }
            }.accessibilityLabel(Materials.rolls[i])
        }
        ColorWell("Tape color", tone: Binding(get: { desk.tapeColor }, set: { desk.tapeColor = $0 }),
                  initial: Materials.rollDefaults[desk.pattern]).id(desk.pattern)
        Button { desk.tapeColor = nil } label: { DeskIcon("arrow.counterclockwise") }
            .accessibilityLabel("Original tape color")
    }
}

private struct InkControls: View {
    @ObservedObject var desk: DeskStore
    let hasSideTools: Bool
    @State private var adjusting = false
    var body: some View {
        HStack(spacing: 4) {
            if !hasSideTools {
                ForEach(PenKind.allCases, id: \.self) { kind in
                    Button { desk.setPen(kind) } label: {
                        DeskIcon(kind.symbol, 42)
                            .foregroundStyle(desk.pen == kind ? Color.white : Color.primary)
                            .background { if desk.pen == kind { Circle().fill(Chrome.accent) } }
                    }.accessibilityLabel(kind == .eraser ? "Pixel eraser" : kind.rawValue)
                }
            }
            if desk.pen == .eraser {
                Text("Pixel eraser").padding(.horizontal, 8)
            } else {
                ColorWell("Ink color", tone: Binding(get: { desk.color }, set: { if let value = $0 { desk.color = value } }))
                Slider(value: $desk.width, in: 0.45...2.7, onEditingChanged: { adjusting = $0 })
                    .frame(width: 136).padding(.horizontal, 9)
                    .accessibilityLabel("Line width")
                    .overlay(alignment: .top) {
                        if adjusting {
                            let width = desk.pen.baseWidth * CGFloat(desk.width)
                            VStack(spacing: 5) {
                                Capsule().fill(desk.color.color)
                                    .frame(width: 98, height: max(1, width))
                                Text("\(width, specifier: "%.1f") pt").font(.caption.monospacedDigit())
                            }
                            .padding(12).liquid(interactive: false)
                            .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
                            .offset(y: -90)
                            .allowsHitTesting(false)
                        }
                    }
                if !hasSideTools {
                    ForEach(Materials.colors.indices, id: \.self) { i in
                        let tone = Pigment(Materials.colors[i])
                        Button { desk.color = tone } label: {
                            Circle().fill(tone.color).frame(width: 23, height: 23)
                                .overlay { if desk.color == tone { Circle().inset(by: -3).stroke(.primary, lineWidth: 1.5) } }
                                .frame(width: 33, height: 44)
                        }.accessibilityLabel(Materials.inkNames[i])
                    }
                }
            }
        }
    }
}
