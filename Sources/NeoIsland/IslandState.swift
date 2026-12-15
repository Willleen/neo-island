import Observation

@MainActor
@Observable
final class IslandState {
    var isExpanded = false
    var isHovered = false
    var title = "Neo Island"
    var subtitle = "Ready to build"

    func toggleExpanded() {
        isExpanded.toggle()
    }
}
