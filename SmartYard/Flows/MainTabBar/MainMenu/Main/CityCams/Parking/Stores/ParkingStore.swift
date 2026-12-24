// Created by Александр Попов. Copyright © 2026 Sesameware.

import Observation
import RxSwift
import UIKit

/// Keep individual spaces legible. Denser lots use proportional segments across the same width.
struct ParkingAvailabilityScale {
    let segmentCount: Int
    private let filled: CGFloat

    init(summary: ParkingSummary, width: CGFloat) {
        self.init(free: summary.free, capacity: summary.capacity, width: width)
    }

    init(free: Int, capacity: Int, width: CGFloat) {
        guard width.isFinite, width > 0, capacity > 0 else {
            segmentCount = 0
            filled = 0
            return
        }
        let limit = max(1, Int(width / 5))
        segmentCount = min(capacity, limit)
        filled = segmentCount == capacity
            ? CGFloat(free)
            : CGFloat(free) / CGFloat(capacity) * CGFloat(segmentCount)
    }

    func fraction(at index: Int) -> CGFloat {
        min(1, max(0, filled - CGFloat(index)))
    }
}

struct ParkingZoneLayout {
    let columns: Int?
    let isCollapsible: Bool

    init(areas: [ParkingDetail.Area]) {
        isCollapsible = areas.count > 6
        if areas.allSatisfy({ $0.name.count <= 2 && $0.capacity < 100 }) {
            columns = areas.count == 2 || areas.count == 4 ? 2 : 3
        } else {
            columns = nil
        }
    }
}

enum ParkingLoad: String {
    case light, moderate, busy, heavy

    init(free: Int, capacity: Int) {
        guard capacity > 0 else { self = .heavy; return }
        switch Double(free) / Double(capacity) {
        case 0.5...: self = .light
        case 0.25...: self = .moderate
        case 0.1...: self = .busy
        default: self = .heavy
        }
    }

    var color: UIColor {
        switch self {
        case .light: return UIColor(red: 38 / 255, green: 179 / 255, blue: 11 / 255, alpha: 1)
        case .moderate: return UIColor(red: 1, green: 219 / 255, blue: 13 / 255, alpha: 1)
        case .busy: return UIColor(red: 1, green: 140 / 255, blue: 13 / 255, alpha: 1)
        case .heavy: return UIColor(red: 1, green: 67 / 255, blue: 13 / 255, alpha: 1)
        }
    }
}

struct ParkingFrame {
    let image: UIImage
    private let expires: Date?

    var canReuse: Bool { expires.map { $0 > Date() } ?? false }

    init(
        image: UIImage,
        cacheControl: String?
    ) {
        self.image = image
        let directives = cacheControl?.lowercased().split(separator: ",").map {
            $0.trimmingCharacters(in: .whitespaces)
        } ?? []
        guard !directives.contains("no-store"), !directives.contains("no-cache"),
              let maxAge = directives.first(where: { $0.hasPrefix("max-age=") }),
              let seconds = UInt32(maxAge.dropFirst("max-age=".count)), seconds > 0 else {
            expires = nil
            return
        }
        expires = Date().addingTimeInterval(TimeInterval(seconds))
    }

    static func accepts(mimeType: String?) -> Bool {
        switch mimeType?.lowercased() {
        case "image/jpeg", "image/png", "image/bmp", "image/x-ms-bmp", "image/webp", "application/octet-stream":
            return true
        default:
            return false
        }
    }
}

@Observable
final class ParkingStore {
    enum State {
        case loading
        case content(ParkingDetail, ParkingFrame)
        case unavailable
        case failed
    }

    private(set) var state = State.loading
    private(set) var isRefreshing = false
    private(set) var refreshFailed = false
    private let detail: () -> Single<ParkingDetail?>
    private let frame: (String) -> Single<ParkingFrame?>
    @ObservationIgnored var onDiscardPreview: ((UIImage) -> Void)?
    private let onUpdate: (ParkingSummary) -> Void
    private let scheduler: SchedulerType
    private let request = SerialDisposable()
    @ObservationIgnored private var polling: Disposable?

    init(
        detail: @escaping () -> Single<ParkingDetail?>,
        frame: @escaping (String) -> Single<ParkingFrame?>,
        onUpdate: @escaping (ParkingSummary) -> Void,
        scheduler: SchedulerType = MainScheduler.instance
    ) {
        self.detail = detail
        self.frame = frame
        self.onUpdate = onUpdate
        self.scheduler = scheduler
    }

    func setActive(_ active: Bool) {
        guard active != (polling != nil) else { return }
        guard active else {
            polling?.dispose()
            polling = nil
            request.disposable = Disposables.create()
            isRefreshing = false
            if case let .content(_, frame) = state, !frame.canReuse {
                replaceState(.loading)
            }
            return
        }
        polling = Observable<Int>.interval(.seconds(30), scheduler: scheduler)
            .subscribe(with: self) { owner, _ in owner.refresh() }
        refresh()
    }

    @MainActor
    func refreshManually() async {
        guard polling != nil else { return }
        await withCheckedContinuation { continuation in
            refresh { continuation.resume() }
        }
    }

    func refresh(completion: (() -> Void)? = nil) {
        guard !isRefreshing else {
            completion?()
            return
        }
        isRefreshing = true
        if case .failed = state { state = .loading }
        request.disposable = load(retryExpiredFrame: true)
            .observe(on: MainScheduler.instance)
            .do(onDispose: completion)
            .subscribe(
                with: self,
                onSuccess: { owner, state in
                    owner.isRefreshing = false
                    owner.refreshFailed = false
                    if case let .content(previous, old) = owner.state,
                       case let .content(current, new) = state,
                       previous == current, old.image === new.image { return }
                    owner.replaceState(state)
                    if case let .content(detail, _) = state { owner.onUpdate(detail.summary) }
                },
                onFailure: { owner, error in
                    owner.isRefreshing = false
                    if case let .content(_, frame) = owner.state, frame.canReuse,
                       (error as NSError).domain == NSURLErrorDomain {
                        owner.refreshFailed = true
                    } else {
                        owner.refreshFailed = false
                        owner.replaceState(.failed)
                    }
                }
            )
    }

    private func replaceState(_ next: State) {
        if case let .content(_, old) = state {
            onDiscardPreview?(old.image)
        }
        state = next
    }

    // Only a missing frame means that another calculation may have replaced it.
    private func load(retryExpiredFrame: Bool) -> Single<State> {
        detail()
            .flatMap { [weak self] detail -> Single<State> in
                guard let self, let detail else { return .just(.unavailable) }
                if case let .content(previous, frame) = state,
                   frame.canReuse, previous.frameID == detail.frameID {
                    return .just(.content(detail, frame))
                }
                return self.frame(detail.frameID)
                    .flatMap { [weak self] frame -> Single<State> in
                        if let frame { return .just(.content(detail, frame)) }
                        guard let self, retryExpiredFrame else { return .just(.failed) }
                        // A 404 may indicate revoked access. Discard both copies before the single retry.
                        self.replaceState(.loading)
                        return self.load(retryExpiredFrame: false)
                    }
            }
    }

    deinit {
        polling?.dispose()
        request.dispose()
    }
}

extension ParkingDetail.Area {
    var load: ParkingLoad { ParkingLoad(free: freeSpaces.count, capacity: capacity) }

    // zoom(to:) takes unscaled image coordinates even after a pinch or a previous selection.
    static func focusRect(points: [ParkingDetail.Point], frame: CGSize, viewport: CGSize) -> CGRect? {
        guard points.count >= 3, frame.width > 0, frame.height > 0, viewport.width > 0, viewport.height > 0 else { return nil }
        var box = CGRect.null
        for point in points {
            let origin = CGPoint(x: point.x / frame.width * viewport.width, y: point.y / frame.height * viewport.height)
            box = box.union(CGRect(origin: origin, size: .zero))
        }
        box = box.intersection(CGRect(origin: .zero, size: viewport))
        guard !box.isEmpty else { return nil }
        let scale = min(5, max(1, min(viewport.width * 0.88 / box.width, viewport.height * 0.72 / box.height)))
        let width = viewport.width / scale
        let height = viewport.height / scale
        return CGRect(
            x: min(viewport.width - width, max(0, box.midX - width / 2)),
            y: min(viewport.height - height, max(0, box.midY - height / 2)),
            width: width,
            height: height
        )
    }
}

extension ParkingSummary {
    var load: ParkingLoad { ParkingLoad(free: free, capacity: capacity) }

    func markerKey(for load: ParkingLoad) -> String {
        "CityParking-\(markerLabel)-\(load.rawValue)"
    }
}

extension UserDefaults {
    private static let cityMapParkingKey = "cityMap.showsParking"

    var showsParkingOnCityMap: Bool {
        get { bool(forKey: Self.cityMapParkingKey) }
        set { set(newValue, forKey: Self.cityMapParkingKey) }
    }
}
