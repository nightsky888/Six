import SwiftUI

enum Motion {
  static let microSeconds = 0.09
  static let micro = Animation.easeOut(duration: microSeconds)
  static let layout = Animation.smooth(duration: 0.21)
  static let chrome = Animation.easeOut(duration: 0.16)
  static let glassExitMS = 180
  static let previewWaitMS = 200
  static let scrollWaitMS = 550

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
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var appeared = false

  func body(content: Content) -> some View {
    content.opacity(appeared || reduced ? 1 : 0)
      .animation(reduced ? nil : Motion.Fade.local.animation, value: appeared)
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
      .opacity(dim ? 0.55 : 1)
      .animation(reduced || over || focused ? nil : Motion.chrome, value: dim)
  }
}

extension View {
  func contentFade<Value: Equatable>(on value: Value, style: Motion.Fade = .local) -> some View {
    modifier(ContentFade(value: value, style: style))
  }
  func revealOnAppear() -> some View { modifier(Reveal()) }
  func readerChrome(scrolling: Bool) -> some View { modifier(ReaderChrome(scrolling: scrolling)) }
}
