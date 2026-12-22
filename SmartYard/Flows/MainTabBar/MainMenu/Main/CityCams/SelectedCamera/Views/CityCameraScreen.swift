// Created by Александр Попов. Copyright © 2026 Sesameware.

import Kingfisher
import SwiftUI

struct CameraPlayerView: UIViewRepresentable {
    let container: UIView

    func makeUIView(context: Context) -> UIView {
        container.clipsToBounds = true
        container.layer.cornerRadius = 20
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

private struct CameraIncidentsView: View {
    let store: CityCameraStore

    var body: some View {
        if !store.incidents.isEmpty {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "\(L10n.Camera.City.incidentsTitle) (\(store.incidents.count))")
                    .font(SYFont.semibold(size: 20))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.vertical, 12)
                ForEach(store.incidents, id: \.id) { video in
                    Button { store.openIncident(video) } label: {
                        HStack(alignment: .top, spacing: 16) {
                            KFImage(URL(string: video.thumbnailsDefault))
                                .resizable()
                                .scaledToFit()
                                .frame(width: 142, height: 80)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            Text(verbatim: video.title)
                                .font(SYFont.regular(size: 14))
                                .padding(.top, 6)
                                .padding(.trailing, 24)
                        }
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(SwiftUI.Rectangle())
                        .overlay(alignment: .top) {
                            if video.id != store.incidents.first?.id {
                                SYColor.gray.opacity(0.1).frame(height: 1).padding(.horizontal, 8)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .foregroundStyle(SYColor.semiBlack)
            .padding(.horizontal, 16)
        }
    }
}

struct CityCameraScreen: View {
    let store: CityCameraStore
    let player: CameraPlayerView
    let preparePreview: () -> Void
    let onLiveChanged: (Bool) -> Void

    @State private var focus: ParkingFocus?
    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { geometry in
                content(bottomInset: geometry.safeAreaInsets.bottom)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .background(SYColor.secondBackground)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24))
                    .ignoresSafeArea(edges: .bottom)
            }
        }
        .background {
            Image("MainBackground")
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()
        }
    }

    private var header: some View {
        let title = store.camera.title
        return VStack(alignment: .leading, spacing: 0) {
            Button(action: store.goBack) {
                HStack(spacing: 8) {
                    Image("BackArrowIcon").renderingMode(.template)
                    Text(verbatim: L10n.Camera.City.mapTitle).font(.system(size: 17))
                }
                .frame(minHeight: 44)
                .contentShape(SwiftUI.Rectangle())
            }
            .buttonStyle(.plain)
            Text(verbatim: title.name)
                .font(SYFont.bold(size: 32))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .allowsTightening(true)
                .padding(.top, SYScreenHeaderLayout.titleTopSpacing)
            Text(verbatim: title.address)
                .font(SYFont.regular(size: 14))
                .lineLimit(1)
                .frame(minHeight: 24)
                .padding(.top, 4)
                .padding(.bottom, 21)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private func content(bottomInset: CGFloat) -> some View {
        if let parking = store.parking {
            parkingContent(parking, bottomInset: bottomInset)
        } else {
            ordinaryContent(bottomInset: bottomInset)
        }
    }

    private func parkingContent(_ parking: ParkingStore, bottomInset: CGFloat) -> some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: 0) {
                    ParkingMediaView(
                        store: parking,
                        player: player,
                        focus: focus,
                        preparePreview: preparePreview,
                        onLiveChanged: onLiveChanged
                    )
                    .padding(.top, 16)
                    .id("media")
                    ParkingPanel(camera: store.camera, store: parking) { area in
                        focus = ParkingFocus(area: area)
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                            scroll.scrollTo("media", anchor: .top)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    actions
                        .padding(.top, 12)
                        .padding(.bottom, 16)
                    CameraIncidentsView(store: store)
                }
                .padding(.bottom, bottomInset)
            }
            .refreshable { await store.refreshContent() }
        }
    }

    private func ordinaryContent(bottomInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            player
                .aspectRatio(16 / 9, contentMode: .fit)
                .padding([.horizontal, .top], 16)
            actions.padding(.top, 24)
            if !store.incidents.isEmpty {
                ScrollView {
                    CameraIncidentsView(store: store)
                        .padding(.bottom, bottomInset)
                }
                .refreshable { await store.refreshContent() }
                .overlay(alignment: .top) {
                    LinearGradient(colors: [SYColor.secondBackground, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 17)
                        .allowsHitTesting(false)
                }
                .padding(.top, 12)
            }
        }
    }

    private var actions: some View {
        CameraActionsView(camera: store.camera, showsParking: store.parking != nil, requestRecord: store.requestRecord)
            .padding(.horizontal, 16)
    }
}
