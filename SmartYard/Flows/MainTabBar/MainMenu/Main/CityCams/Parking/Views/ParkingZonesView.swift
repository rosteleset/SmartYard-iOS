// Created by Александр Попов. Copyright © 2026 Sesameware.

import SwiftUI

private typealias Strings = L10n.Camera.City.Parking

private struct ParkingAreaButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(SYColor.blue.opacity(configuration.isPressed ? 0.09 : 0))
                    .allowsHitTesting(false)
                    .animation(configuration.isPressed ? nil : .easeOut(duration: 0.18), value: configuration.isPressed)
            }
    }
}

private struct ParkingZoneGrid: View {
    let areas: [ParkingDetail.Area]
    let columns: Int
    let selectArea: (ParkingDetail.Area) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
            ForEach(areas.indices, id: \.self) { index in
                let area = areas[index]
                Button { selectArea(area) } label: {
                    tile(area).contentShape(SwiftUI.Rectangle())
                }
                .buttonStyle(ParkingAreaButtonStyle(cornerRadius: 10))
                .accessibilityIdentifier("parking.area.\(index)")
            }
        }
    }

    private func tile(_ area: ParkingDetail.Area) -> some View {
        HStack(spacing: 8) {
            Circle().fill(Color(uiColor: area.load.color)).frame(width: 8, height: 8)
            Text(verbatim: area.name)
                .font(SYFont.bold(size: 16))
            Text(verbatim: "\(area.freeSpaces.count) / \(area.capacity)")
                .font(SYFont.semibold(size: 16))
        }
        .lineLimit(1)
        .foregroundStyle(SYColor.semiBlack)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(Color(uiColor: .SmartYard.backgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: Strings.areaFree, area.name, area.freeSpaces.count, area.capacity))
    }
}

/// Reveal the rows from the top without compressing the content during animation.
private struct ParkingReveal: Layout {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let rows = subviews.first else { return .zero }
        let size = rows.sizeThatFits(.init(width: proposal.width, height: nil))
        return CGSize(width: size.width, height: size.height * progress)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: .init(width: bounds.width, height: nil))
    }
}

struct ParkingZonesView: View {
    let areas: [ParkingDetail.Area]
    let selectArea: (ParkingDetail.Area) -> Void

    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    private var layout: ParkingZoneLayout { ParkingZoneLayout(areas: areas) }

    var body: some View {
        if layout.isCollapsible {
            VStack(spacing: 0) {
                disclosure
                ParkingReveal(progress: expanded ? 1 : 0) {
                    zones.padding(.top, 8)
                }
                .clipped()
                .accessibilityHidden(!expanded)
                .allowsHitTesting(expanded)
                .accessibilityIdentifier("parking.clip")
            }
        } else {
            zones
        }
    }

    private var disclosure: some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
                expanded.toggle()
            }
        } label: {
            HStack {
                Text(verbatim: String(format: Strings.areas, areas.count))
                    .font(SYFont.semibold(size: 17))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .semibold))
                    .rotationEffect(.degrees(expanded ? 90 : 0))
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(Color(uiColor: .SmartYard.backgroundColor), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(SwiftUI.Rectangle())
        }
        .buttonStyle(ParkingAreaButtonStyle(cornerRadius: 12))
        .accessibilityIdentifier("parking.expand")
        .accessibilityValue(Text(expanded ? "−" : "+"))
    }

    @ViewBuilder private var zones: some View {
        if let columns = layout.columns {
            ParkingZoneGrid(areas: areas, columns: columns, selectArea: selectArea)
        } else {
            VStack(spacing: 0) {
                ForEach(areas.indices, id: \.self) { index in
                    let area = areas[index]
                    Button { selectArea(area) } label: {
                        ParkingCountRow(title: area.name, free: area.freeSpaces.count, capacity: area.capacity, area: area)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .contentShape(SwiftUI.Rectangle())
                    }
                    .buttonStyle(ParkingAreaButtonStyle())
                    .accessibilityIdentifier("parking.area.\(index)")
                    .overlay(alignment: .bottom) {
                        if index < areas.count - 1 {
                            Divider().padding(.horizontal, 12).allowsHitTesting(false)
                        }
                    }
                }
            }
            .background(Color(uiColor: .SmartYard.backgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
}
