// Created by Александр Попов. Copyright © 2026 Sesameware.

import SwiftUI

private typealias Strings = L10n.Camera.City.Parking

private struct ParkingMeter: View {
    let free: Int
    let capacity: Int
    let load: ParkingLoad
    let isTotal: Bool

    var body: some View {
        let tint = Color(uiColor: load.color)
        Canvas { context, size in
            let scale = ParkingAvailabilityScale(free: free, capacity: capacity, width: size.width)
            guard scale.segmentCount > 0 else { return }
            let step = size.width / CGFloat(scale.segmentCount)
            let gap = min(4, step * 0.25)
            let width = (size.width + gap) / CGFloat(scale.segmentCount) - gap
            for index in 0..<scale.segmentCount {
                let rect = CGRect(x: CGFloat(index) * (width + gap), y: 0, width: width, height: size.height)
                let path = Path(roundedRect: rect, cornerRadius: min(width / 3, size.height / 2))
                let fraction = scale.fraction(at: index)
                context.fill(path, with: .color(free == 0 ? tint.opacity(0.48) : SYColor.gray.opacity(0.28)))
                if fraction > 0 {
                    var fill = context
                    var portion = rect
                    portion.size.width *= fraction
                    fill.clip(to: Path(portion))
                    fill.fill(path, with: .color(tint))
                }
            }
        }
        .frame(height: isTotal ? (capacity > 20 ? 9 : 6) : 8)
        .flipsForRightToLeftLayoutDirection(true)
        .accessibilityHidden(true)
    }
}
struct ParkingCountRow: View {
    let title: String
    let free: Int
    let capacity: Int
    let area: ParkingDetail.Area?

    var body: some View {
        let isTotal = area == nil
        return HStack(spacing: 8) {
            Text(verbatim: title)
                .font(SYFont.semibold(size: isTotal ? 18 : 17))
                .foregroundStyle(SYColor.semiBlack)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let area {
                ParkingMeter(free: free, capacity: capacity, load: area.load, isTotal: false)
                    .frame(width: 84)
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(verbatim: String(free))
                    .font(SYFont.bold(size: isTotal ? 26 : 20))
                    .foregroundStyle(SYColor.semiBlack)
                Text(verbatim: "/")
                Text(verbatim: String(capacity))
            }
            .font(SYFont.semibold(size: isTotal ? 20 : 17))
            .foregroundStyle(.secondary)
            .fixedSize()
            .frame(minWidth: isTotal ? nil : 68, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isTotal
            ? String(format: Strings.free, free, capacity)
            : String(format: Strings.areaFree, title, free, capacity))
    }
}

struct ParkingSummaryView: View {
    let summary: ParkingSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ParkingCountRow(
                title: summary.free == 0 ? Strings.noFreeSpaces : Strings.freeSpaces,
                free: summary.free,
                capacity: summary.capacity,
                area: nil
            )
            if summary.capacity > 0 {
                ParkingMeter(free: summary.free, capacity: summary.capacity, load: summary.load, isTotal: true)
            }
        }
    }
}
