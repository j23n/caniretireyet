import SwiftUI

extension EnvironmentValues {
    /// How much of a page's foot the new design's frame covers with its
    /// floating bars; 0 without any. The frame sets it around a
    /// `NavigationStack`, whose pages don't take over the safe area it gets
    /// from outside, so each page clears the bars itself (`clearsBars()`).
    @Entry var coveredHeight: CGFloat = 0
    /// Whether each page floats the bar of the change being tried itself
    /// (`clearsBars()`), as in the sidebar's detail: what's laid over a
    /// `NavigationStack` there shows on its first page only.
    @Entry var pagesFloatTrialBar = false
}

extension View {
    /// Lets the page scroll clear of the frame's floating bars. For the first
    /// page of a `NavigationStack` and each one pushed on it; sheets have no
    /// bars. On the Mac and iPad it also floats the trial's bar on the page.
    func clearsBars() -> some View { modifier(ClearsBars()) }

    /// Floats `bars` over the foot of what's in the view, whose pages scroll
    /// clear of them, with `padding` under them.
    func floatingBars(padding: CGFloat = 0, @ViewBuilder _ bars: () -> some View) -> some View {
        modifier(FloatingBars(padding: padding, bars: bars()))
    }
}

private struct ClearsBars: ViewModifier {
    @Environment(\.pagesFloatTrialBar) private var floatsTrialBar

    func body(content: Content) -> some View {
        if floatsTrialBar {
            content
                .modifier(CoveredPadding())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .floatingBars(padding: Metrics.m) { TrialBar() }
                // The Mac's own body text is smaller (`Font.app`), and a font
                // set around the stack doesn't reach its pushed pages either.
                .font(.app(.body))
        } else {
            content.modifier(CoveredPadding())
        }
    }
}

private struct CoveredPadding: ViewModifier {
    @Environment(\.coveredHeight) private var height

    func body(content: Content) -> some View {
        content.safeAreaPadding(.bottom, height)
    }
}

private struct FloatingBars<Bars: View>: ViewModifier {
    let padding: CGFloat
    let bars: Bars

    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .environment(\.coveredHeight, height == 0 ? 0 : height + padding + Metrics.s)
            .overlay(alignment: .bottom) {
                VStack(spacing: Metrics.s) { bars }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                    .padding(.horizontal, Metrics.l)
                    .padding(.bottom, padding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    // The keyboard covers the bars instead of lifting them.
                    .ignoresSafeArea(.keyboard, edges: .bottom)
            }
    }
}
