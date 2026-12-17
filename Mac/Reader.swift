import SwiftUI

enum AnnotationTint {
  case word, phrase, paragraph

  init(type: String) {
    switch type {
    case "word": self = .word
    case "paragraph": self = .paragraph
    default: self = .phrase
    }
  }
  var color: NSColor {
    switch self {
    case .word: return .systemYellow
    case .phrase: return .systemPurple
    case .paragraph: return .systemBlue
    }
  }
  var glassTintStrength: CGFloat { self == .paragraph ? 0.14 : 0.22 }
}

private final class NoteTip: NSHostingView<NoteTipContent> {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private struct NoteTipContent: View {
  let bodyText: String
  var body: some View {
    let snippet = String(bodyText.prefix(360))
    let width = (snippet as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 14)]).width
    Text(verbatim: snippet).font(.system(size: 14)).lineLimit(5)
      .fixedSize(horizontal: false, vertical: true)
      .frame(width: min(290, ceil(width) + 2), alignment: .leading).padding(.horizontal, 12).padding(.vertical, 9)
      .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
      .overlay(RoundedRectangle(cornerRadius: 9).stroke(.separator))
      .shadow(color: .black.opacity(0.12), radius: 4, y: 2).padding(6)
  }
}

class Passage: NSTextView {
  fileprivate struct Formatting: Equatable {
    let size, spacing: CGFloat
    let answerRanges: [NSRange]
    let notes: [Note]
    let selected: String?
    let style: Pref.HighlightStyle
  }
  fileprivate var formatting: Formatting?
  var openNote: ((Note) -> Void)?
  var inlineNotes: [Note] = []
  private var tracking: NSTrackingArea?
  private var pending: Task<Void, Never>?
  private var tip: NoteTip?
  private var hoverID: String?
  private var dismissal: Any?

  // Use glyph bounds, not the nearest insertion point (which can be past the last letter).
  func noteAt(_ point: NSPoint) -> Note? {
    guard reading || practicing, !inlineNotes.isEmpty, visibleRect.contains(point),
          let manager = layoutManager, let container = textContainer else { return nil }
    let p = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
    let glyph = manager.glyphIndex(for: p, in: container)
    guard glyph < manager.numberOfGlyphs,
          manager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container).contains(p)
    else { return nil }
    let index = manager.characterIndexForGlyph(at: glyph)
    return inlineNotes.last { $0.range.map { NSLocationInRange(index, $0) } == true }
  }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let tracking { removeTrackingArea(tracking) }
    let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited,
      .activeInKeyWindow, .inVisibleRect], owner: self)
    addTrackingArea(area)
    tracking = area
  }
  private var warmUntil = -TimeInterval.infinity
  private func retireTip(animated: Bool) {
    guard let old = tip else { return }
    tip = nil
    guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
      old.removeFromSuperview()
      return
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Motion.previewExit
      old.animator().alphaValue = 0
    } completionHandler: { old.removeFromSuperview() }
  }
  func hidePreview(animated: Bool = false) {
    pending?.cancel()
    pending = nil
    hoverID = nil
    if !animated { warmUntil = 0 }
    else if tip != nil { warmUntil = CACurrentMediaTime() + 0.18 }
    retireTip(animated: animated)
    if let dismissal { NSEvent.removeMonitor(dismissal); self.dismissal = nil }
  }
  override func viewWillMove(toWindow newWindow: NSWindow?) {
    hidePreview()
    if let window {
      NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: window)
    }
    super.viewWillMove(toWindow: newWindow)
    if let newWindow {
      NotificationCenter.default.addObserver(self, selector: #selector(windowInactive),
        name: NSWindow.didResignKeyNotification, object: newWindow)
    }
  }
  @objc private func windowInactive() { hidePreview() }
  override func mouseExited(with event: NSEvent) {
    super.mouseExited(with: event)
    if event.trackingArea === tracking { hidePreview(animated: true) }
  }
  override func mouseMoved(with event: NSEvent) {
    super.mouseMoved(with: event)
    guard reading else { return }
    let hit = noteAt(convert(event.locationInWindow, from: nil))
    guard hit?.id != hoverID else { return }
    pending?.cancel()
    guard let hit else { hidePreview(animated: true); return }
    let delay = tip != nil || CACurrentMediaTime() < warmUntil ? Motion.previewSwitchMS : Motion.previewWaitMS
    hoverID = hit.id
    pending = Task { @MainActor [weak self] in
      do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
      self?.displayPreview(hit)
    }
  }
  private func displayPreview(_ note: Note) {
    guard let window, window.isKeyWindow, window.attachedSheet == nil, let root = window.contentView,
          noteAt(convert(window.mouseLocationOutsideOfEventStream, from: nil))?.id == note.id
    else { hidePreview(); return }
    let view = NoteTip(rootView: NoteTipContent(bodyText: note.body))
    let size = view.fittingSize
    let p = root.convert(window.mouseLocationOutsideOfEventStream, from: nil)
    let x = max(0, min(root.bounds.width - size.width, p.x - size.width / 2))
    let above = p.y - size.height - 20
    let below = p.y + 20
    let y = root.isFlipped ? (above >= 0 ? above : below)
                           : (below + size.height <= root.bounds.height ? below : above)
    view.frame = NSRect(origin: NSPoint(x: x, y: y), size: size)
    let fade = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    view.alphaValue = fade ? 0 : 1
    retireTip(animated: true)
    root.addSubview(view, positioned: .above, relativeTo: nil)
    if fade {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = Motion.microSeconds
        context.timingFunction = CAMediaTimingFunction(name: .easeOut)
        view.animator().alphaValue = 1
      }
    }
    tip = view
    guard dismissal == nil else { return }
    dismissal = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .keyDown, .leftMouseDown,
                                                             .rightMouseDown]) { [weak self] event in
      self?.hidePreview()
      return event
    }
  }
  var annotate: ((NSRange) -> Void)?
  var reading = false
  var practicing = false
  private var addButton: NSButton?
  func hideSelectionButton() {
    addButton?.removeFromSuperview()
    addButton = nil
  }
  @objc private func addSelection() {
    hideSelectionButton()
    annotate?(selectedRange())
  }
  private func showSelectionButton() {
    let range = selectedRange()
    guard reading, range.length > 0, let layoutManager, let textContainer,
          !(string as NSString).substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return }
    let last = layoutManager.glyphRange(forCharacterRange: NSRange(location: NSMaxRange(range)-1, length: 1),
                                        actualCharacterRange: nil)
    let box = layoutManager.boundingRect(forGlyphRange: last, in: textContainer)
      .offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
    let button = NSButton(image: NSImage(systemSymbolName: "plus.bubble", accessibilityDescription: "添加批注")!,
                          target: self, action: #selector(addSelection))
    button.bezelStyle = .accessoryBarAction
    button.isBordered = true
    button.toolTip = "添加批注 ↩"
    let visible = visibleRect
    var x = min(visible.maxX - 32, max(visible.minX, box.midX - 15))
    var y = box.minY - 30
    if y < visible.minY { y = box.maxY + 2 }
    if y + 28 > visible.maxY {
      guard box.maxX + 34 <= visible.maxX else { return }
      x = box.maxX + 2
      y = max(visible.minY, box.midY - 14)
    }
    button.frame = NSRect(x: x, y: y, width: 30, height: 28)
    addSubview(button)
    addButton = button
  }
  private var locateTask: Task<Void, Never>?
  fileprivate var lastLocate: UUID?
  fileprivate func revealText(_ range: NSRange?) {
    locateTask?.cancel()
    guard let scroll = enclosingScrollView, let doc = scroll.documentView,
          let manager = layoutManager, let container = textContainer else { return }
    let clip = scroll.contentView
    var box = bounds
    if let range {
      let glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
      box = manager.boundingRect(forGlyphRange: glyphs, in: container)
        .offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
    }
    let rect = convert(box, to: doc)
    let visible = scroll.documentVisibleRect
    guard !visible.contains(rect), visible.height > 0 else { return }
    var destination = clip.bounds
    destination.origin.y += rect.height < visible.height
      ? rect.midY - visible.midY : rect.minY - visible.minY
    let point = clip.constrainBoundsRect(destination).origin
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      clip.scroll(to: point)
    } else {
      // Advance the clip view directly so SwiftUI also sees intermediate offsets.
      let start = clip.bounds.origin
      let began = CACurrentMediaTime()
      let event = lastLocate
      locateTask = Task { @MainActor [weak self, weak clip] in
        var previous = start
        while !Task.isCancelled, let self, let clip, self.lastLocate == event,
              self.enclosingScrollView?.contentView === clip, clip.bounds.origin == previous {
          let t = min(1, (CACurrentMediaTime() - began) / 0.24)
          let eased = t * t * (3 - 2 * t)
          clip.scroll(to: NSPoint(x: start.x, y: start.y + (point.y - start.y) * eased))
          previous = clip.bounds.origin
          if t >= 1 { break }
          do { try await Task.sleep(for: .milliseconds(8)) } catch { return }
        }
      }
    }
  }
  private var target: NSRange?
  private var tint: AnnotationTint?
  private var effect: PassageGlass?
  private var leavingGlass: PassageGlass?
  static let exitMilliseconds = Motion.glassExitMS

  func showGlass(range: NSRange?, tint: AnnotationTint?, fadeOut: Bool) {
    if !fadeOut {
      leavingGlass?.removeFromSuperview()
      leavingGlass = nil
    }
    if range == nil, let old = effect {
      effect = nil
      if fadeOut {
        leavingGlass = old
        NSAnimationContext.runAnimationGroup { context in
          context.duration = Double(Self.exitMilliseconds) / 1000
          context.timingFunction = CAMediaTimingFunction(name: .easeOut)
          old.animator().alphaValue = 0
        } completionHandler: { [weak self, weak old] in
          old?.removeFromSuperview()
          if self?.leavingGlass === old { self?.leavingGlass = nil }
        }
      } else {
        old.removeFromSuperview()
      }
    }
    guard target != range || self.tint != tint else { return }
    target = range
    self.tint = tint
    if range != nil {
      needsLayout = true
      DispatchQueue.main.async { [weak self] in self?.layoutSubtreeIfNeeded() }
    }
  }

  override func layout() {
    super.layout()
    guard let range = target, let tint, range.length > 0, let manager = layoutManager,
          let container = textContainer, bounds.width > 1, container.size.width > 1 else { return }
    manager.ensureLayout(for: container)
    let glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
    let origin = textContainerOrigin
    var rects: [NSRect] = []
    manager.enumerateLineFragments(forGlyphRange: glyphs) { _, _, container, line, _ in
      let selectedGlyphs = NSIntersectionRange(line, glyphs)
      guard selectedGlyphs.length > 0 else { return }
      let box = manager.boundingRect(forGlyphRange: selectedGlyphs, in: container)
        .offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -6, dy: -3).intersection(self.bounds)
      if !box.isEmpty { rects.append(box) }
    }
    guard let first = rects.first else { return }
    if tint == .paragraph { rects = [rects.dropFirst().reduce(first) { $0.union($1) }] }
    if let effect, effect.frame == bounds, effect.rects == rects, effect.tint == tint { return }
    effect?.removeFromSuperview()
    let next = PassageGlass(frame: bounds, rects: rects, manager: manager,
                            glyphs: glyphs, origin: origin, tint: tint)
    let entering = effect == nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    effect = next
    next.alphaValue = entering ? 0 : 1
    addSubview(next)
    if entering {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = Motion.Fade.local.duration
        next.animator().alphaValue = 1
      }
    }
  }
  override func keyDown(with event: NSEvent) {
    hideSelectionButton()
    if event.isReturnKey, !event.modifierFlags.contains(.command), selectedRange().length > 0 {
      if !event.isARepeat { annotate?(selectedRange()) }
      return
    }
    super.keyDown(with: event)
  }
  var action: ((NSRange) -> Void)?
  override func mouseDown(with event: NSEvent) {
    hidePreview()
    hideSelectionButton()
    let hit = noteAt(convert(event.locationInWindow, from: nil))
    super.mouseDown(with: event)
    action?(selectedRange())
    if selectedRange().length == 0, let hit, event.clickCount == 1 {
      openNote?(hit)
      return
    }
    showSelectionButton()
  }
}
private final class PassageGlass: NSView {
  let rects: [NSRect]
  let tint: AnnotationTint
  override var isFlipped: Bool { true }

  init(frame: NSRect, rects: [NSRect], manager: NSLayoutManager, glyphs: NSRange,
       origin: NSPoint, tint: AnnotationTint) {
    self.rects = rects
    self.tint = tint
    super.init(frame: frame)
    wantsLayer = true
    setAccessibilityElement(false)
    if #available(macOS 26.0, *) {
      for rect in rects {
        let glass = NSGlassEffectView(frame: rect)
        glass.style = .clear
        glass.cornerRadius = 7
        glass.tintColor = tint.color.withAlphaComponent(tint.glassTintStrength)
        glass.alphaValue = 0.68
        glass.setAccessibilityElement(false)
        // The backdrop refracts the original passage. Draw the same glyphs in front
        // of the glass so the effect never interrupts reading.
        glass.contentView = PassageGlassInk(
          size: rect.size, manager: manager, glyphs: glyphs,
          origin: NSPoint(x: origin.x - rect.minX, y: origin.y - rect.minY))
        addSubview(glass)
      }
    }
  }
  required init?(coder: NSCoder) { nil }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func draw(_ dirtyRect: NSRect) {
    if #available(macOS 26.0, *) { return }
    for rect in rects where rect.intersects(dirtyRect) {
      let shape = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
      tint.color.withAlphaComponent(0.14).setFill()
      shape.fill()
      tint.color.withAlphaComponent(0.32).setStroke()
      shape.stroke()
    }
  }
}

private final class PassageGlassInk: NSView {
  weak var manager: NSLayoutManager?
  let glyphs: NSRange
  let origin: NSPoint
  override var isFlipped: Bool { true }

  init(size: NSSize, manager: NSLayoutManager, glyphs: NSRange, origin: NSPoint) {
    self.manager = manager
    self.glyphs = glyphs
    self.origin = origin
    super.init(frame: NSRect(origin: .zero, size: size))
    autoresizingMask = [.width, .height]
    setAccessibilityElement(false)
  }
  required init?(coder: NSCoder) { nil }
  override func draw(_ dirtyRect: NSRect) {
    guard let manager, NSMaxRange(glyphs) <= manager.numberOfGlyphs else { return }
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(rect: bounds).addClip()
    manager.drawGlyphs(forGlyphRange: glyphs, at: origin)
    NSGraphicsContext.restoreGraphicsState()
  }
}

struct Paragraph: NSViewRepresentable {
  var practicing = false
  var answerRanges: [NSRange] = []
  var locateEvent: UUID? = nil
  // Reserve drawing space around the glyphs without changing their line width.
  static let gutter: CGFloat = 8
  private static let verticalInset: CGFloat = 5
  let text: String, pref: Pref, notes: [Note], active: String, preview: Bool, hovering: Bool,
    selecting: Bool,
    highlightEvent: UUID?, highlightFading: Bool,
    openNote: (Note) -> Void,
    annotate: (NSRange) -> Void,
    action: (NSRange) -> Void
  func makeNSView(context: Context) -> Passage {
    let v = Passage(frame: .zero)
    v.isEditable = false
    v.drawsBackground = false
    v.isVerticallyResizable = true
    v.textContainerInset = NSSize(width: Self.gutter, height: Self.verticalInset)
    v.textContainer?.lineFragmentPadding = 0
    v.textContainer?.widthTracksTextView = false
    return v
  }
  func updateNSView(_ v: Passage, context: Context) {
    v.action = action
    v.annotate = annotate
    v.reading = preview
    v.practicing = practicing
    v.openNote = openNote
    v.inlineNotes = (preview || practicing) ? notes.filter { $0.type != "paragraph" } : []
    if !selecting { v.hideSelectionButton() }
    let selected = highlightEvent == nil && !hovering ? nil : notes.first { $0.id == active }
    let formatting = Passage.Formatting(size: pref.size, spacing: pref.spacing, answerRanges: answerRanges, notes: notes,
                                        selected: selected?.id, style: pref.highlightStyle)
    // Selection callbacks and glass lifetime can change without changing the glyphs.
    if v.formatting != formatting || !v.string.utf8.elementsEqual(text.utf8) {
      updateText(v, selected: selected)
      v.formatting = formatting
    }
    if let event = locateEvent, event == highlightEvent, event != v.lastLocate, let selected {
      v.lastLocate = event
      DispatchQueue.main.async { [weak v] in
        guard let v, v.lastLocate == event, v.formatting?.selected == selected.id else { return }
        v.revealText(selected.range)
      }
    }
    let glass = pref.highlightStyle == .glass && (hovering || !highlightFading) ? selected : nil
    let range = glass.map { $0.range ?? NSRange(location: 0, length: v.textStorage?.length ?? 0) }
    v.showGlass(range: range, tint: glass.map { AnnotationTint(type: $0.type) },
                fadeOut: highlightFading && selected != nil)
  }
  private func updateText(_ v: Passage, selected: Note?) {
    let style = NSMutableParagraphStyle()
    style.lineSpacing = pref.spacing
    let s = NSMutableAttributedString(
      string: text,
      attributes: [
        .font: NSFont(name: "Georgia", size: pref.size) ?? NSFont.systemFont(ofSize: pref.size),
        .foregroundColor: NSColor.labelColor, .paragraphStyle: style,
      ])
    if let selected {
      // The selected treatment is the only color, even when ranges overlap.
      if pref.highlightStyle == .underline {
        let range = selected.range ?? NSRange(location: 0, length: s.length)
        s.addAttributes([.underlineStyle: 1, .underlineColor: NSColor.systemRed], range: range)
      }
    } else {
      for n in notes.sorted(by: { $0.type == "word" && $1.type != "word" }) {
        guard n.type != "paragraph", let range = n.range else { continue }
        let tint = AnnotationTint(type: n.type)
        s.addAttribute(.backgroundColor, value: tint.color.withAlphaComponent(0.14), range: range)
      }
    }
    for range in answerRanges where range.location >= 0 && NSMaxRange(range) <= s.length {
      s.addAttributes([.underlineStyle: NSUnderlineStyle.single.rawValue,
                       .underlineColor: NSColor.systemBlue], range: range)
    }
    if v.textStorage?.isEqual(to: s) != true {
      let previous = v.selectedRange()
      v.textStorage?.setAttributedString(s)
      if NSMaxRange(previous) <= s.length { v.setSelectedRange(previous) }
    }
  }
  func sizeThatFits(_ proposal: ProposedViewSize, nsView v: Passage, context: Context) -> CGSize? {
    guard let w = proposal.width, w > 0, w.isFinite, let c = v.textContainer,
      let l = v.layoutManager
    else { return nil }
    let size = NSSize(width: max(1, w - 2 * Self.gutter), height: CGFloat.greatestFiniteMagnitude)
    if c.containerSize != size { c.containerSize = size }
    l.ensureLayout(for: c)
    return CGSize(width: w, height: ceil(l.usedRect(for: c).height) + 2 * Self.verticalInset + 4)
  }
}
