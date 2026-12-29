import SwiftUI
import UniformTypeIdentifiers

// Only the user's chosen item is passed to the app. No Messages history is read.
struct StickerKeyboard: View {
    @State private var preview: UIImage?
    @Environment(\.dismiss) private var dismiss
    let place: (UIImage) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Text("Open the emoji keyboard and choose a sticker, or paste a copied image.")
                        .font(.headline).multilineTextAlignment(.center)
                    RichStickerField { image in
                        preview = image.map { PrintRecipe().make($0, width: 165) }
                    }
                        .frame(height: 98).background(.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 18))
                        .accessibilityLabel("Insert a sticker or emoji")
                    PasteButton(supportedContentTypes: [.image]) { items in
                        guard let provider = items.first else { return }
                        provider.loadObject(ofClass: UIImage.self) { object, _ in
                            guard let image = object as? UIImage else { return }
                            DispatchQueue.main.async { preview = PrintRecipe().make(image, width: 165) }
                        }
                    }
                    if let preview {
                        Image(uiImage: Materials.outlined(preview)).resizable().scaledToFit()
                            .frame(height: 118).shadow(radius: 4, y: 3)
                    }
                    Text("Available stickers depend on your keyboard. Animated stickers become still images.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.frame(maxWidth: 390).padding(22).frame(maxWidth: .infinity)
            }
            .background { PaperWall() }
            .navigationTitle("Keyboard stickers").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        guard let preview else { return }
                        place(preview)
                        dismiss()
                    }.disabled(preview == nil)
                }
            }
        }
    }
}

private struct RichStickerField: UIViewRepresentable {
    let change: (UIImage?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(change) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.backgroundColor = .clear
        view.textAlignment = .center
        view.font = .systemFont(ofSize: 56)
        view.allowsEditingTextAttributes = true
        if #available(iOS 18, *) { view.supportsAdaptiveImageGlyph = true }
        view.pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: [
            UTType.image.identifier, UTType.rtfd.identifier, UTType.plainText.identifier
        ])
        view.delegate = context.coordinator
        view.pasteDelegate = context.coordinator
        DispatchQueue.main.async { view.becomeFirstResponder() }
        return view
    }
    func updateUIView(_ view: UITextView, context: Context) {}

    final class Coordinator: NSObject, UITextViewDelegate, UITextPasteDelegate {
        let change: (UIImage?) -> Void
        init(_ change: @escaping (UIImage?) -> Void) { self.change = change }

        func textPasteConfigurationSupporting(_ supporting: UITextPasteConfigurationSupporting,
                                               transform item: UITextPasteItem) {
            let provider = item.itemProvider
            guard provider.canLoadObject(ofClass: UIImage.self) else {
                item.setDefaultResult()
                return
            }
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                DispatchQueue.main.async {
                    guard let picture = object as? UIImage else { item.setDefaultResult(); return }
                    let attachment = NSTextAttachment()
                    attachment.image = picture
                    attachment.bounds = CGRect(x: 0, y: 0, width: 64, height: 64)
                    item.setResult(attributedString: NSAttributedString(attachment: attachment))
                }
            }
        }

        func textViewDidChange(_ textView: UITextView) {
            guard let rich = textView.attributedText, rich.length > 0 else { change(nil); return }
            let range = (rich.string as NSString).rangeOfComposedCharacterSequence(at: rich.length - 1)
            let values = rich.attributes(at: range.location, effectiveRange: nil)
            if let attachment = values[.attachment] as? NSTextAttachment {
                if let image = attachment.image { change(image); return }
                if let data = attachment.contents, let image = UIImage(data: data) { change(image); return }
            }
            if #available(iOS 18, *), let glyph = values.values.compactMap({ $0 as? NSAdaptiveImageGlyph }).first,
               let image = UIImage(data: glyph.imageContent) {
                change(image)
                return
            }
            let last = NSMutableAttributedString(attributedString: rich.attributedSubstring(from: range))
            last.addAttribute(.font, value: UIFont.systemFont(ofSize: 120), range: NSRange(location: 0, length: last.length))
            let size = last.size()
            guard size.width > 0 && size.height > 0 else { change(nil); return }
            change(Materials.renderer(size).image { _ in last.draw(at: .zero) })
        }
    }
}
