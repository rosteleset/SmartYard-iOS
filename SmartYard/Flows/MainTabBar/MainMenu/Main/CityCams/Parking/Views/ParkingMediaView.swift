// Created by Александр Попов. Copyright © 2026 Sesameware.

import SwiftUI

private enum CameraPage: Hashable {
    case snapshot, live
}

private struct CameraTabsView: View {
    private typealias Strings = L10n.Camera.City.Parking

    let progress: CGFloat
    let select: (CameraPage) -> Void

    @Environment(\.layoutDirection)
    private var layoutDirection

    var body: some View {
        HStack(spacing: 0) {
            tab(.snapshot, title: Strings.parking, symbol: "square.3.layers.3d")
            tab(.live, title: Strings.live, symbol: "dot.radiowaves.left.and.right")
        }
        .overlay(alignment: .bottom) {
            SYColor.gray.opacity(0.3).frame(height: 1)
            GeometryReader { geometry in
                let width = geometry.size.width / 2
                Capsule()
                    .fill(SYColor.blue)
                    .frame(width: width)
                    .offset(x: width * progress * (layoutDirection == .rightToLeft ? -1 : 1))
            }
            .frame(height: 3)
        }
    }

    private func tab(_ page: CameraPage, title: String, symbol: String) -> some View {
        let selected = (progress > 0.5) == (page == .live)
        return Button { select(page) } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .imageScale(.small)
                Text(verbatim: title)
                    .font(SYFont.semibold(size: 16))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(selected ? SYColor.blue : SYColor.gray)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(SwiftUI.Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(page == .live ? "parking.tab.live" : "parking.tab.snapshot")
    }
}

struct ParkingMediaView: View {
    let store: ParkingStore
    let player: CameraPlayerView
    let focus: ParkingFocus?
    let preparePreview: () -> Void
    let onLiveChanged: (Bool) -> Void

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion
    @Environment(\.layoutDirection)
    private var layoutDirection
    @State private var page: CameraPage? = .snapshot
    @State private var progress: CGFloat = 0
    @State private var isLive = false
    @State private var isZoomed = false

    var body: some View {
        VStack(spacing: 4) {
            Color.clear
                .aspectRatio(16 / 9, contentMode: .fit)
                .padding(.horizontal, 16)
                .overlay { pager }
            CameraTabsView(progress: progress, select: select)
                .padding(.horizontal, 16)
        }
        .onChange(of: focus?.id) { select(.snapshot) }
    }

    private var pager: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ParkingSnapshot(store: store, focus: focus) { zoomed in
                    isZoomed = zoomed
                }
                .padding(.horizontal, 16)
                .containerRelativeFrame(.horizontal)
                .id(CameraPage.snapshot)
                .onGeometryChange(for: CGFloat.self) { geometry in
                    let frame = geometry.frame(in: .scrollView(axis: .horizontal))
                    let offset = layoutDirection == .rightToLeft ? frame.minX : -frame.minX
                    return frame.width > 0 ? min(1, max(0, offset / frame.width)) : 0
                } action: { updateProgress($0) }
                player
                    .padding(.horizontal, 16)
                    .containerRelativeFrame(.horizontal)
                    .id(CameraPage.live)
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
        .scrollDisabled(isZoomed && !isLive)
        .accessibilityIdentifier("parking.pages")
    }

    private func select(_ target: CameraPage) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { page = target }
    }

    // Only switch playback once a page settles. A cancelled drag keeps the current stream.
    private func updateProgress(_ value: CGFloat) {
        if progress == 0 && value > 0 { preparePreview() }
        progress = value
        guard value < 0.001 || value > 0.999 else { return }
        let live = value > 0.5
        guard isLive != live else { return }
        isLive = live
        onLiveChanged(live)
    }
}
