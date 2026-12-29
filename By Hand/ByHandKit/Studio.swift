import SwiftUI

struct StudioSurface: View {
    @AppStorage("ByHand.Mat") private var mat = false
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                if mat {
                    CuttingMat()
                } else {
                    Image("BHwalnut").resizable().scaledToFill()
                        .frame(width: size.width, height: size.height)
                    RadialGradient(colors: [.orange.opacity(0.13), .black.opacity(0.38)],
                                   center: .topLeading, startRadius: 24,
                                   endRadius: max(50, max(size.width, size.height)))
                }
            }.frame(width: size.width, height: size.height).clipped()
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct CuttingMat: View {
    var body: some View {
        ZStack {
            Color(red: 0.065, green: 0.26, blue: 0.245)
            Image("BHpaper").resizable().blendMode(.multiply).opacity(0.42)
            Canvas { canvas, size in
                let s: CGFloat = 12
                for i in 0...Int(max(size.width, size.height) / s) {
                    let d = CGFloat(i) * s
                    var path = Path()
                    path.move(to: CGPoint(x: d, y: 0))
                    path.addLine(to: CGPoint(x: d, y: size.height))
                    path.move(to: CGPoint(x: 0, y: d))
                    path.addLine(to: CGPoint(x: size.width, y: d))
                    let major = i.isMultiple(of: 5)
                    canvas.stroke(path, with: .color(.white.opacity(major ? 0.29 : 0.10)),
                                  lineWidth: major ? 0.85 : 0.5)
                    if major && i > 0 {
                        let text = Text("\(i / 5)").font(.caption2).foregroundColor(.white.opacity(0.52))
                        canvas.draw(text, at: CGPoint(x: 12, y: d - 8))
                        canvas.draw(text, at: CGPoint(x: d - 9, y: 12))
                    }
                }
                var guides = Path()
                for angle in [30.0, 45.0, 60.0] {
                    guides.move(to: CGPoint(x: 0, y: size.height))
                    guides.addLine(to: CGPoint(x: size.width, y: size.height - size.width * CGFloat(tan(angle * .pi / 180))))
                }
                canvas.stroke(guides, with: .color(.white.opacity(0.21)), lineWidth: 0.9)
            }
            RadialGradient(colors: [.clear, .black.opacity(0.25)], center: .topLeading,
                           startRadius: 120, endRadius: 1200)
        }
    }
}

struct StudioInfo: View {
    @Binding var name: String
    @State private var help = false
    @AppStorage("ByHand.Mat") private var mat = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("The creator’s name is").font(.system(.title2, design: .serif))
                    TextField("Your name", text: $name).textFieldStyle(.plain)
                        .font(.system(.largeTitle, design: .serif, weight: .semibold))
                        .foregroundStyle(Chrome.accent).textContentType(.givenName)
                        .onChange(of: name) { _, value in name = String(value.prefix(30)) }
                    Divider()
                    Text("Work surface").font(.headline)
                    Text("Applies to Scrapbooks and the editor.").font(.subheadline).foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                        surface(false, "Walnut")
                        surface(true, "Cutting mat")
                    }
                    Button { help = true } label: {
                        Label("Explore the tools", systemImage: "hand.draw")
                            .padding(.horizontal, 16).deskBar(prominent: true)
                    }.deskPress()
                    Divider()
                    Label("Read in Apple Books", systemImage: "book").font(.headline)
                    Text("Open a scrapbook, tap Done, then Share book. Choose EPUB and select Books in the share sheet. You can also save individual pages as PNG images.")
                    Text("Your name and scrapbooks stay on this device.").font(.footnote).foregroundStyle(.secondary)
                }.padding(24).frame(maxWidth: 510).frame(maxWidth: .infinity)
            }
            .background { PaperWall() }
            .navigationTitle("By Hand").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $help) { Instructions().preferredColorScheme(.light) }
        }
    }

    private func surface(_ cutting: Bool, _ label: String) -> some View {
        Button { mat = cutting } label: {
            VStack(alignment: .leading) {
                Group {
                    if cutting { CuttingMat() }
                    else { Image("BHwalnut").resizable() }
                }.frame(height: 86).clipShape(RoundedRectangle(cornerRadius: 10))
                HStack {
                    Text(label).font(.subheadline)
                    Spacer()
                    if mat == cutting { Image(systemName: "checkmark.circle.fill").foregroundStyle(Chrome.accent) }
                }
            }
        }.deskPress()
    }
}
