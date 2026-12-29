import SwiftUI
import PhotosUI
import AVFoundation
import ImageIO
import CoreImage

struct Printer: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var selected: PhotosPickerItem?
    @State private var source = UIImage(named: "BHlaunch") ?? UIImage()
    @State private var finish = Finish.original
    @State private var film = Film.clean
    @State private var wash: Pigment? = .coral
    @State private var halftone: Pigment? = .ocean
    @State private var strength = 0.83
    @State private var spacing = 0.46
    @State private var wear = 0.0
    @State private var loading = false
    @State private var camera = false
    @State private var message: String?
    private let sticker: Bool
    let onPrint: (UIImage, Bool) -> Void

    init(sticker: Bool, onPrint: @escaping (UIImage, Bool) -> Void) {
        self.sticker = sticker
        self.onPrint = onPrint
    }

    var body: some View {
        let recipe = PrintRecipe(film: film, finish: finish, wash: wash ?? .coral,
                                 dots: halftone ?? .ocean, strength: strength, spacing: spacing, wear: wear)
        let print = recipe.make(source, width: sticker ? 235 : 423)
        NavigationStack {
            VStack(spacing: 0) {
                ZStack {
                    Color.secondary.opacity(0.1)
                    Image(uiImage: sticker ? Materials.outlined(print) : print)
                        .resizable().scaledToFit().padding(16)
                        .shadow(color: .black.opacity(0.24), radius: 5, y: 3)
                    if loading { ProgressView().padding().background(.regularMaterial, in: Circle()) }
                }.frame(minHeight: 90, idealHeight: 206, maxHeight: 246)
                ScrollViewReader { proxy in
                    ScrollView {
                    VStack(alignment: .leading, spacing: 17) {
                        HStack(spacing: 12) {
                            PhotosPicker(selection: $selected, matching: .images) {
                                Label("Photos", systemImage: "photo").padding(.horizontal, 14).deskBar()
                            }
                            Button(action: takePicture) {
                                Label("Camera", systemImage: "camera").padding(.horizontal, 14).deskBar()
                            }
                        }.deskPress().disabled(loading).frame(maxWidth: .infinity)
                        if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                        HStack {
                            Text("Samples").font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                            sample("BHlaunch", "Launch")
                            sample("BHspace", "Deep field")
                            sample("BHcamera", "Photographer")
                        }.deskPress().disabled(loading)
                        if sticker {
                            Text("A white border follows the image. A copy goes into Stickers → Mine.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Text("Filters").font(.headline)
                        Picker("Film", selection: $film) {
                            ForEach(Film.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                        slider("Wear", value: $wear)
                        Text("Wear adds grain, dust and fine scratches.").id("filmTools").font(.footnote).foregroundStyle(.secondary)
                        Divider()
                        Text("Printing").font(.headline)
                        Picker("Print treatment", selection: $finish) {
                            ForEach(Finish.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                        if finish == .wash {
                            Swatches(label: "Wash color", color: $wash, allowReset: false)
                            slider("Strength", value: $strength)
                        } else if finish == .dots {
                            Swatches(label: "Halftone ink", color: $halftone, allowReset: false)
                            slider("Spacing", value: $spacing)
                        }
                        Color.clear.frame(height: 3).id("finishTools")
                    }.frame(maxWidth: 460).padding(20).frame(maxWidth: .infinity)
                    }
                    .onChange(of: finish) { _, style in
                        guard style != .original else { return }
                        DispatchQueue.main.async {
                            withAnimation(reduced ? nil : .easeOut(duration: 0.22)) {
                                proxy.scrollTo("finishTools", anchor: .bottom)
                            }
                        }
                    }
                    .onChange(of: film) { _, _ in
                        withAnimation(reduced ? nil : .easeOut(duration: 0.2)) { proxy.scrollTo("filmTools", anchor: .bottom) }
                    }
                }
            }
            .background { PaperWall() }
            .navigationTitle(sticker ? "Add sticker" : "Add print")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { onPrint(print, sticker); dismiss() }.disabled(loading || camera)
                }
            }
            .fullScreenCover(isPresented: $camera) {
                CameraCapture { image in
                    camera = false
                    if let image { selected = nil; source = image; message = nil }
                }.ignoresSafeArea()
            }
        }
        .task(id: selected) {
            guard let selected else { return }
            loading = true
            defer { loading = false }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1650
            ]
            guard let data = try? await selected.loadTransferable(type: Data.self), !Task.isCancelled,
                  let image = CGImageSourceCreateWithData(data as CFData, nil),
                  let thumb = CGImageSourceCreateThumbnailAtIndex(image, 0, options as CFDictionary) else {
                if !Task.isCancelled { message = "Couldn’t open this image. Try a different photo." }
                return
            }
            source = UIImage(cgImage: thumb)
            message = nil
        }
    }

    private func sample(_ image: String, _ title: String) -> some View {
        Button {
            selected = nil
            source = UIImage(named: image) ?? source
            message = nil
        } label: {
            Image(image).resizable().scaledToFill().frame(width: 52, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }.accessibilityLabel(title)
    }

    private func slider(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Slider(value: value, in: 0...1, step: 0.025).accessibilityLabel(title)
        }
    }

    private func takePicture() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            message = "The camera is unavailable here. Choose Photos or try a sample."
            return
        }
        Task { @MainActor in
            if await AVCaptureDevice.requestAccess(for: .video) { camera = true }
            else { message = "Camera access is off. You can allow it in Settings or choose Photos." }
        }
    }
}

private struct CameraCapture: UIViewControllerRepresentable {
    let finish: (UIImage?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(finish) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let finish: (UIImage?) -> Void
        init(_ finish: @escaping (UIImage?) -> Void) { self.finish = finish }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            finish(info[.originalImage] as? UIImage)
        }
    }
}
