import SwiftUI

struct PracticeView: View {
  let book: Book
  let round: PracticeRound
  let update: (PracticeRound) -> Void
  let star: (String, Bool) -> Void
  let leave: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var revealed = Set<String>()
  @State private var focusID = ""
  @State private var questionChange = Motion.Burst()
  @State private var hover = ""

  private var passage: Bool { round.mode == .passage }
  private var current: [Note] {
    let notes = Dictionary(uniqueKeysWithValues: book.notes.map { ($0.id, $0) })
    return round.current.compactMap { notes[$0] }
  }
  private var target: String {
    round.current.contains(focusID) ? focusID : round.current.first ?? ""
  }
  private var allVisible: Bool { Set(round.current).isSubset(of: revealed) }
  private func toggle(_ n: Note) {
    focusID = n.id
    if !revealed.insert(n.id).inserted { revealed.remove(n.id) }
  }
  private func toggleAll() { revealed = allVisible ? [] : Set(round.current) }
  private func select(_ direction: Int) {
    let ids = round.current
    guard let i = ids.firstIndex(of: target) else { return }
    focusID = ids[(i + direction + ids.count) % ids.count]
  }
  private func reset() {
    focusID = ""
    hover = ""
    revealed = []
  }
  private func advance(_ direction: Int) {
    go(to: round.cursor + direction)
  }
  private func go(to index: Int) {
    guard index >= 0, index != round.cursor else { return }
    var next = round
    next.move(index - round.cursor)
    if next.finished { leave(); return }
    reset()
    update(next)
    questionChange.advance()
  }
  var body: some View {
    VStack(spacing: 18) {
      if let n = current.first {
        let article = book.article(n.articleId)
        ScrollViewReader { proxy in
          GeometryReader { bounds in
            ScrollView {
              if passage {
                original(article.paragraphs[n.index])
              } else {
                flashcard(n, article.paragraphs[n.index])
                  // Anchor the prompt independently of the answer height.
                  .padding(.top, bounds.size.height * 0.26)
              }
            }
          }.id(round.cursor)
            .onChange(of: focusID) { _, id in
              if passage && !id.isEmpty { proxy.scrollTo(id) }
            }
        }
        .contentFade(on: questionChange.pulse)
        VStack(spacing: 8) {
          footer
          progressBar.offset(y: 18)
        }
      }
    }.frame(maxWidth: 820).padding(.horizontal, 36).padding(.vertical, 24)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background { PracticeKeys(handle: handle) }
  }
  private func handle(_ key: PracticeKey) {
    if key == .exit { leave(); return }
    guard !round.finished else { return }
    switch key {
    case .back: advance(-1)
    case .forward: advance(1)
    case .up: select(-1)
    case .down: select(1)
    case .reveal: toggleAll()
    case .star: star(target, !book.stars.contains(target))
    case .unstar: star(target, false)
    case .exit: break
    }
  }

  private func original(_ paragraph: String) -> some View {
    VStack(alignment: .leading, spacing: 20) {
      Paragraph(practicing: true, text: paragraph, pref: book.preferences ?? Pref(), notes: current,
                active: hover, preview: false, hovering: !hover.isEmpty, selecting: false,
                highlightEvent: nil, highlightFading: false, openNote: toggle,
                annotate: { _ in }, action: { _ in })
        .frame(maxWidth: .infinity)
      HStack {
        Text("本段批注 · \(current.count)").fontWeight(.medium)
        Spacer()

      }.font(.callout).foregroundStyle(.secondary)
      NoteGrid {
        ForEach(current) { n in
          HStack(alignment: .top, spacing: 4) {
            Button { toggle(n) } label: {
              VStack(alignment: .leading, spacing: 8) {
                Text(n.quote ?? "段落批注").font(.headline).fixedSize(horizontal: false, vertical: true)
                if revealed.contains(n.id) {
                  Text(n.body).font(.body).fixedSize(horizontal: false, vertical: true).revealOnAppear()
                } else {
                  Text("点击查看批注").foregroundStyle(.secondary).font(.callout)
                }
              }.frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                .padding(.vertical, 14).padding(.leading, 14).contentShape(Rectangle())
            }.buttonStyle(.plain)
            StarControl(on: book.stars.contains(n.id)) { value in
              focusID = n.id
              star(n.id, value)
            }.padding(7)
          }
          .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
          .overlay(RoundedRectangle(cornerRadius: 10)
            .strokeBorder(target == n.id ? Color.sixBlue : Color.secondary.opacity(0.15), lineWidth: 1.4)
            .animation(reduced ? nil : Motion.micro, value: target == n.id)
            .allowsHitTesting(false))
          .onHover { over in
            if over { hover = n.id } else if hover == n.id { hover = "" }
          }.onDisappear { if hover == n.id { hover = "" } }
          .id(n.id)
        }
      }
    }.padding(.horizontal, 8).padding(.vertical, 12)
  }

  private func flashcard(_ n: Note, _ paragraph: String) -> some View {
    let short = n.practiceType == "word" || n.practiceType == "phrase"
    return VStack(spacing: 22) {
      Text(n.quote ?? paragraph).font(.custom("Georgia", size: short ? 34 : 22))
        .multilineTextAlignment(short ? .center : .leading).textSelection(.enabled)
        .lineSpacing(5).fixedSize(horizontal: false, vertical: true)
      if short {
        Text(n.context(in: paragraph)).font(.custom("Georgia", size: 19)).lineSpacing(5)
          .foregroundStyle(.secondary).multilineTextAlignment(.center).textSelection(.enabled)
      }
      if revealed.contains(n.id) {
        Divider()
        Text(n.body).font(.system(size: 19)).lineSpacing(5).textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true).revealOnAppear()
      }
    }.padding(.horizontal, 24).frame(maxWidth: 640)
      .frame(maxWidth: .infinity)
  }

  private var progressBar: some View {
    let count = round.steps.count
    let fraction = CGFloat(round.cursor + 1) / CGFloat(count)
    return GeometryReader { bounds in
      let width = bounds.size.width
      Capsule().fill(.primary.opacity(0.12))
        .frame(height: 3)
        .overlay(alignment: .leading) {
          Capsule().fill(.primary.opacity(0.48))
            .frame(width: width * fraction)
            .animation(reduced ? nil : .smooth(duration: 0.30), value: fraction)
        }
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
          guard width > 0 else { return }
          let position = min(max(value.location.x / width, 0), 1)
          go(to: max(0, Int(ceil(position * CGFloat(count))) - 1))
        })
    }
    .frame(maxWidth: 576).frame(height: 24)
    .accessibilityElement()
    .accessibilityLabel("复习进度")
    .accessibilityValue("第 \(round.cursor + 1) 条，共 \(count) 条")
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment where round.cursor + 1 < count: advance(1)
      case .decrement: advance(-1)
      default: break
      }
    }
  }

  private var footer: some View {
    HStack {
      Button { advance(-1) } label: { Image(systemName: "chevron.left").frame(width: 32,height: 25) }
        .buttonStyle(ReadingButtonStyle()).disabled(round.cursor == 0).accessibilityLabel("上一条")
      Spacer()
      Button(allVisible ? "隐藏批注" : (passage ? "显示全部批注" : "显示批注"), action: toggleAll)
        .readingAction().help("空格键")
      Spacer()
      let last = round.cursor + 1 == round.steps.count
      Button { advance(1) } label: {
        Image(systemName: last ? "checkmark" : "chevron.right").frame(width: 32,height: 25)
      }.buttonStyle(ReadingButtonStyle()).help(last ? "返回" : "下一条").accessibilityLabel(last ? "返回" : "下一条")
    }.frame(maxWidth: 410)
  }
}

enum PracticeKey {
  case back, forward, up, down, exit, reveal, star, unstar
  static func resolve(_ code: UInt16, _ flags: NSEvent.ModifierFlags) -> Self? {
    guard flags.intersection([.command, .control, .option]).isEmpty else { return nil }
    if code == 1 { return flags.contains(.shift) ? .unstar : .star }
    guard !flags.contains(.shift) else { return nil }
    return [123: .back, 124: .forward, 126: .up, 125: .down, 53: .exit, 49: .reveal][code]
  }
}

// Keep review shortcuts local to this view, including when the paragraph has first responder.
struct PracticeKeys: NSViewRepresentable {
  let handle: (PracticeKey) -> Void
  final class Monitor: NSView {
    var token: Any?
    var action: ((PracticeKey) -> Void)?
  }
  func makeNSView(context: Context) -> Monitor {
    let view = Monitor()
    view.token = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak view] event in
      guard let view, let window = view.window, window === event.window, window.isKeyWindow,
            window.attachedSheet == nil, (window.firstResponder as? NSTextView)?.isEditable != true,
            let key = PracticeKey.resolve(event.keyCode, event.modifierFlags) else { return event }
      if !event.isARepeat || key == .forward || key == .back { view.action?(key) }
      return nil
    }
    return view
  }
  func updateNSView(_ v: Monitor, context: Context) { v.action = handle }
  static func dismantleNSView(_ view: Monitor, coordinator: ()) {
    if let token = view.token { NSEvent.removeMonitor(token) }
  }
}

extension View {
  @ViewBuilder func practiceWindowTitle(hidden: Bool) -> some View {
    if #available(macOS 15, *) {
      toolbar(removing: hidden ? .title : nil)
    } else {
      self
    }
  }
}
