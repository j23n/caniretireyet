import SwiftUI

// The app icon's dusk, drawn with shapes: behind the last Monday on the
// widgets and on Today's answer.

/// The app icon's sky behind the last Monday: a dusk gradient, the sun setting
/// behind a rising chart drawn as the horizon. The horizon and the sun take
/// the bottom of the view in proportion, as on the icon; with
/// `horizonHeight` they keep to that band at the bottom however tall the
/// view grows, so larger type above them never runs into them.
struct DuskBackground: View {
    var horizonHeight: CGFloat?

    /// A band of `horizonHeight` holds the horizon and the sun as the
    /// bottom of a view this much taller would.
    private static let horizonShare: CGFloat = 0.36

    // The app icon's dusk (App/Design/AppIcon): the same in light and dark.
    private static let duskSky = Color(red: 15 / 255, green: 42 / 255, blue: 85 / 255)
    private static let duskBlue = Color(red: 42 / 255, green: 99 / 255, blue: 184 / 255)
    private static let duskGlow = Color(red: 241 / 255, green: 183 / 255, blue: 92 / 255)
    /// The sun's light: Today's year of the last Monday is in it.
    static let sunLight = Color(red: 1, green: 224 / 255, blue: 138 / 255)
    private static let sunDeep = Color(red: 237 / 255, green: 161 / 255, blue: 0)
    static let horizon = Color(red: 11 / 255, green: 29 / 255, blue: 58 / 255)
    static let horizonLine = Color(red: 158 / 255, green: 197 / 255, blue: 244 / 255)

    /// The sky from top to bottom.
    static var sky: LinearGradient {
        LinearGradient(stops: [
            .init(color: duskSky, location: 0),
            .init(color: duskBlue, location: 0.62),
            .init(color: duskGlow, location: 0.92),
        ], startPoint: .top, endPoint: .bottom)
    }

    /// The sun, for a circle `size` across.
    static func sun(_ size: CGFloat) -> RadialGradient {
        RadialGradient(colors: [sunLight, sunDeep], center: UnitPoint(x: 0.5, y: 0.45), startRadius: 0,
                       endRadius: size * 0.6)
    }

    var body: some View {
        ZStack {
            Self.sky
            horizon
                .frame(height: horizonHeight.map { $0 / Self.horizonShare })
                // From zero up: a view lower than the horizon's height cuts
                // its empty top off instead of growing over what's beside it.
                .frame(minHeight: 0, maxHeight: .infinity, alignment: .bottom)
        }
    }

    /// The sun behind the horizon, for a view of the height it's given.
    private var horizon: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let sun = size.height * 0.33
            ZStack {
                Circle()
                    .fill(Self.sun(sun))
                    .frame(width: sun, height: sun)
                    .position(x: size.width * 0.456, y: size.height * 0.892)
                HorizonShape(closesArea: true)
                    .fill(Self.horizon)
                HorizonShape(closesArea: false)
                    .stroke(Self.horizonLine, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

/// The icon's rising chart along the bottom of a widget.
struct HorizonShape: Shape {
    var closesArea: Bool

    /// The chart's corners, as fractions of the widget's width and height.
    static let corners: [(x: CGFloat, y: CGFloat)] = [
        (0, 0.924), (0.146, 0.891), (0.264, 0.909), (0.41, 0.841),
        (0.532, 0.87), (0.684, 0.787), (0.811, 0.811), (1, 0.709),
    ]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let points = Self.corners.map { CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height) }
        guard let first = points.first, let last = points.last else { return path }
        path.move(to: first)
        for point in points.dropFirst() {
            path.addLine(to: point)
        }
        if closesArea {
            path.addLine(to: CGPoint(x: last.x, y: rect.maxY))
            path.addLine(to: CGPoint(x: first.x, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}
