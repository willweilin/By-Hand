import SwiftUI

struct Instructions: View {
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    private let examples = [
        ("Move and turn", "hand.draw", "Drag a loose piece. Pull its corner circle to turn and resize it. Tap Save scrap to reuse it later."),
        ("Cut & Tear", "scissors", "Drag from one edge of a print to another. Tear makes a rough edge; Cut makes a clean slice."),
        ("Pull a strip", "bandage", "Tap Tape, choose a pattern and pull across the page. Lift to tear it off. The rainbow wheel opens the full color picker."),
        ("Peel a sticker", "face.smiling", "Drag a sticker from the tray. The photo button in Stickers adds a white edge. Transparent images keep their silhouette."),
        ("Make a cover", "paintpalette", "Use the page numbers to open Cover. Tap the title to choose cloth, color and lettering. Add a photo or draw on top."),
        ("Read and share", "book", "Tap Done and drag the outside edge to turn a page. Swipe back to the cover. Export a PNG or an EPUB with Share book."),
        ("Type on the page", "textformat", "Tap Text, then the spot for your words. Choose Cutouts for magazine lettering or use a pen to write directly on the paper."),
        ("Print a photo", "camera", "Choose Add print, open Camera or Photos, then try a film filter and adjust the wear. Drag the corner to resize the print."),
        ("Draw on a print", "scribble.variable", "Draw across a print and the page. Move the print to see which marks come along. Rub with the eraser to remove part of a line."),
        ("Arrange your work", "hand.draw", "Drag a piece to bring it to the front. Drag it outside the book to remove it; Undo brings it back."),
        ("Pages", "doc.badge.plus", "Add page inserts two pages after the current spread. Tap the page number to jump, edit the paper or delete a page."),
        ("Save a piece", "tray.and.arrow.down", "Choose Save scrap to keep a piece in Paper → Mine or reuse it in Stickers → Mine. The keyboard button accepts supported stickers.")
    ]
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 17) {
                    TabView(selection: $step) {
                        ForEach(examples.indices, id: \.self) { i in
                            GesturePicture(example: i, active: step == i)
                                .padding(.bottom, 26).tag(i)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .always))
                    .indexViewStyle(.page(backgroundDisplayMode: .always))
                    .frame(height: 240)
                    Label(examples[step].0, systemImage: examples[step].1)
                        .font(.title2.weight(.semibold))
                    Text(examples[step].2).multilineTextAlignment(.center)
                        .frame(maxWidth: 370, minHeight: 84).padding(.horizontal, 16)
                    HStack {
                        Button { step -= 1 } label: { DeskIcon("chevron.left").deskBar() }
                            .disabled(step == 0).accessibilityLabel("Previous tip")
                        Button {
                            if step == examples.count - 1 { dismiss() }
                            else { step += 1 }
                        } label: {
                            Text(step == examples.count - 1 ? "Done" : "Next")
                                .font(.headline).padding(.horizontal, 28).deskBar(prominent: true)
                        }
                    }.deskPress()
                }.padding(.bottom, 22)
            }
            .background { PaperWall() }
            .navigationTitle("At the desk").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.large])
    }
}

struct GesturePicture: View {
    let example: Int
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still || !active)) { time in
            let phase = time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.1)
            let t: CGFloat = still ? 0.7 : CGFloat(min(1, max(0, (phase - 0.3) / 2)))
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(.white).frame(width: 254, height: 171)
                    .shadow(color: .black.opacity(0.14), radius: 7, y: 4)
                drawing(t)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.accessibilityHidden(true)
    }

    @ViewBuilder private func drawing(_ t: CGFloat) -> some View {
        switch example {
        case 0:
            Image("BHlaunch").resizable().scaledToFill().frame(width: 132, height: 92).clipped()
                .overlay(Rectangle().stroke(Chrome.accent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                .overlay(alignment: .bottomTrailing) { touch.offset(x: 9, y: 9) }
                .rotationEffect(.degrees(-12 + 25 * Double(t)))
                .offset(x: 64 * t - 32)
        case 1:
            let split = max(0, (t - 0.72) * 55)
            ForEach([false, true], id: \.self) { lower in
                Image("BHspace").resizable().scaledToFill().frame(width: 193, height: 111).clipped()
                    .mask { Fray(lower: lower) }.offset(y: lower ? split : -split)
            }
            Rectangle().fill(.white).frame(width: 193 * min(1, t / 0.72), height: 2)
                .frame(width: 193, alignment: .leading)
            touch.offset(x: -96 + 193 * min(1, t / 0.72))
        case 2:
            Image("BHlaunch").resizable().scaledToFill().frame(width: 172, height: 110).clipped()
            HStack(spacing: -4) {
                Image("BHroll0").resizable(resizingMode: .tile).frame(width: 12 + 175 * t, height: 28)
                touch
            }.frame(width: 214, alignment: .leading).rotationEffect(.degrees(-7)).offset(y: -49)
        case 3:
            Image("BHflower").resizable().scaledToFit().frame(width: 98)
                .opacity(0.15).offset(x: -48, y: 14)
            Image("BHflower").resizable().scaledToFit().frame(width: 98)
                .shadow(radius: 7, y: 5).overlay(alignment: .bottomTrailing) { touch }
                .offset(x: -48 + 99 * t, y: 14 - 45 * t)
        case 4:
            RoundedRectangle(cornerRadius: 7).fill(Pigment.moss.color).frame(width: 107, height: 144)
                .overlay { RoundedRectangle(cornerRadius: 7).fill(Chrome.accent.opacity(Double(t))) }
                .overlay { Image("BHdisc").resizable().scaledToFit().frame(width: 77) }
                .rotationEffect(.degrees(-7))
        case 6:
            Image(uiImage: StudioArt.image("wordToday") ?? UIImage()).resizable().scaledToFit()
                .frame(width: 184, height: 90).rotationEffect(.degrees(-6))
            touch.offset(x: t * 174 - 87, y: 48)
        case 7:
            Image("BHcamera").resizable().scaledToFit().frame(width: 134)
                .saturation(Double(t)).contrast(1 + Double(t) * 0.25)
            Image(systemName: "camera.fill").foregroundStyle(.white).padding(12)
                .background(Chrome.accent, in: Circle()).offset(x: 60, y: 40)
        case 8:
            let shift = t * 52 - 26
            Image("BHlaunch").resizable().scaledToFill().frame(width: 144, height: 99).clipped()
                .overlay { Image(systemName: "heart").font(.system(size: 55)).foregroundStyle(.white) }
                .rotationEffect(.degrees(-7)).offset(x: shift)
            Image(systemName: "eraser.fill").foregroundStyle(Chrome.accent).offset(x: shift + 19, y: 25)
        case 9:
            Image("BHlaunch").resizable().scaledToFill().frame(width: 133, height: 87).clipped()
                .scaleEffect(1 + t * 0.49)
            touch.offset(x: -20 - 54 * t, y: 12 + 27 * t)
            touch.offset(x: 20 + 54 * t, y: -12 - 27 * t)
        case 10:
            Image("BHspace").resizable().scaledToFill().frame(width: 129, height: 99).clipped()
                .rotationEffect(.degrees(-8)).zIndex(1)
            Image("BHstar").resizable().scaledToFit().frame(width: 90)
                .offset(x: 54 * t).zIndex(t > 0.45 ? 2 : 0)
        case 11:
            Image(systemName: "doc.badge.plus").font(.system(size: 64)).foregroundStyle(Chrome.accent)
            touch.offset(x: 14, y: 58 - t * 40)
        case 12:
            Image("BHstar").resizable().scaledToFit().frame(width: 97 - 53 * t)
                .offset(y: -27 + 52 * t)
            Image(systemName: "tray").font(.largeTitle).offset(y: 53)
        default:
            HStack(spacing: 0) {
                Rectangle().fill(.gray.opacity(0.1)).frame(width: 99, height: 142)
                ZStack {
                    Image("BHspace").resizable().scaledToFill().frame(width: 99, height: 142).clipped()
                    Rectangle().fill(.white).frame(width: 99, height: 142)
                        .overlay { Image("BHstar").resizable().scaledToFit().frame(width: 58) }
                        .shadow(radius: 3)
                        .rotation3DEffect(.degrees(-174 * Double(t)), axis: (x: 0, y: 1, z: 0), anchor: .leading)
                }
            }
        }
    }

    private var touch: some View {
        Circle().fill(Chrome.accent.opacity(0.85)).frame(width: 21, height: 21)
            .overlay(Circle().stroke(.white, lineWidth: 3)).shadow(radius: 3)
    }
}

private struct Fray: Shape {
    let lower: Bool
    func path(in box: CGRect) -> Path {
        var line = Path()
        let edge = lower ? box.maxY : box.minY
        line.move(to: CGPoint(x: 0, y: edge))
        for i in 0...48 {
            let y = box.midY + sin(CGFloat(i) * 2.7) * 2 + sin(CGFloat(i) * 0.6) * 3
            line.addLine(to: CGPoint(x: CGFloat(i) * box.width / 48, y: y))
        }
        line.addLine(to: CGPoint(x: box.maxX, y: edge))
        line.closeSubpath()
        return line
    }
}
