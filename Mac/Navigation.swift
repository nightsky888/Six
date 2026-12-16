import SwiftUI

struct SectionKey: FocusedValueKey {
  typealias Value = Binding<Int>
}

extension FocusedValues {
  var readingSection: Binding<Int>? {
    get { self[SectionKey.self] }
    set { self[SectionKey.self] = newValue }
  }
}

struct SectionCommands: Commands {
  @FocusedBinding(\.readingSection) private var section
  var body: some Commands {
    CommandGroup(after: .toolbar) {
      Divider()
      Button("精读") { section = 0 }.keyboardShortcut("1").disabled(section == nil)
      Button("复习") { section = 1 }.keyboardShortcut("2").disabled(section == nil)
      Button("设置") { section = 2 }.keyboardShortcut("3").disabled(section == nil)
    }
  }
}

extension View {
  @ViewBuilder func readingAction(primary: Bool = false) -> some View {
    if #available(macOS 26.0, *) {
      if primary { self.buttonStyle(.glassProminent) } else { self.buttonStyle(.glass) }
    } else {
      if primary { self.buttonStyle(.borderedProminent) } else { self.buttonStyle(.bordered) }
    }
  }
}

struct PageNavigation: View {
  @Binding var selection: Int
  let articles: Int
  let notes: Int
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorSchemeContrast) private var contrast

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        row(0, "精读", count: articles)
        row(1, "复习", count: notes)
        row(2, "设置")
      }
      .padding(.horizontal, 10).padding(.top, 4)
    }
  }

  private func row(_ index: Int, _ title: String, count: Int? = nil) -> some View {
    let selected = selection == index
    return Button {
      selection = index
    } label: {
      HStack(spacing: 7) {
        Group {
          if index == 2 {
            Image(systemName: "gearshape").font(.system(size: 15))
          } else {
            SixGlyph(kind: index)
              .stroke(style: StrokeStyle(lineWidth: contrast == .increased ? 1.35 : 1, lineCap: .round, lineJoin: .round))
          }
        }
        .foregroundStyle(selected ? Color.white : .sixBlue)
        .frame(width: 18, height: 18).accessibilityHidden(true)
        Text(title).fontWeight(selected ? .semibold : .regular)
          .foregroundStyle(selected ? Color.white : .primary)
        Spacer()
        if let count {
          Text(count, format: .number).monospacedDigit()
            .foregroundStyle(selected ? Color.white : .secondary)
        }
      }
      .padding(.leading, 6).padding(.trailing, 9)
      .frame(minHeight: 32)
      .background(
        selected ? Color.sixBlue : .clear,
        in: RoundedRectangle(cornerRadius: 8))
      .animation(reduceMotion ? nil : Motion.Fade.local.animation, value: selected)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

struct SixGlyph: Shape {
  let kind: Int

  func path(in rect: CGRect) -> Path {
    var p = Path()
    func move(_ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x: x, y: y)) }
    func line(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: CGPoint(x: x, y: y)) }
    func bend(_ x: CGFloat, _ y: CGFloat, via cx: CGFloat, _ cy: CGFloat) {
      p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy))
    }
    switch kind {
    case 0:
      move(5, 21)
      line(5, 5)
      bend(7, 3, via: 5, 3)
      line(17, 3)
      bend(19, 5, via: 19, 3)
      line(19, 21)
      line(12, 16.5)
      p.closeSubpath()
    case 1:
      p.addArc(center: CGPoint(x: 12, y: 12), radius: 9,
               startAngle: .degrees(165), endAngle: .degrees(-150), clockwise: true)
      move(4.2, 2.5); line(4.2, 7.5); line(9.2, 7.5)
    case 2:
      p.addEllipse(in: CGRect(x: 8, y: 3, width: 8, height: 8))
      move(4, 21)
      bend(12, 15, via: 4.5, 15)
      bend(20, 21, via: 19.5, 15)
    default:
      move(11, 21); line(6, 21); bend(3, 18, via: 3, 21)
      line(3, 5); bend(6, 2, via: 3, 2)
      line(15, 2); bend(18, 5, via: 18, 2); line(18, 10)
      move(7, 7); line(14, 7); move(7, 11); line(11, 11)
      move(14, 17); line(22, 17); move(18, 13); line(18, 21)
    }
    return p.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
  }
}
