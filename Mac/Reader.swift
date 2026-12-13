import SwiftUI

class Passage: NSTextView {
  var annotate: ((NSRange) -> Void)?
  private var pendingPulse: NSRange?
  private var pulseID = ""

  func requestPulse(id: String, range: NSRange?) {
    guard pulseID != id else { return }
    pulseID = id
    pendingPulse = range
    if range != nil {
      needsLayout = true
      // Let the text container finish sizing before measuring its line fragments.
      DispatchQueue.main.async { [weak self] in self?.layoutSubtreeIfNeeded() }
    }
  }

  override func layout() {
    super.layout()
    guard let range = pendingPulse, let manager = layoutManager, let container = textContainer,
          bounds.width > 1, container.size.width > 1 else { return }
    pendingPulse = nil
    manager.ensureLayout(for: container)
    let glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
    let origin = textContainerOrigin
    var rects: [NSRect] = []
    manager.enumerateEnclosingRects(
      forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
      in: container
    ) { rect, _ in
      let box = rect.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -2, dy: 1)
        .intersection(self.bounds)
      if !box.isEmpty { rects.append(box) }
    }
    guard !rects.isEmpty else { return }
    let flash = PassagePulse(frame: bounds, rects: rects)
    addSubview(flash)
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.55
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      flash.animator().alphaValue = 0
    } completionHandler: {
      flash.removeFromSuperview()
    }
  }
  override func keyDown(with event: NSEvent) {
    if event.isReturnKey, !event.modifierFlags.contains(.command), selectedRange().length > 0 {
      if !event.isARepeat { annotate?(selectedRange()) }
      return
    }
    super.keyDown(with: event)
  }
  var action: ((NSRange) -> Void)?
  override func mouseDown(with event: NSEvent) {
    super.mouseDown(with: event)
    action?(selectedRange())
  }
}
private final class PassagePulse: NSView {
  let rects: [NSRect]
  override var isFlipped: Bool { true }

  init(frame: NSRect, rects: [NSRect]) {
    self.rects = rects
    super.init(frame: frame)
    wantsLayer = true
    setAccessibilityElement(false)
  }
  required init?(coder: NSCoder) { nil }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func draw(_ dirtyRect: NSRect) {
    NSColor.controlAccentColor.withAlphaComponent(0.26).setFill()
    for rect in rects where rect.intersects(dirtyRect) {
      NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
    }
  }
}

struct Paragraph: NSViewRepresentable {
  let text: String, pref: Pref, notes: [Note], active: String, pulseNote: String,
    annotate: (NSRange) -> Void,
    action: (NSRange) -> Void
  func makeNSView(context: Context) -> Passage {
    let v = Passage(frame: .zero)
    v.isEditable = false
    v.drawsBackground = false
    v.isVerticallyResizable = true
    v.textContainer?.lineFragmentPadding = 0
    v.textContainer?.widthTracksTextView = false
    return v
  }
  func updateNSView(_ v: Passage, context: Context) {
    v.action = action
    v.annotate = annotate
    let style = NSMutableParagraphStyle()
    style.lineSpacing = pref.spacing
    let s = NSMutableAttributedString(
      string: text,
      attributes: [
        .font: NSFont(name: "Georgia", size: pref.size) ?? NSFont.systemFont(ofSize: pref.size),
        .foregroundColor: NSColor.labelColor, .paragraphStyle: style,
      ])
    for n in notes.sorted(by: { $0.type == "word" && $1.type != "word" }) {
      let r = n.type == "paragraph" ? NSRange(location: 0, length: s.length) : n.range!
      if n.type != "paragraph" {
        s.addAttribute(
          .backgroundColor,
          value: (n.type == "word" ? NSColor.systemYellow : NSColor.systemPurple)
            .withAlphaComponent(0.14), range: r)
      }
      if active == n.id {
        s.addAttributes(
          [.underlineStyle: 1, .underlineColor: NSColor.systemRed], range: r)
      }
    }
    if v.textStorage?.isEqual(to: s) != true { v.textStorage?.setAttributedString(s) }
    let target = notes.first { $0.id == pulseNote }
    let range = target.map { $0.range ?? NSRange(location: 0, length: s.length) }
    v.requestPulse(id: pulseNote, range: range)
  }
  func sizeThatFits(_ proposal: ProposedViewSize, nsView v: Passage, context: Context) -> CGSize? {
    guard let w = proposal.width, w > 0, w.isFinite, let c = v.textContainer,
      let l = v.layoutManager
    else { return nil }
    c.containerSize = NSSize(width: w, height: CGFloat.greatestFiniteMagnitude)
    l.ensureLayout(for: c)
    return CGSize(width: w, height: ceil(l.usedRect(for: c).height) + 6)
  }
}
