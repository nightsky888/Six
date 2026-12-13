import SwiftUI

extension NSEvent {
  var isReturnKey: Bool { keyCode == 36 || keyCode == 76 }
}

final class NoteTextView: NSTextView {
  var submit: (() -> Void)?
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    guard window != nil else { return }
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      window?.makeFirstResponder(self)
    }
  }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if event.isReturnKey && event.modifierFlags.contains(.command) && !hasMarkedText() {
      insertNewline(nil)
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
  override func keyDown(with event: NSEvent) {
    // Let the input method finish composing before interpreting Return.
    guard event.isReturnKey, !hasMarkedText() else {
      super.keyDown(with: event)
      return
    }
    guard !event.isARepeat else { return }
    if event.modifierFlags.contains(.command) { insertNewline(nil) } else { submit?() }
  }
}

struct NoteInput: NSViewRepresentable {
  @Binding var text: String
  let submit: () -> Void
  class Coordinator: NSObject, NSTextViewDelegate {
    var binding: Binding<String>
    init(_ binding: Binding<String>) { self.binding = binding }
    func textDidChange(_ notification: Notification) {
      if let v = notification.object as? NSTextView { binding.wrappedValue = v.string }
    }
  }
  func makeCoordinator() -> Coordinator { Coordinator($text) }
  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSScrollView()
    scroll.drawsBackground = false
    let v = NoteTextView(frame: scroll.contentView.bounds)
    v.isRichText = false
    v.drawsBackground = false
    v.allowsUndo = true
    v.font = .systemFont(ofSize: 20)
    v.textColor = .labelColor
    v.isVerticallyResizable = true
    v.autoresizingMask = [.width]
    v.textContainer?.widthTracksTextView = true
    v.string = text
    v.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
    v.delegate = context.coordinator
    scroll.documentView = v
    return scroll
  }
  func updateNSView(_ scroll: NSScrollView, context: Context) {
    (scroll.documentView as? NoteTextView)?.submit = submit
  }
}
