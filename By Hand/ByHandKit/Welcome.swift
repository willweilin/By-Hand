import SwiftUI

struct Welcome: View {
    @State private var text: String
    @State private var step = 0
    @FocusState private var typing: Bool
    let done: (String) -> Void

    init(initial: String, done: @escaping (String) -> Void) {
        _text = State(initialValue: initial)
        self.done = done
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                if step == 0 {
                    IntroCollage()
                    Text("By Hand").font(.system(size: 47, weight: .semibold, design: .serif))
                    Text("Make a digital scrapbook with your photos and handwriting.")
                        .font(.title3.weight(.medium)).frame(maxWidth: 355)
                    Text("Tear prints, layer paper and stickers, then turn the pages in Apple Books.")
                        .frame(maxWidth: 338).foregroundStyle(.secondary)
                    Label("Apple Pencil recommended. Fingers work too.", systemImage: "pencil.tip")
                        .font(.footnote).foregroundStyle(.secondary)
                } else if step == 2 {
                    Image("BHstar").resizable().scaledToFit().frame(width: 56).rotationEffect(.degrees(-10))
                    Text("The creator’s name is")
                        .font(.system(size: 32, weight: .medium, design: .serif))
                    TextField("", text: $text)
                        .textFieldStyle(.plain).multilineTextAlignment(.center)
                        .font(.system(size: 44, weight: .semibold, design: .serif))
                        .foregroundStyle(Chrome.accent).tint(Chrome.accent)
                        .accessibilityLabel("Your name").textContentType(.givenName)
                        .focused($typing).submitLabel(.done).onSubmit { save() }
                        .onChange(of: text) { _, value in text = String(value.prefix(30)) }
                        .task { try? await Task.sleep(for: .milliseconds(280)); typing = true }
                    Text("You can change this later in Info.").font(.footnote).foregroundStyle(.secondary)
                } else {
                    Text("By Hand").font(.system(size: 47, weight: .semibold, design: .serif))
                    Text("Turn photos into paper.").font(.title3)
                    PracticePrint()
                }
                Button {
                    if step == 2 { save() } else { step += 1 }
                } label: {
                    Text(step == 0 ? "Try Cut & Tear" : (step == 1 ? "Continue" : "Get started")).font(.headline)
                        .padding(.horizontal, 26).deskBar(prominent: true)
                }
                if step == 0 {
                    Button("Skip practice") { step = 2 }.font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.center).padding(24).frame(maxWidth: 520).frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center).scrollBounceBehavior(.basedOnSize)
        .background { PaperWall() }.deskPress()
    }
    private func save() { done(text.trimmingCharacters(in: .whitespacesAndNewlines)) }
}

// Practice uses the editor's actual seam geometry but creates no saved files.
private struct PracticePrint: View {
    @State private var cut = false
    @State private var trace: [CGPoint] = []
    @State private var seam: Seam?
    @State private var retry = false
    @State private var touchedPrint = false
    @State private var previousPoint: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(spacing: 16) {
            Picker("Technique", selection: $cut) {
                Text("Tear").tag(false)
                Text("Cut").tag(true)
            }.pickerStyle(.segmented).frame(maxWidth: 250)
                .onChange(of: cut) { _, _ in reset() }
            GeometryReader { geo in
                let size = CGSize(width: max(1, min(302, geo.size.width - 80)), height: 190)
                let origin = CGPoint(x: (geo.size.width - size.width) / 2, y: (geo.size.height - size.height) / 2)
                ZStack(alignment: .topLeading) {
                    Color.clear.contentShape(Rectangle())
                    ZStack {
                    ForEach([false, true], id: \.self) { piece in
                        Image("BHlaunch").resizable().scaledToFill().frame(width: size.width, height: size.height)
                            .clipped()
                            .overlay {
                                if let seam, !cut {
                                    Path { path in path.addLines(seam.fibers) }
                                        .stroke(Color(white: 0.98), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                                }
                            }
                            .mask {
                                Path { p in
                                    if !piece { p.addRect(CGRect(origin: .zero, size: size)) }
                                    if let seam { p.addLines(seam.outline); p.closeSubpath() }
                                }.fill(style: FillStyle(eoFill: true))
                            }
                            .shadow(color: .black.opacity(0.27), radius: 5, y: 4)
                            .offset(x: seam == nil ? 0 : (piece ? 9 : -4), y: seam == nil ? 0 : (piece ? -15 : 10))
                    }
                    if seam == nil {
                        Path { p in
                            if !trace.isEmpty { p.addLines(trace) }
                            else { p.move(to: CGPoint(x: 0, y: 92)); p.addLine(to: CGPoint(x: size.width, y: 114)) }
                        }.stroke(.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: trace.isEmpty ? [5, 6] : []))
                    }
                    }
                    .frame(width: size.width, height: size.height)
                    .offset(x: origin.x, y: origin.y)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    if seam != nil { reset() }
                    let point = CGPoint(x: value.location.x - origin.x, y: value.location.y - origin.y)
                    let start = previousPoint ?? CGPoint(x: value.startLocation.x - origin.x, y: value.startLocation.y - origin.y)
                    if crossesPrint(from: start, to: point, size: size) { touchedPrint = true }
                    previousPoint = point
                    if trace.isEmpty { trace.append(start.within(size)) }
                    if trace.count < 800 { trace.append(point.within(size)) }
                }.onEnded { _ in
                    let endpointsReachEdges = trace.first.map { nearEdge($0, size: size) } == true &&
                        trace.last.map { nearEdge($0, size: size) } == true
                    let shape = touchedPrint && endpointsReachEdges
                        ? Seam.build(trace, size: size, seed: 83, roughen: !cut) : nil
                    withAnimation(reduced ? nil : Chrome.spring) { seam = shape }
                    retry = shape == nil
                    trace.removeAll()
                    touchedPrint = false
                    previousPoint = nil
                })
                .onChange(of: size) { _, _ in reset() }
            }.frame(maxWidth: 382).frame(height: 270)
            if seam != nil {
                Button("Try again", action: reset).foregroundStyle(Chrome.accent)
            } else {
                Text("Drag across the print, edge to edge.")
                    .font(.subheadline).foregroundStyle(retry ? Chrome.accent : Color.primary)
            }
        }
    }
    private func nearEdge(_ point: CGPoint, size: CGSize) -> Bool {
        min(point.x, point.y, size.width - point.x, size.height - point.y) <= 14
    }

    private func crossesPrint(from start: CGPoint, to end: CGPoint, size: CGSize) -> Bool {
        let dx = end.x - start.x, dy = end.y - start.y
        var lower: CGFloat = 0, upper: CGFloat = 1
        for (p, q) in [(-dx, start.x), (dx, size.width - start.x),
                       (-dy, start.y), (dy, size.height - start.y)] {
            if p == 0 {
                if q < 0 { return false }
            } else {
                let t = q / p
                if p < 0 { lower = max(lower, t) } else { upper = min(upper, t) }
                if lower > upper { return false }
            }
        }
        return true
    }

    private func reset() {
        trace = []; seam = nil; retry = false; touchedPrint = false; previousPoint = nil
    }
}

private struct IntroCollage: View {
    var body: some View {
        ZStack {
            Image("BHlaunch").resizable().scaledToFill().frame(width: 172, height: 135)
                .clipped().padding(8).padding(.bottom, 18).background(.white)
                .rotationEffect(.degrees(-8)).shadow(color: .black.opacity(0.22), radius: 7, y: 6)
            Image(uiImage: Materials.tapeSample(1, tone: Pigment(0xF53851))).resizable()
                .frame(width: 84, height: 26).rotationEffect(.degrees(10)).offset(x: 46, y: -74)
            Image(uiImage: StudioArt.image("nova") ?? UIImage()).resizable()
                .frame(width: 74, height: 74).rotationEffect(.degrees(-9)).offset(x: -94, y: -28)
            Image(uiImage: StudioArt.image("wordLook") ?? UIImage()).resizable().scaledToFit()
                .frame(width: 145).rotationEffect(.degrees(9)).offset(x: 43, y: 66)
        }.frame(height: 215).accessibilityHidden(true)
    }
}
