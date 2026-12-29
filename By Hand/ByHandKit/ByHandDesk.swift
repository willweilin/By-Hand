import SwiftUI

struct ByHandDesk: View {
    @StateObject private var desk = DeskStore()
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("ByHand.Name") private var name = ""
    @AppStorage("ByHand.Welcomed13") private var welcomed = false
    @State private var adding = false
    @State private var profile = false
    @State private var openID: UUID?
    @State private var expanded = false
    @State private var editing = false
    @State private var flightSource = CGRect.zero
    @State private var frames: [UUID: CGRect] = [:]
    @State private var discard: Journal?
    @GestureState private var held: UUID?
    @GestureState private var drag = CGSize.zero
    @GestureState private var dragLocation: CGPoint?
    @State private var trashFrame = CGRect.zero
    @State private var draggedBook: UUID?
    @State private var pendingBook: UUID?

    var body: some View {
        Group {
            if welcomed {
                studio
                    .sheet(isPresented: $adding, onDismiss: {
                        if let id = pendingBook {
                            pendingBook = nil
                            open(id)
                        }
                    }) {
                        NewBook { title, color in
                            desk.create(title, cover: color)
                            pendingBook = desk.book.id
                            adding = false
                        }
                        .preferredColorScheme(.light)
                    }
                    .sheet(isPresented: $profile) { StudioInfo(name: $name).preferredColorScheme(.light) }
            } else {
                Welcome(initial: name) { newName in
                    name = newName
                    welcomed = true
                    if !desk.protected && !UserDefaults.standard.bool(forKey: "ByHand.Welcomed12") {
                        adding = true
                    }
                }
            }
        }
        .environment(\.colorScheme, .light)
        .preferredColorScheme(welcomed ? .dark : .light)
        .tint(Chrome.accent)
        .alert("By Hand", isPresented: Binding(get: { desk.error != nil }, set: { if !$0 { desk.error = nil } })) {
            Button("OK") { desk.error = nil }
        } message: { Text(desk.error ?? "") }
        .onChange(of: scene) { _, phase in if phase != .active { desk.flush() } }
    }

    private var studio: some View {
        GeometryReader { geo in
            ZStack {
                StudioSurface().ignoresSafeArea()
                home.allowsHitTesting(openID == nil).accessibilityHidden(openID != nil)
                if let id = openID, let book = desk.library.books.first(where: { $0.id == id }) {
                    let metrics = EditorMetrics(geo.size, reading: false)
                    let layout = DeskLayout(metrics.area, index: 0, read: false)
                    let target = layout.book.offsetBy(dx: 0, dy: metrics.top)
                    let fallback = CGRect(x: geo.size.width / 2 - 60, y: geo.size.height / 2 - 80,
                                          width: 120, height: 160)
                    let start = flightSource.isEmpty ? fallback : flightSource
                    let bounds = expanded || reduced ? target : start
                    if !editing {
                        CoverTile(book: book)
                            .frame(width: bounds.width, height: bounds.height)
                            .position(x: bounds.midX, y: bounds.midY)
                            .allowsHitTesting(false).transition(.opacity)
                    }
                    if editing {
                        Editor(desk: desk, closeBook: close).transition(.opacity)
                    }
                }
                if held != nil {
                    let overTrash = dragLocation.map { trashFrame.contains($0) } ?? false
                    VStack {
                        Spacer()
                        Label(overTrash ? "Release to delete" : "Drop to delete", systemImage: "trash")
                            .font(.headline).foregroundStyle(.white)
                            .padding(.horizontal, 30).frame(height: 64)
                            .background(Chrome.accent, in: Capsule())
                            .background {
                                GeometryReader { proxy in
                                    Color.clear.preference(key: TrashFrame.self, value: proxy.frame(in: .named("shelf")))
                                }
                            }
                            .scaleEffect(overTrash && !reduced ? 1.08 : 1)
                            .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
                            .padding(.bottom, 24)
                    }
                    .allowsHitTesting(false)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .animation(reduced ? nil : .smooth(duration: 0.2), value: overTrash)
                }
            }
            .coordinateSpace(name: "shelf")
            .onPreferenceChange(TileFrames.self) { frames = $0 }
            .onPreferenceChange(TrashFrame.self) { trashFrame = $0 }
            .onChange(of: held) { _, value in if value == nil { draggedBook = nil } }
            .animation(reduced ? nil : .smooth(duration: 0.2), value: held != nil)
        }
        .alert("Delete “\(discard?.title ?? "")”?", isPresented: Binding(
            get: { discard != nil }, set: { if !$0 { discard = nil } }
        ), presenting: discard) { book in
            Button("Delete scrapbook", role: .destructive) { desk.discardBook(book.id) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("This removes the scrapbook and its pages from this device.") }
    }

    private func open(_ id: UUID) {
        guard openID == nil, let i = desk.library.books.firstIndex(where: { $0.id == id }) else { return }
        desk.open(i)
        flightSource = frames[id] ?? .zero
        openID = id
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(20))
            withAnimation(reduced ? nil : .smooth(duration: 0.34)) {
                expanded = true
            } completion: {
                withAnimation(.easeInOut(duration: 0.14)) { editing = true }
            }
        }
    }

    private func close() {
        guard editing else { return }
        desk.tool()
        desk.turning = false
        flightSource = frames[desk.book.id] ?? flightSource
        withAnimation(.easeOut(duration: 0.12)) { editing = false } completion: {
            withAnimation(reduced ? nil : .smooth(duration: 0.32)) { expanded = false } completion: {
                openID = nil
            }
        }
    }

    private var home: some View {
        GeometryReader { geometry in
            let compact = geometry.size.width < 650
            VStack(spacing: compact ? 20 : 36) {
                ZStack(alignment: .topTrailing) {
                    VStack(spacing: 5) {
                        Text("Scrapbooks")
                            .font(.system(size: compact ? 30 : 42, weight: .semibold, design: .serif))
                        if !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("by \(name)")
                                .font(.custom("SnellRoundhand", size: compact ? 23 : 29))
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    .frame(maxWidth: max(80, geometry.size.width - 150))
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 5, y: 2)
                    .allowsHitTesting(false)
                    Button { profile = true } label: {
                        Image(systemName: "info.circle").font(.title2)
                            .foregroundStyle(.primary).frame(width: 48, height: 48)
                            .liquid(interactive: true)
                    }.accessibilityLabel("Studio information and settings")
                }
                .padding(.horizontal, 22).padding(.top, compact ? 18 : 32)
                .opacity(expanded ? 0 : 1)
                ScrollView {
                    let gap: CGFloat = compact ? 20 : 44
                    let tracks = [GridItem(.adaptive(minimum: compact ? 124 : 172, maximum: 235), spacing: gap)]
                    LazyVGrid(columns: tracks, alignment: .center, spacing: 34) {
                        ForEach(desk.library.books) { book in
                            tile(book)
                        }
                        Button { adding = true } label: {
                            VStack(spacing: 17) {
                                RoundedRectangle(cornerRadius: 9)
                                    .fill(.black.opacity(0.15))
                                    .aspectRatio(0.75, contentMode: .fit)
                                    .overlay(RoundedRectangle(cornerRadius: 9)
                                        .stroke(.white.opacity(0.62), style: StrokeStyle(lineWidth: 1.5, dash: [6, 6])))
                                    .overlay {
                                        Image(systemName: "plus").font(.title2.weight(.medium))
                                            .foregroundStyle(.primary).frame(width: 52, height: 52).liquid(interactive: true)
                                    }
                                caption("New scrapbook")
                            }
                        }.disabled(desk.protected).opacity(expanded ? 0 : 1)
                    }
                    .padding(.horizontal, compact ? 25 : 48).padding(.top, 18).padding(.bottom, 60)
                    .frame(maxWidth: min(compact ? 580 : 1160, CGFloat(desk.library.books.count + 1) * 277 + 80))
                    .frame(maxWidth: .infinity)
                    .disabled(desk.protected)
                }.scrollBounceBehavior(.basedOnSize).scrollClipDisabled().scrollDisabled(held != nil)
            }
        }
        .deskPress()
    }

    private func tile(_ book: Journal) -> some View {
        let lifted = held == book.id
        let move = DragGesture(minimumDistance: 0, coordinateSpace: .named("shelf"))
            .updating($held) { value, state, _ in
                if hypot(value.translation.width, value.translation.height) >= 10 { state = book.id }
            }
            .updating($drag) { value, state, _ in state = value.translation }
            .updating($dragLocation) { value, state, _ in state = value.location }
            .onChanged { value in
                if hypot(value.translation.width, value.translation.height) >= 10 { draggedBook = book.id }
            }
            .onEnded { value in
                let wasDragged = draggedBook == book.id || hypot(value.translation.width, value.translation.height) >= 10
                draggedBook = nil
                if !wasDragged { open(book.id) }
                else if trashFrame.contains(value.location) { discard = book }
            }
        return VStack(spacing: 17) {
            CoverTile(book: book)
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: TileFrames.self, value: [book.id: proxy.frame(in: .named("shelf"))])
                    }
                }
            caption(book.title)
        }
        .contentShape(Rectangle())
        .opacity(openID == book.id || expanded ? 0 : 1)
        .scaleEffect(lifted && !reduced ? 1.045 : 1)
        .rotationEffect(.degrees(lifted && !reduced ? -5 : 0))
        .offset(lifted ? drag : .zero).zIndex(lifted ? 2 : 0)
        .simultaneousGesture(move)
        .accessibilityElement(children: .ignore).accessibilityLabel("Open " + book.title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open(book.id) }
        .accessibilityAction(named: Text("Delete scrapbook")) { discard = book }
    }

    private func caption(_ title: String) -> some View {
        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
            .shadow(color: .black, radius: 4, y: 2)
    }
}

private struct TrashFrame: PreferenceKey {
    static let defaultValue = CGRect.zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

private struct TileFrames: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

@MainActor private final class PagePreviewCache {
    static let shared = PagePreviewCache()
    private struct Entry {
        let page: Leaf
        let title: String
        let scale: CGFloat
        let image: UIImage
    }
    private var entries: [UUID: Entry] = [:]

    func image(page: Leaf, title: String, scale: CGFloat) -> UIImage {
        if let entry = entries[page.id], entry.page == page, entry.title == title, entry.scale == scale {
            return entry.image
        }
        let image = (try? Materials.pageImage(page, title: title, scale: scale))
            ?? Materials.background(page, title: title)
        if entries.count >= 24 { entries.removeAll() }
        entries[page.id] = Entry(page: page, title: title, scale: scale, image: image)
        return image
    }
}

struct PagePreview: View, Equatable {
    let page: Leaf
    let title: String
    var scale: CGFloat = 0.45
    var body: some View {
        Image(uiImage: PagePreviewCache.shared.image(page: page, title: title, scale: scale))
            .resizable().accessibilityHidden(true)
    }
}

private struct CoverTile: View {
    let book: Journal
    var body: some View {
        PagePreview(page: book.pages[0], title: book.title, scale: 0.8).equatable()
            .aspectRatio(0.75, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .background {
                RoundedRectangle(cornerRadius: 9).fill(.black)
                    .shadow(color: .black.opacity(0.55), radius: 14, x: 6, y: 13)
                    .shadow(color: .black.opacity(0.2), radius: 7, y: 5)
            }
            .background(RoundedRectangle(cornerRadius: 9).fill(.white).offset(y: 3))
            .background(RoundedRectangle(cornerRadius: 9).fill(book.coverColor.color).offset(y: 5))
            .overlay(alignment: .leading) {
                LinearGradient(colors: [.black.opacity(0.25), .clear, .white.opacity(0.1), .black.opacity(0.14), .clear],
                               startPoint: .leading, endPoint: .trailing).frame(width: 14)
            }
    }
}

struct PaperWall: View {
    var body: some View {
        ZStack {
            Color(red: 0.967, green: 0.957, blue: 0.93)
            Image("BHpaper").resizable().opacity(0.28)
        }.ignoresSafeArea()
    }
}

private struct NewBook: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var color: Pigment? = .moss
    let create: (String, Pigment) -> Void
    var body: some View {
        let clean = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    PagePreview(page: .cover(color ?? .moss), title: clean.isEmpty ? "My scrapbook" : clean)
                        .frame(width: 153, height: 204).clipShape(RoundedRectangle(cornerRadius: 8))
                        .shadow(radius: 6, y: 4)
                    TextField("Scrapbook title", text: $title)
                        .textFieldStyle(.plain).font(.title3).multilineTextAlignment(.center)
                        .padding(.vertical, 10).overlay(alignment: .bottom) { Divider() }
                    Swatches(label: "Cover color", color: $color, allowReset: false)
                    Button { create(clean, color ?? .moss) } label: {
                        Text("Create scrapbook").padding(.horizontal, 25).deskBar(prominent: true)
                    }.disabled(clean.isEmpty).deskPress()
                }.padding(24).frame(maxWidth: 400).frame(maxWidth: .infinity)
            }
            .background { PaperWall() }
            .navigationTitle("New scrapbook").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
