import SwiftUI

enum Motion {
  static let arrival = Animation.timingCurve(0.2, 0.8, 0.25, 1, duration: 0.23)
  static let rebound = Animation.spring(duration: 0.28, bounce: 0.23)
  static let microSeconds = 0.09
  static let micro = Animation.easeOut(duration: microSeconds)
  static let layout = Animation.smooth(duration: 0.21)
  static let answer = Animation.smooth(duration: 0.22)
  static let locate = Animation.easeInOut(duration: 0.24)
  static let previewSwitchMS = 60
  static let previewExit = 0.10
  static let glassExitMS = 180
  static let previewWaitMS = 200
  static let scrollWaitMS = 380

  // Record the action in the same transaction as the content change.
  struct Burst {
    private var last = -TimeInterval.infinity
    private(set) var pulse = 0

    @MainActor mutating func advance() {
      let now = CACurrentMediaTime()
      defer { last = now }
      guard now - last >= Fade.local.duration else { return }
      if let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return }
      pulse &+= 1
    }
  }

  enum Fade {
    case page, local
    var duration: Double { self == .page ? 0.19 : 0.13 }
    var start: Double { self == .page ? 0.80 : 0.90 }
    var animation: Animation { .easeOut(duration: duration) }
  }
}

// A burst changes the underlying content immediately, but only starts one fade.
// Keep this modifier outside .id so a replaced scroll view inherits the current opacity.
private struct ContentFade<Value: Equatable>: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let value: Value
  let style: Motion.Fade

  func body(content: Content) -> some View {
    let disabled = reduceMotion
    let fade = style
    return ZStack { content }.keyframeAnimator(initialValue: 1.0, trigger: value) { view, opacity in
      return view.opacity(disabled ? 1 : opacity)
    } keyframes: { current in
      KeyframeTrack(\.self) {
        MoveKeyframe(current < 1 ? current : fade.start)
        LinearKeyframe(1.0, duration: fade.duration, timingCurve: .easeOut)
      }
    }
  }
}

// An answer is removed synchronously when hidden, including mid-reveal.
private struct Reveal: ViewModifier {
  var delay: Double
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var appeared = false

  func body(content: Content) -> some View {
    content.opacity(appeared || reduced ? 1 : 0)
      .offset(y: appeared || reduced ? 0 : 5)
      .animation(reduced ? nil : Motion.arrival.delay(delay), value: appeared)
      .onAppear { appeared = true }
  }
}

private struct ReaderChrome: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var over = false
  @FocusState private var focused: Bool
  let scrolling: Bool

  func body(content: Content) -> some View {
    let dim = scrolling && !reduced && !over && !focused
    content.focused($focused)
      .onHover { over = $0 }
      .opacity(dim ? 0.64 : 1)
      .animation(reduced || over || focused ? nil : .easeOut(duration: dim ? 0.13 : 0.23), value: dim)
  }
}

extension View {
  func contentFade<Value: Equatable>(on value: Value, style: Motion.Fade = .local) -> some View {
    modifier(ContentFade(value: value, style: style))
  }
  func revealOnAppear(delay: Double = 0) -> some View { modifier(Reveal(delay: delay)) }
  func readerChrome(scrolling: Bool) -> some View { modifier(ReaderChrome(scrolling: scrolling)) }
}

// Draw the glyph only on selection. A deselected row always has a complete icon.
struct NavigationGlyph: View {
  let index: Int
  let selected: Bool
  let weight: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduced

  var body: some View {
    let active = selected && !reduced
    Color.clear.keyframeAnimator(initialValue: CGFloat(1), trigger: selected) { base, progress in
      base.overlay {
        if index == 2 {
          Image(systemName: "gearshape").font(.system(size: 15))
            .rotationEffect(.degrees(active ? Double(progress - 1) * 55 : 0))
        } else {
          SixGlyph(kind: index).trim(from: 0, to: active ? progress : 1)
            .stroke(style: StrokeStyle(lineWidth: weight, lineCap: .round, lineJoin: .round))
        }
      }
    } keyframes: { _ in
      MoveKeyframe(0.18)
      LinearKeyframe(1, duration: 0.32, timingCurve: .easeOut)
    }
  }
}

struct StarRays: View {
  @State private var expanded = false
  var body: some View {
    ZStack {
      ForEach(0..<6, id: \.self) { i in
        Capsule().fill(.orange)
          .frame(width: 1.6, height: expanded ? 1 : 4)
          .offset(y: expanded ? -16 : -8)
          .rotationEffect(.degrees(Double(i) * 60 + 15))
      }
    }
    .opacity(expanded ? 0 : 1)
    .animation(.easeOut(duration: 0.29), value: expanded)
    .onAppear { expanded = true }
    .allowsHitTesting(false).accessibilityHidden(true)
  }
}

struct CompletionMark: View {
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var drawn = false
  var body: some View {
    Circle().fill(Color.sixBlue).frame(width: 20, height: 20)
      .overlay {
        Path { path in
          path.move(to: CGPoint(x: 5, y: 10))
          path.addLine(to: CGPoint(x: 8.5, y: 13.5))
          path.addLine(to: CGPoint(x: 15, y: 6.5))
        }.trim(from: 0, to: reduced || drawn ? 1 : 0)
          .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
          .animation(reduced ? nil : Motion.arrival.delay(0.09), value: drawn)
      }
      .onAppear { drawn = true }
  }
}
