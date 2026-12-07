import Combine
import SwiftUI
import PetCore

@MainActor
final class CaptionEditor: ObservableObject {
    @Published var text = NSAttributedString(string: "")
    weak var view: UITextView?

    func toggle(_ trait: UIFontDescriptor.SymbolicTraits) {
        apply { attributes in
            if trait == .traitBold {
                attributes[.strokeWidth] = isBold(attributes) ? 0 : -2.5
            } else if trait == .traitItalic {
                attributes[.obliqueness] = isItalic(attributes) ? 0 : 0.18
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

private func isBold(_ attributes: [NSAttributedString.Key: Any]) -> Bool {
    let traits = (attributes[.font] as? UIFont)?.fontDescriptor.symbolicTraits ?? []
    return traits.contains(.traitBold) || ((attributes[.strokeWidth] as? NSNumber)?.doubleValue ?? 0) < 0
}

private func isItalic(_ attributes: [NSAttributedString.Key: Any]) -> Bool {
    let traits = (attributes[.font] as? UIFont)?.fontDescriptor.symbolicTraits ?? []
    return traits.contains(.traitItalic) || ((attributes[.obliqueness] as? NSNumber)?.doubleValue ?? 0) != 0
}

struct CaptionTextView: UIViewRepresentable {
    @ObservedObject var editor: CaptionEditor
    let scale: CGFloat
    let editable: Bool

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(usingTextLayoutManager: false)
        view.backgroundColor = .clear
        view.tintColor = CardStyle.uiInk
        view.delegate = context.coordinator
        let toolbar = UIToolbar()
        toolbar.items = [
            .flexibleSpace(),
            UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak view] _ in
                view?.resignFirstResponder()
            })
        ]
        toolbar.sizeToFit()
        view.inputAccessoryView = toolbar
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        editor.view = view
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let coordinator = context.coordinator
        let fontSize = 18 * scale
        if view.isEditable != editable { view.isEditable = editable }
        guard view.markedTextRange == nil,
              coordinator.renderedText != editor.text || coordinator.fontSize != fontSize else { return }
        if coordinator.fontSize != fontSize {
            view.textContainerInset = .init(top: 3 * scale, left: scale, bottom: 3 * scale, right: scale)
            view.textContainer.lineFragmentPadding = 5 * scale
        }
        coordinator.fontSize = fontSize
        coordinator.renderedText = editor.text
        let display = RichMessageBody(mobileText: editor.text).mobileAttributedText(size: fontSize)
        if view.attributedText != display { coordinator.replaceText(in: view, with: display) }
    }

    func makeCoordinator() -> Coordinator { Coordinator(editor: editor) }

    final class Coordinator: NSObject, UITextViewDelegate {
        let editor: CaptionEditor
        var fontSize: CGFloat = 0
        var renderedText: NSAttributedString?
        init(editor: CaptionEditor) { self.editor = editor }

        func textViewDidChange(_ textView: UITextView) {
            if textView.markedTextRange == nil {
                let normalized = RichMessageBody(mobileText: textView.attributedText).mobileAttributedText(size: fontSize)
                if textView.attributedText != normalized { replaceText(in: textView, with: normalized) }
            }
            renderedText = textView.attributedText
            editor.text = textView.attributedText
        }

        func replaceText(in view: UITextView, with text: NSAttributedString) {
            let selection = view.selectedRange
            let attributes = view.typingAttributes
            view.attributedText = text
            if NSMaxRange(selection) <= text.length { view.selectedRange = selection }
            if text.length == 0 {
                view.typingAttributes = [.font: CardStyle.font(fontSize), .foregroundColor: CardStyle.uiInk]
            } else if selection.length == 0, let previousFont = attributes[.font] as? UIFont, previousFont.pointSize != fontSize {
                view.typingAttributes = attributes.merging([.font: CardStyle.font(fontSize)]) { _, replacement in replacement }
            }
        }
    }
}

struct PolaroidMessageText: UIViewRepresentable {
    let message: RichMessageBody
    let scale: CGFloat
    let size: CGSize

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(usingTextLayoutManager: false)
        view.backgroundColor = .clear
        view.isEditable = false
        view.isScrollEnabled = false
        view.accessibilityLabel = "Message"
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let current = context.coordinator
        guard size.width > 0, size.height > 0,
              current.message != message || current.size != size else { return }
        current.message = message
        current.size = size
        view.textContainerInset = .init(top: 3 * scale, left: scale, bottom: 3 * scale, right: scale)
        view.textContainer.lineFragmentPadding = 5 * scale
        let textWidth = max(1, size.width - 12 * scale)
        let textHeight = max(1, size.height - 6 * scale)
        let baseSize = 18 * scale

        func fits(_ factor: CGFloat) -> Bool {
            let text = message.mobileAttributedText(size: baseSize * factor)
            let size = CGSize(width: textWidth, height: .greatestFiniteMagnitude)
            return text.boundingRect(with: size, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height <= textHeight
        }

        var factor = 1.0
        view.isScrollEnabled = false
        if !fits(factor) {
            var lower = 0.08, upper = 1.0
            if fits(lower) {
                for _ in 0..<8 {
                    let midpoint = (lower + upper) / 2
                    if fits(midpoint) { lower = midpoint } else { upper = midpoint }
                }
                factor = lower
            } else {
                view.isScrollEnabled = true
            }
        }
        view.attributedText = message.mobileAttributedText(size: baseSize * factor)
    }

    func makeCoordinator() -> Cache { Cache() }

    final class Cache {
        var message: RichMessageBody?
        var size: CGSize = .zero
    }
}

extension RichMessageBody {
    init(mobileText: NSAttributedString) {
        var runs: [RichTextRun] = []
        mobileText.enumerateAttributes(in: NSRange(location: 0, length: mobileText.length)) { attributes, range, _ in
            let text = mobileText.attributedSubstring(from: range).string.replacingOccurrences(of: "\u{fffc}", with: "")
            guard !text.isEmpty else { return }
            let bold = isBold(attributes), italic = isItalic(attributes)
            let underline = (attributes[.underlineStyle] as? Int ?? 0) != 0
            if let previous = runs.last, previous.bold == bold, previous.italic == italic, previous.underline == underline {
                runs[runs.count - 1] = RichTextRun(text: previous.text + text, bold: bold, italic: italic, underline: underline)
            } else {
                runs.append(RichTextRun(text: text, bold: bold, italic: italic, underline: underline))
            }
        }
        self.init(runs: runs)
    }

    var mobileAttributedText: NSAttributedString { mobileAttributedText(size: 18) }

    func mobileAttributedText(size: CGFloat) -> NSAttributedString {
        let result = NSMutableAttributedString(string: "")
        let font = CardStyle.font(size)
        for run in runs {
            var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: CardStyle.uiInk]
            if run.bold { attributes[.strokeWidth] = -2.5 }
            if run.italic { attributes[.obliqueness] = 0.18 }
            if run.underline { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
            result.append(NSAttributedString(string: run.text, attributes: attributes))
        }
        return result
    }
}
