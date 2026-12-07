import Combine
import SwiftUI
import PetCore

@MainActor
final class CaptionEditor: ObservableObject {
    @Published var text = NSAttributedString(string: "")
    weak var view: UITextView?

    func toggle(_ trait: UIFontDescriptor.SymbolicTraits) {
        apply { attributes in
            let font = (attributes[.font] as? UIFont) ?? CardStyle.font(17)
            var traits = font.fontDescriptor.symbolicTraits
            if traits.contains(trait) { traits.remove(trait) } else { traits.insert(trait) }
            if let descriptor = font.fontDescriptor.withSymbolicTraits(traits),
               UIFont(descriptor: descriptor, size: font.pointSize).fontDescriptor.symbolicTraits.contains(trait) == traits.contains(trait) {
                attributes[.font] = UIFont(descriptor: descriptor, size: font.pointSize)
            } else {
                let fallback = UIFont.systemFont(ofSize: font.pointSize)
                attributes[.font] = fallback.fontDescriptor.withSymbolicTraits(traits)
                    .map { UIFont(descriptor: $0, size: font.pointSize) } ?? fallback
            }
        }
    }

    func toggleUnderline() {
        apply { attributes in
            let underlined = (attributes[.underlineStyle] as? Int ?? 0) != 0
            attributes[.underlineStyle] = underlined ? 0 : NSUnderlineStyle.single.rawValue
        }
    }

    func endEditing() { view?.resignFirstResponder() }

    private func apply(_ format: (inout [NSAttributedString.Key: Any]) -> Void) {
        guard let view else { return }
        let range = view.selectedRange
        var attributes = range.length == 0 ? view.typingAttributes : view.textStorage.attributes(at: range.location, effectiveRange: nil)
        format(&attributes)
        if range.length > 0 {
            view.textStorage.addAttributes(attributes, range: range)
            view.selectedRange = range
            text = view.attributedText
        }
        view.typingAttributes = attributes
    }
}

struct CaptionTextView: UIViewRepresentable {
    @ObservedObject var editor: CaptionEditor

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.backgroundColor = .clear
        view.font = CardStyle.font(17)
        view.delegate = context.coordinator
        view.textContainerInset = .init(top: 8, left: 6, bottom: 8, right: 6)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        editor.view = view
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        guard view.attributedText != editor.text, view.markedTextRange == nil else { return }
        let selection = view.selectedRange
        view.attributedText = editor.text
        if NSMaxRange(selection) <= editor.text.length { view.selectedRange = selection }
        if editor.text.length == 0 { view.typingAttributes = [.font: CardStyle.font(17)] }
    }

    func makeCoordinator() -> Coordinator { Coordinator(editor: editor) }

    final class Coordinator: NSObject, UITextViewDelegate {
        let editor: CaptionEditor
        init(editor: CaptionEditor) { self.editor = editor }

        func textViewDidChange(_ textView: UITextView) {
            editor.text = textView.attributedText
        }
    }
}

extension RichMessageBody {
    init(mobileText: NSAttributedString) {
        var runs: [RichTextRun] = []
        mobileText.enumerateAttributes(in: NSRange(location: 0, length: mobileText.length)) { attributes, range, _ in
            let traits = (attributes[.font] as? UIFont)?.fontDescriptor.symbolicTraits ?? []
            let underline = (attributes[.underlineStyle] as? Int ?? 0) != 0
            runs.append(RichTextRun(text: mobileText.attributedSubstring(from: range).string, bold: traits.contains(.traitBold),
                                   italic: traits.contains(.traitItalic), underline: underline))
        }
        self.init(runs: runs)
    }

    var mobileAttributedText: NSAttributedString {
        let result = NSMutableAttributedString(string: "")
        for run in runs {
            var traits: UIFontDescriptor.SymbolicTraits = []
            if run.bold { traits.insert(.traitBold) }
            if run.italic { traits.insert(.traitItalic) }
            let normal = CardStyle.font(17)
            let font: UIFont
            if traits.isEmpty {
                font = normal
            } else {
                let descriptor = UIFont.systemFont(ofSize: 17).fontDescriptor.withSymbolicTraits(traits)
                font = descriptor.map { UIFont(descriptor: $0, size: 17) } ?? normal
            }
            result.append(NSAttributedString(string: run.text, attributes: [
                .font: font, .underlineStyle: run.underline ? NSUnderlineStyle.single.rawValue : 0
            ]))
        }
        return result
    }
}
