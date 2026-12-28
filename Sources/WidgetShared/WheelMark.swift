import SwiftUI

/// Audeal's mark for the menu bar and the widgets: the icon's wheel with Play in its open middle, 18 points square.
public enum WheelMark {
    /// The wheel's circles are on whole points around one centre: off them, one this small comes out lopsided.
    public static let path: Path = circle(16).subtracting(circle(8)).union(play)

    private static func circle(_ width: Double) -> Path {
        Path(ellipseIn: CGRect(x: 9 - width / 2, y: 9 - width / 2, width: width, height: width))
    }

    /// In the middle by its weight, not its edges: a triangle centred by those looks pushed to the left.
    private static var play: Path {
        var path = Path()
        path.addLines([CGPoint(x: 7.8, y: 6.9), CGPoint(x: 11.4, y: 9), CGPoint(x: 7.8, y: 11.1)])
        path.closeSubpath()
        return path
    }
}
