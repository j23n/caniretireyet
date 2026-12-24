import SwiftUI

/// A page of the new design: one column, or two that scroll on their own
/// once the window has room for both (the Mac, and iPad with a sidebar).
///
///     CalmPage { isSplit in
///         blocks
///         if !isSplit { budget }
///     } side: {
///         budget
///     }
struct CalmPage<Main: View, Side: View>: View {
    /// Whether there's something for a second column.
    var hasSide = true
    /// The largest width without a second column.
    var widthAlone = Metrics.readableWidth
    /// The first column, told whether the second one shows. Without it the
    /// first holds the whole page.
    @ViewBuilder let main: (_ isSplit: Bool) -> Main
    @ViewBuilder let side: () -> Side

    @Environment(\.pageLayout) private var layout
    @State private var width: CGFloat = 0

    var body: some View {
        let isSplit = hasSide && layout.hasRoomForTwo(width)
        HStack(spacing: 0) {
            ScrollView {
                CalmColumn { main(isSplit) }
                    .frame(maxWidth: isSplit ? Metrics.readableWidth : widthAlone, alignment: .leading)
                    .frame(maxWidth: .infinity)
            }
            if isSplit {
                ScrollView {
                    CalmColumn { side() }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: min(max(width * 0.4, 340), 440))
            }
        }
        .frame(maxWidth: isSplit ? 1_240 : .infinity)
        .frame(maxWidth: .infinity)
        .measuringWidth($width)
        .background(Palette.page)
    }
}

/// A page of the new design in one column, told whether it's wide enough
/// for things side by side.
struct CalmWidePage<Content: View>: View {
    @ViewBuilder let content: (_ isWide: Bool) -> Content

    @Environment(\.pageLayout) private var layout
    @State private var width: CGFloat = 0

    var body: some View {
        let isWide = layout.hasRoomForTwo(width)
        ScrollView {
            CalmColumn { content(isWide) }
                .frame(maxWidth: isWide ? Metrics.wideReadableWidth : Metrics.readableWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
        .measuringWidth($width)
        .background(Palette.page)
    }
}

/// What a page's column holds, from the top down, with the page's margins.
private struct CalmColumn<Content: View>: View {
    @ViewBuilder let content: Content

    @Environment(\.pageLayout) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.l) { content }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
    }
}

private extension PageLayout {
    /// Whether a page `width` wide has room for two columns.
    func hasRoomForTwo(_ width: CGFloat) -> Bool { isWide && width >= 820 }
}
