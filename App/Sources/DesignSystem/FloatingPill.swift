import SwiftUI

/// One line that floats over the bottom of a page (UI.md, "Floating
/// lines"): what just happened, and for something that can be taken back,
/// *Undo*.
struct FloatingPill: View {
    let text: AmountSentence
    /// Whether ``text`` has the person's data in it.
    var isPersonal = false
    /// Takes it back; a check is in front without one.
    var undo: (() -> Void)?

    var body: some View {
        HStack(spacing: Metrics.s) {
            if undo == nil {
                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.good)
                    .accessibilityHidden(true)
            }
            AmountSentenceText(text)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .truncationMode(.middle)
                .privacySensitiveInFeedback(isPersonal)
            if let undo {
                Button("Undo", action: undo)
                    .buttonStyle(.plain)
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: Metrics.touchTarget)
                    .contentShape(Rectangle())
                    .keyboardShortcut("z", modifiers: .command)
            }
        }
        .font(.app(.subheadline).weight(.medium))
        .padding(.horizontal, Metrics.l)
        .frame(minHeight: Metrics.touchTarget)
        .background(.regularMaterial, in: Capsule())
        .overlay { Capsule().strokeBorder(Palette.border) }
        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        .padding(.horizontal, Metrics.l)
        .padding(.bottom, Metrics.m)
    }
}

extension View {
    /// Floats `text` over the bottom of the view for three seconds each time
    /// `count` goes up.
    func passingNotice(_ text: String, count: Int) -> some View {
        modifier(PassingNotice(text: text, count: count))
    }
}

private struct PassingNotice: ViewModifier {
    let text: String
    let count: Int

    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if isShown {
                    FloatingPill(text: AmountSentence(text))
                        .allowsHitTesting(false)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.default, value: isShown)
            .task(id: count) {
                guard count > 0 else { return }
                isShown = true
                AccessibilityNotification.Announcement(text).post()
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled { isShown = false }
            }
    }
}

#Preview("Floating lines") {
    VStack {
        FloatingPill(text: "Prices updated")
        FloatingPill(text: "Corner Market went to Groceries") {}
    }
    .padding()
}
