// Ported from open-island (https://github.com/Willleen/open-island),
// Sources/OpenIslandApp/Views/IslandActivityViews.swift (CalendarTile,
// IslandTileBackground; localized strings inlined in English, dates use
// the current locale) — GPL-3.0, see LICENSE.

import SwiftUI

struct IslandTileBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.white.opacity(0.06))
    }
}

/// Next event on the widgets page; a "+N" menu lists the later ones.
struct CalendarTile: View {
    var controller: CalendarActivityController

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let event = controller.soonEvent(at: controller.lastRefresh) ?? controller.upcoming.first {
                HStack(spacing: 5) {
                    Circle()
                        .fill(IslandActivityPalette.calendar)
                        .frame(width: 6, height: 6)
                    Text(timeRange(event))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if controller.upcoming.count > 1 {
                        Menu("+\(controller.upcoming.count - 1)") {
                            ForEach(controller.upcoming.filter { $0.id != event.id }) { other in
                                Button(timeRange(other) + " · " + other.title) { controller.open(other) }
                            }
                        }
                        .fixedSize()
                    }
                }
                Button(event.meetingURL == nil ? "Open Calendar" : "Join meeting") {
                    controller.open(event)
                }
                .buttonStyle(.link)
                .font(.caption)
                Spacer(minLength: 0)
                Text(event.title.isEmpty ? "Untitled event" : event.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(IslandTileBackground())
    }

    private func timeRange(_ event: CalendarEventSummary) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = Calendar.current.isDateInToday(event.start) ? .none : .short
        formatter.timeStyle = .short
        let end = DateFormatter()
        end.dateStyle = .none
        end.timeStyle = .short
        return "\(formatter.string(from: event.start)) – \(end.string(from: event.end))"
    }
}
