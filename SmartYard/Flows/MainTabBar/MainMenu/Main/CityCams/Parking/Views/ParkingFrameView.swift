// Created by Александр Попов. Copyright © 2026 Sesameware.

import SwiftUI

final class ParkingFrameContainer: UIView, UIScrollViewDelegate {
    var onZoom: ((Bool) -> Void)?
    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let overlay = ParkingOverlay()
    private var viewport = CGSize.zero

    init() {
        super.init(frame: .zero)
        setupUI()
        setupConstraints()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    private func setupUI() {
        scrollView.delegate = self
        scrollView.maximumZoomScale = 5
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.bounces = false
        scrollView.bouncesZoom = false
        overlay.isUserInteractionEnabled = false
        overlay.backgroundColor = .clear
        let tap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        tap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(tap)
    }

    private func setupConstraints() {
        pinSubview(scrollView)
        scrollView.addSubview(imageView)
        pinSubview(overlay)
    }

    func configure(detail: ParkingDetail, image: UIImage) {
        guard imageView.image !== image || overlay.detail != detail else { return }
        if detail.frameSize != overlay.detail?.frameSize {
            scrollView.setZoomScale(1, animated: false)
        }
        imageView.image = image
        overlay.detail = detail
        updateOverlay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard viewport != bounds.size, !bounds.isEmpty else { return }
        viewport = bounds.size
        scrollView.setZoomScale(1, animated: false)
        imageView.frame = CGRect(origin: .zero, size: viewport)
        scrollView.contentSize = viewport
        updateOverlay()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { updateOverlay() }
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        onZoom?(scrollView.zoomScale > scrollView.minimumZoomScale)
        updateOverlay()
    }

    private func updateOverlay() {
        overlay.imageRect = imageView.convert(imageView.bounds, to: overlay)
        overlay.setNeedsDisplay()
    }

    func focus(_ area: ParkingDetail.Area) {
        guard let detail = overlay.detail,
              let target = ParkingDetail.Area.focusRect(points: area.points, frame: detail.frameSize, viewport: viewport) else { return }
        scrollView.zoom(to: target, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    @objc private func toggleZoom(_ tap: UITapGestureRecognizer) {
        guard scrollView.zoomScale == 1 else {
            scrollView.setZoomScale(1, animated: true)
            return
        }
        let point = tap.location(in: imageView)
        let size = CGSize(width: viewport.width / 2.5, height: viewport.height / 2.5)
        let origin = CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2)
        scrollView.zoom(to: CGRect(origin: origin, size: size), animated: true)
    }
}

// Project into the visible viewport so lines and labels stay legible at every zoom.
private final class ParkingOverlay: UIView {
    private struct AreaLabel {
        let name: String
        let start: CGPoint
        let box: CGRect
    }

    var detail: ParkingDetail?
    var imageRect = CGRect.zero

    override func draw(_ rect: CGRect) {
        guard let detail, !imageRect.isEmpty else { return }

        func project(_ point: ParkingDetail.Point) -> CGPoint {
            CGPoint(
                x: imageRect.minX + point.x * imageRect.width / detail.frameSize.width,
                y: imageRect.minY + point.y * imageRect.height / detail.frameSize.height
            )
        }

        func outline(_ points: [ParkingDetail.Point], color: UIColor, fill: Bool) {
            guard points.count >= 4, let first = points.first else { return }
            let path = UIBezierPath()
            path.move(to: project(first))
            for point in points.dropFirst() { path.addLine(to: project(point)) }
            path.close()
            if fill {
                color.withAlphaComponent(0.35).setFill()
                path.fill()
            }
            color.setStroke()
            path.lineWidth = 1.5
            path.stroke()
        }

        for area in detail.areas {
            for space in area.freeSpaces { outline(space, color: ParkingLoad.light.color, fill: true) }
            outline(area.points, color: .white, fill: false)
        }
        let labels = detail.areas.compactMap { area -> AreaLabel? in
            guard let corner = area.points.min(by: { $0.x + $0.y < $1.x + $1.y }) else { return nil }
            let box = area.points.reduce(CGRect.null) { $0.union(CGRect(origin: project($1), size: .zero)) }
            return AreaLabel(name: area.name, start: project(corner), box: box)
        }
        let suffixes = Dictionary(grouping: labels) { $0.name.split(separator: " ").last }
        for label in labels {
            var start = label.start
            let gap = CGRect(x: start.x + 1, y: start.y - 24, width: min(94, label.box.width), height: 23)
            if start.y >= 0 && (start.y < 24 || labels.contains(where: { $0.box.intersects(gap) })) {
                start.y += 24
            }
            let width = (label.name as NSString).size(withAttributes: [.font: UIFont.boldSystemFont(ofSize: 13)]).width
            if width + 10 > label.box.width, let suffix = label.name.split(separator: " ").last,
               Int(suffix) != nil, suffixes[suffix]?.count == 1 {
                drawName(String(suffix), at: start)
            } else {
                drawName(label.name, at: start)
            }
        }
    }

    private func drawName(_ name: String, at point: CGPoint) {
        guard !name.isEmpty else { return }
        let text = NSAttributedString(string: name, attributes: [
            .font: UIFont.boldSystemFont(ofSize: 13),
            .foregroundColor: UIColor.white
        ])
        let size = text.size()
        let box = CGRect(
            x: point.x - 4,
            y: point.y - size.height - 8,
            width: max(22, size.width + 10),
            height: size.height + 6
        )
        guard box.intersects(bounds) else { return }
        UIColor.black.withAlphaComponent(0.7).setFill()
        UIBezierPath(roundedRect: box, cornerRadius: 6).fill()
        text.draw(at: CGPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2))
    }
}

/// Selecting the same zone again should refocus it after a manual pan.
struct ParkingFocus: Identifiable {
    let id = UUID()
    let area: ParkingDetail.Area
}

struct ParkingFrameView: UIViewRepresentable {
    let detail: ParkingDetail
    let image: UIImage
    let focus: ParkingFocus?
    let onZoom: (Bool) -> Void

    final class Coordinator {
        var lastFocus: ParkingFocus.ID?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ParkingFrameContainer {
        let view = ParkingFrameContainer()
        view.onZoom = onZoom
        return view
    }

    static func dismantleUIView(_ uiView: ParkingFrameContainer, coordinator: Coordinator) {
        uiView.onZoom = nil
    }

    func updateUIView(_ view: ParkingFrameContainer, context: Context) {
        view.configure(detail: detail, image: image)
        guard let focus, context.coordinator.lastFocus != focus.id else { return }
        context.coordinator.lastFocus = focus.id
        view.focus(focus.area)
    }
}
