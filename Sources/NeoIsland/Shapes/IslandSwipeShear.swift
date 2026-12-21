import SwiftUI

/// Stretch the lower edge sideways while leaving the entire top edge fixed.
/// Interpolate displacement in points so opening does not amplify the shear.
struct IslandSwipeShear: GeometryEffect {
    var bottomShift: CGFloat

    var animatableData: CGFloat {
        get { bottomShift }
        set { bottomShift = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let shear = size.height > 0 ? bottomShift / size.height : 0
        return ProjectionTransform(CGAffineTransform(a: 1, b: 0, c: shear, d: 1, tx: 0, ty: 0))
    }
}
