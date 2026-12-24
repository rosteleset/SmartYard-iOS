// Created by Александр Попов. Copyright © 2026 Sesameware.

import MapKit
import SwiftUI

struct ParkingSnapshot: View {
    private typealias Strings = L10n.Camera.City.Parking

    let store: ParkingStore
    let focus: ParkingFocus?
    let onZoom: (Bool) -> Void

    var body: some View {
        ZStack {
            Color(uiColor: .SmartYard.secondBackgroundColor)
            switch store.state {
            case .loading:
                RoundedRectangle(cornerRadius: 20)
                    .modifier(ParkingShimmer())
            case .failed:
                Label(Strings.loadFailed, systemImage: "exclamationmark.triangle")
                    .padding(16)
            case .unavailable:
                Image(systemName: "parkingsign.square")
                    .font(.system(size: 36))
                    .foregroundStyle(SYColor.gray)
            case let .content(detail, frame):
                ParkingFrameView(
                    detail: detail,
                    image: frame.image,
                    focus: focus,
                    onZoom: onZoom
                )
                .onDisappear { onZoom(false) }
                .aspectRatio(detail.frameSize.width / detail.frameSize.height, contentMode: .fit)
            }
        }
        .font(SYFont.regular(size: 16))
        .foregroundStyle(SYColor.semiBlack)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct CameraActionsView: View {
    let camera: CityCameraObject
    let showsParking: Bool
    let requestRecord: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            if showsParking, let position = camera.destination {
                ParkingRouteButton(position: position, name: camera.name)
                    .padding(.top, 6)
            }
            Button(L10n.Camera.City.requestRecordButton, action: requestRecord)
                .buttonStyle(SYOutlineButtonStyle(font: SYFont.semibold(size: 17), height: 48))
        }
    }
}

private struct ParkingRouteButton: View {
    private typealias Strings = L10n.Camera.City.Parking

    let position: CLLocationCoordinate2D
    let name: String
    @Environment(\.openURL)
    private var openURL
    @State private var choosingRoute = false

    var body: some View {
        Button { choosingRoute = true } label: {
            Label(Strings.route, systemImage: "location.fill")
        }
        .buttonStyle(SYPrimaryButtonStyle(height: 52))
        .confirmationDialog(Strings.route, isPresented: $choosingRoute) {
            Button(Strings.appleMaps) {
                let item = MKMapItem(placemark: MKPlacemark(coordinate: position))
                item.name = name
                item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
            }
            let point = "\(position.latitude),\(position.longitude)"
            if let url = URL(string: "https://yandex.ru/maps/?rtext=~\(point)&rtt=auto") {
                Button(Strings.yandexMaps) { openURL(url) }
            }
            if let url = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(point)&travelmode=driving") {
                Button(Strings.googleMaps) { openURL(url) }
            }
        }
    }
}

private struct ParkingShimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion
    @Environment(\.colorScheme)
    private var colorScheme
    @State private var start = Date()

    func body(content: Content) -> some View {
        content
            .foregroundStyle(Color(uiColor: .SmartYard.backgroundColor))
            .overlay {
                if !reduceMotion {
                    TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                        let phase = context.date.timeIntervalSince(start).truncatingRemainder(dividingBy: 1.25) / 1.25
                        Canvas { graphics, size in
                            // Equal distances in points keep the sweep diagonal even on a thin bar.
                            let span = (size.width + size.height) / 2
                            let radius = span * 0.32
                            let center = phase * (span + 2 * radius) - radius
                            let light = Color.white.opacity(colorScheme == .dark ? 0.16 : 0.95)
                            graphics.fill(
                                Path(CGRect(origin: .zero, size: size)),
                                with: .linearGradient(
                                    Gradient(colors: [.clear, light, .clear]),
                                    startPoint: CGPoint(x: center - radius, y: center - radius),
                                    endPoint: CGPoint(x: center + radius, y: center + radius)
                                )
                            )
                        }
                    }
                    .mask(content)
                }
            }
            .accessibilityHidden(true)
    }
}

private struct ParkingSummarySkeleton: View {
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                RoundedRectangle(cornerRadius: 6)
                    .frame(width: 132, height: 18)
                Spacer()
                RoundedRectangle(cornerRadius: 7)
                    .frame(width: 68, height: 22)
            }
            .frame(height: 32)
            RoundedRectangle(cornerRadius: 4)
                .frame(height: 9)
        }
        .modifier(ParkingShimmer())
    }
}

struct ParkingPanel: View {
    let camera: CityCameraObject
    let store: ParkingStore
    let selectArea: (ParkingDetail.Area) -> Void

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    private var showsZones: Bool {
        guard case let .content(detail, _) = store.state else { return false }
        return detail.areas.count > 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch store.state {
            case let .content(detail, _):
                ParkingSummaryView(summary: detail.summary)
                if store.refreshFailed {
                    Label(L10n.Camera.City.Parking.loadFailed, systemImage: "exclamationmark.triangle")
                        .font(SYFont.regular(size: 16))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 20)
                }
                if showsZones {
                    ParkingZonesView(areas: detail.areas, selectArea: selectArea)
                        .padding(.top, 10)
                        .transition(.opacity)
                }
            case .unavailable:
                Text(verbatim: L10n.Camera.City.Parking.unavailable)
            case .loading:
                ParkingSummarySkeleton()
            case .failed:
                if let summary = camera.parking { ParkingSummaryView(summary: summary) }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: showsZones)
        .font(SYFont.regular(size: 17))
        .foregroundStyle(SYColor.semiBlack)
    }
}
