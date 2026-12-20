import SwiftUI

/// Placeholder content of the opened island. Starts below the notch-height
/// header and keeps clear of the concave top shoulders.
struct IslandOpenedContent: View {
    var state: IslandState
    var width: CGFloat
    var height: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(state.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(V6Palette.paper)
            Text(state.subtitle)
                .font(.system(size: 12.5))
                .foregroundStyle(V6Palette.paper.opacity(0.6))
            Spacer(minLength: 0)
        }
        .padding(.top, state.screenLayout.closedHeight + 10)
        .padding(.horizontal, IslandPageLayout.sideInset)
        .frame(width: width, height: height, alignment: .topLeading)
    }
}
