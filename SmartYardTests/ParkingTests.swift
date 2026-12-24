// Created by Александр Попов. Copyright © 2026 Sesameware.

import CoreLocation
import RxSwift
import UIKit
import XCTest

@MainActor
final class ParkingTests: XCTestCase {
    func testCityMapParkingStartsOffAndRestoresLastChoice() throws {
        let suite = "ParkingTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertFalse(defaults.showsParkingOnCityMap)
        defaults.showsParkingOnCityMap = true
        let reopened = try XCTUnwrap(UserDefaults(suiteName: suite))
        XCTAssertTrue(reopened.showsParkingOnCityMap)
        reopened.showsParkingOnCityMap = false
        XCTAssertFalse(try XCTUnwrap(UserDefaults(suiteName: suite)).showsParkingOnCityMap)
    }

    private func summary(free: Int, capacity: Int = 150, date: String = "2026-12-12 10:30:00") throws -> ParkingSummary {
        let json = #"{"capacity":\#(capacity),"free":\#(free),"processedAt":"\#(date)"}"#
        return try JSONDecoder().decode(ParkingSummary.self, from: Data(json.utf8))
    }

    private func detail(id: String = "frame-1", width: Int = 640, free: Int = 1) throws -> ParkingDetail {
        let json = """
        {
          "capacity":3,"free":\(free),"processedAt":"2026-12-12 10:30:00",
          "frameUrl":"https://operator.example/mobile/cctv/parkingFrame/\(id)",
          "frameWidth":\(width),"frameHeight":360,
          "areas":[
            {"name":"A","capacity":3,
             "points":[{"x":0,"y":0},{"x":40,"y":1.5},{"x":80,"y":0},{"x":80,"y":60},{"x":0,"y":60}],
             "freeSpaces":[[{"x":1,"y":2},{"x":25,"y":2},{"x":25,"y":55},{"x":1,"y":55}]]}
          ]
        }
        """
        return try JSONDecoder().decode(ParkingDetail.self, from: Data(json.utf8))
    }

    func testCountsAndInvalidSummaries() throws {
        XCTAssertEqual(try summary(free: 0).markerLabel, "0")
        XCTAssertEqual(try summary(free: 99).markerLabel, "99")
        let value = try summary(free: 100)
        XCTAssertEqual(value.markerLabel, "99+")
        XCTAssertEqual(value.free, 100)
        XCTAssertThrowsError(try summary(free: -1))
        XCTAssertThrowsError(try summary(free: 151))
        XCTAssertThrowsError(try summary(free: 1, date: "bad"))
    }

    func testScaleKeepsOneSegmentPerSpaceOnSmallPhones() throws {
        for capacity in [7, 49] {
            for available in [0, 1, 2, capacity] {
                let value = try summary(free: available, capacity: capacity)
                let scale = ParkingAvailabilityScale(summary: value, width: 288)
                XCTAssertEqual(scale.segmentCount, capacity)
                for index in 0..<scale.segmentCount {
                    XCTAssertEqual(scale.fraction(at: index), index < available ? 1 : 0)
                }
            }
        }
    }

    func testScalePreservesProportionsAndBoundsWorkForLargeLots() throws {
        let value = try summary(free: 321, capacity: 1000)
        let scale = ParkingAvailabilityScale(summary: value, width: 320)
        XCTAssertEqual(scale.segmentCount, 64)
        let filled = (0..<scale.segmentCount).reduce(CGFloat.zero) { $0 + scale.fraction(at: $1) }
        XCTAssertEqual(filled / CGFloat(scale.segmentCount), 0.321, accuracy: 0.0001)
        XCTAssertEqual(ParkingAvailabilityScale(summary: value, width: 0).segmentCount, 0)
        let empty = try summary(free: 0, capacity: 0)
        XCTAssertEqual(ParkingAvailabilityScale(summary: empty, width: 320).segmentCount, 0)
    }

    func testFrameAndPolygons() throws {
        let result = try detail()
        XCTAssertEqual(result.frameID, "frame-1")
        XCTAssertEqual(result.frameSize, CGSize(width: 640, height: 360))
        XCTAssertEqual(result.summary.free, 1)
        XCTAssertEqual(result.areas.first?.points.count, 5)
        XCTAssertEqual(result.areas.first?.points[1].y, 1.5)
        XCTAssertEqual(result.areas.first?.freeSpaces.count, 1)
        XCTAssertThrowsError(try detail(width: 0))
        XCTAssertThrowsError(try detail(id: "../other"))
        XCTAssertThrowsError(try detail(id: "other/endpoint"))
    }

    func testSeveralAreasIncludeFullZoneAndUseCameraTotals() throws {
        let space = #"[{"x":0,"y":0},{"x":25,"y":0},{"x":25,"y":55},{"x":0,"y":55}]"#
        let json = """
        {
          "capacity":49,"free":2,"processedAt":"2026-12-12 10:30:00",
          "frameUrl":"https://operator.example/mobile/cctv/parkingFrame/large",
          "frameWidth":640,"frameHeight":360,
          "areas":[
            {"name":"A","capacity":12,"points":\(space),"freeSpaces":[\(space)]},
            {"name":"B","capacity":19,"points":\(space),"freeSpaces":[]},
            {"name":"C","capacity":18,"points":\(space),"freeSpaces":[\(space)]}
          ]
        }
        """
        let result = try JSONDecoder().decode(ParkingDetail.self, from: Data(json.utf8))
        XCTAssertEqual(result.summary.capacity, 49)
        XCTAssertEqual(result.summary.free, 2)
        XCTAssertEqual(result.areas.map(\.name), ["A", "B", "C"])
        XCTAssertEqual(result.areas.map(\.capacity), [12, 19, 18])
        XCTAssertEqual(result.areas.map(\.freeSpaces.count), [1, 0, 1])
    }

    func testRoutingRequiresRealCoordinates() {
        XCTAssertFalse(CLLocationCoordinate2D(latitude: 0, longitude: 0).isParkingDestination)
        XCTAssertFalse(CLLocationCoordinate2D(latitude: .nan, longitude: 45).isParkingDestination)
        XCTAssertFalse(CLLocationCoordinate2D(latitude: 91, longitude: 45).isParkingDestination)
        XCTAssertTrue(CLLocationCoordinate2D(latitude: 0, longitude: 45).isParkingDestination)
    }

    private static func reusableFrame(_ image: UIImage = UIImage()) -> ParkingFrame {
        ParkingFrame(
            image: image,
            cacheControl: "private, max-age=86400"
        )
    }

    func testFrameHeadersRequireAnImageAndExplicitPermissionToReuse() {
        for mime in ["image/jpeg", "image/png", "image/bmp", "image/webp", "application/octet-stream"] {
            XCTAssertTrue(ParkingFrame.accepts(mimeType: mime))
        }
        XCTAssertFalse(ParkingFrame.accepts(mimeType: "text/html"))
        XCTAssertFalse(ParkingFrame.accepts(mimeType: nil))
        for policy in [nil, "private", "max-age=0", "max-age=12, No-Store", "no-cache, max-age=60"] {
            let frame = ParkingFrame(
                image: UIImage(),
                cacheControl: policy
            )
            XCTAssertFalse(frame.canReuse)
        }
    }

    func testPrivateFrameIsReplacedEvenForSameDetailAndClearedOnFailureOrHide() throws {
        let detail = try detail()
        var requests = 0
        let store = ParkingStore(
            detail: { .just(detail) },
            frame: { _ in
                requests += 1
                if requests == 3 { return .error(URLError(.timedOut)) }
                let frame = ParkingFrame(
                    image: UIImage(),
                    cacheControl: "no-store"
                )
                return .just(frame)
            },
            onUpdate: { _ in }
        )
        store.setActive(true)
        guard case let .content(_, first) = store.state else { return XCTFail() }
        store.refresh()
        guard case let .content(_, next) = store.state else { return XCTFail() }
        XCTAssertFalse(first.image === next.image)
        store.refresh()
        guard case .failed = store.state else { return XCTFail("Stale private image") }
        store.refresh()
        store.setActive(false)
        guard case .loading = store.state else { return XCTFail("Private frame survived hiding") }
        XCTAssertEqual(requests, 4)
    }

    func testRepeatedMissingFrameDiscardsPreviousPreviewBeforeRetry() throws {
        var current = try detail()
        var requests = 0
        var preview: UIImage? = UIImage()
        let store = ParkingStore(
            detail: { .just(current) },
            frame: { _ in
                requests += 1
                if requests == 1 { return .just(Self.reusableFrame()) }
                if requests == 3 { XCTAssertNil(preview) }
                return .just(nil)
            },
            onUpdate: { _ in }
        )
        store.onDiscardPreview = { _ in preview = nil }
        store.refresh()
        current = try detail(id: "new")
        store.refresh()
        XCTAssertEqual(requests, 3)
        XCTAssertNil(preview)
        guard case .failed = store.state else { return XCTFail("Stale preview after retry") }
    }

    func testExpiredFrameIsReplacedWithMatchingDetailOnce() throws {
        let first = try detail()
        let next = try detail(id: "frame-2")
        var frames: [String] = []
        var updates: [ParkingSummary] = []
        let store = ParkingStore(
            detail: { .just(frames.isEmpty ? first : next) },
            frame: { id in
                frames.append(id)
                return .just(id == first.frameID ? nil : Self.reusableFrame())
            },
            onUpdate: { updates.append($0) }
        )
        store.refresh()
        guard case let .content(result, _) = store.state else { return XCTFail("Expected a complete frame") }
        XCTAssertEqual(result.frameID, next.frameID)
        XCTAssertEqual(frames, ["frame-1", "frame-2"])
        XCTAssertEqual(updates, [next.summary])
        XCTAssertFalse(store.isRefreshing)
    }

    func testSecondExpiredFrameStopsRetrying() throws {
        let result = try detail()
        var requests = 0
        let store = ParkingStore(
            detail: { requests += 1; return .just(result) },
            frame: { _ in .just(nil) },
            onUpdate: { _ in XCTFail("No image to display") }
        )
        store.refresh()
        XCTAssertEqual(requests, 2)
        guard case .failed = store.state else { return XCTFail("Expected a retryable failure") }
    }

    func testFailedRefreshKeepsPreviousFrameButRemovedParkingDoesNot() throws {
        var result: ParkingDetail? = try detail()
        let image = UIImage()
        var fail = false
        let store = ParkingStore(
            detail: { .just(result) },
            frame: { _ in fail ? .error(URLError(.timedOut)) : .just(Self.reusableFrame(image)) },
            onUpdate: { _ in }
        )
        store.refresh()
        result = try detail(id: "frame-2")
        fail = true
        store.refresh()
        guard case let .content(_, previous) = store.state else { return XCTFail("Lost previous frame") }
        XCTAssertTrue(previous.image === image)
        XCTAssertTrue(store.refreshFailed)
        result = nil
        store.refresh()
        guard case .unavailable = store.state else { return XCTFail("Removed parking should be unavailable") }
        XCTAssertFalse(store.refreshFailed)
    }

    func testPollingOnlyWhileVisibleAndActive() throws {
        let clock = HistoricalScheduler()
        var current = try detail()
        var requests = 0
        var frames: [String] = []
        var updates: [Int] = []
        let store = ParkingStore(
            detail: { requests += 1; return .just(current) },
            frame: { id in
                frames.append(id)
                return .just(Self.reusableFrame())
            },
            onUpdate: { updates.append($0.free) },
            scheduler: clock
        )
        store.setActive(true)
        store.setActive(true)
        clock.advanceTo(clock.now.addingTimeInterval(29))
        XCTAssertEqual(requests, 1)
        clock.advanceTo(clock.now.addingTimeInterval(1))
        XCTAssertEqual(requests, 2)
        XCTAssertEqual(updates, [1])
        current = try detail(free: 0)
        clock.advanceTo(clock.now.addingTimeInterval(30))
        XCTAssertEqual(requests, 3)
        XCTAssertEqual(updates, [1, 0])
        XCTAssertEqual(frames, ["frame-1"])
        store.setActive(false)
        clock.advanceTo(clock.now.addingTimeInterval(90))
        XCTAssertEqual(requests, 3)
        current = try detail(id: "frame-2")
        store.setActive(true)
        XCTAssertEqual(requests, 4)
        XCTAssertEqual(frames, ["frame-1", "frame-2"])
        XCTAssertEqual(updates, [1, 0, 1])
    }

    func testHidingScreenCancelsInFlightRequestAndTimer() {
        let clock = HistoricalScheduler()
        var requests = 0
        var cancellations = 0
        let store = ParkingStore(
            detail: {
                requests += 1
                return .never().do(onDispose: { cancellations += 1 })
            },
            frame: { _ in XCTFail("Unexpected frame"); return .never() },
            onUpdate: { _ in XCTFail("Unexpected result") },
            scheduler: clock
        )
        store.setActive(true)
        clock.advanceTo(clock.now.addingTimeInterval(60))
        XCTAssertEqual(requests, 1)
        store.setActive(false)
        XCTAssertEqual(cancellations, 1)
        XCTAssertFalse(store.isRefreshing)
        clock.advanceTo(clock.now.addingTimeInterval(60))
        XCTAssertEqual(requests, 1)
        store.setActive(true)
        XCTAssertEqual(requests, 2)
        store.setActive(false)
        XCTAssertEqual(cancellations, 2)
    }

    func testPullToRefreshUsesCachedImageAndRecoversAfterNetworkError() async throws {
        let result = try detail()
        var requests = 0
        var images = 0
        let store = ParkingStore(
            detail: {
                requests += 1
                return requests == 2 ? .error(URLError(.notConnectedToInternet)) : .just(result)
            },
            frame: { _ in
                images += 1
                return .just(Self.reusableFrame())
            },
            onUpdate: { _ in }
        )
        store.setActive(true)
        await store.refreshManually()
        XCTAssertTrue(store.refreshFailed)
        await store.refreshManually()
        XCTAssertFalse(store.refreshFailed)
        XCTAssertEqual(images, 1)
        store.setActive(false)
        await store.refreshManually()
        XCTAssertEqual(requests, 3)
    }

    func testConcurrentRefreshIsIgnored() {
        var requests = 0
        let store = ParkingStore(
            detail: { requests += 1; return .never() },
            frame: { _ in XCTFail("Unexpected frame"); return .never() },
            onUpdate: { _ in }
        )
        store.refresh()
        store.refresh()
        XCTAssertTrue(store.isRefreshing)
        XCTAssertEqual(requests, 1)
    }
}

extension ParkingTests {
    func testParkingLoadUsesFreeFraction() {
        XCTAssertEqual(ParkingLoad(free: 0, capacity: 0), .heavy)
        XCTAssertEqual(ParkingLoad(free: 0, capacity: 100), .heavy)
        XCTAssertEqual(ParkingLoad(free: 9, capacity: 100), .heavy)
        XCTAssertEqual(ParkingLoad(free: 10, capacity: 100), .busy)
        XCTAssertEqual(ParkingLoad(free: 25, capacity: 100), .moderate)
        XCTAssertEqual(ParkingLoad(free: 50, capacity: 100), .light)
        XCTAssertEqual(ParkingLoad(free: 100, capacity: 100), .light)
    }

    func testMapColorDependsOnFreeFractionRegardlessOfTimestamp() throws {
        let summaries = try [49, 12, 7, 4].map { try summary(free: 2, capacity: $0) }
        XCTAssertEqual(summaries.map { $0.load }, [.heavy, .busy, .moderate, .light])
        XCTAssertEqual(Set(summaries.map { $0.markerKey(for: $0.load) }).count, 4)
        let earlier = try summary(free: 2, capacity: 7, date: "2026-12-12 09:15:00")
        XCTAssertEqual(earlier.load, .moderate)
        XCTAssertEqual(earlier.markerKey(for: earlier.load), summaries[2].markerKey(for: summaries[2].load))
    }

    func testParkingZoomClampsEdgesAndPreservesAspectRatio() throws {
        let frame = CGSize(width: 640, height: 360)
        let viewport = CGSize(width: 320, height: 180)
        let points = try detail().areas[0].points
        let box = try XCTUnwrap(ParkingDetail.Area.focusRect(points: points, frame: frame, viewport: viewport))
        XCTAssertEqual(box.origin, .zero)
        XCTAssertEqual(box.height * 0.72, 30, accuracy: 0.001)
        XCTAssertEqual(box.width / box.height, viewport.width / viewport.height, accuracy: 0.001)
        let tiny = points.map { ParkingDetail.Point(x: $0.x / 2, y: $0.y / 2) }
        let maxZoom = try XCTUnwrap(ParkingDetail.Area.focusRect(points: tiny, frame: frame, viewport: viewport))
        XCTAssertEqual(maxZoom.size, CGSize(width: 64, height: 36))
        let opposite = points.map { ParkingDetail.Point(x: 640 - $0.x, y: 360 - $0.y) }
        let edge = try XCTUnwrap(ParkingDetail.Area.focusRect(points: opposite, frame: frame, viewport: viewport))
        XCTAssertEqual(edge.maxX, viewport.width)
        XCTAssertEqual(edge.maxY, viewport.height)
        XCTAssertNil(ParkingDetail.Area.focusRect(points: [], frame: frame, viewport: viewport))
        XCTAssertNil(ParkingDetail.Area.focusRect(points: points, frame: frame, viewport: .zero))
    }

    func testParkingZoneLayoutPreservesGridAndListRules() {
        let short = ParkingDetail.Area(name: "A", capacity: 6, points: [], freeSpaces: [])
        let long = ParkingDetail.Area(name: "Зона 1", capacity: 6, points: [], freeSpaces: [])
        let large = ParkingDetail.Area(name: "B", capacity: 100, points: [], freeSpaces: [])
        for count in 2...12 {
            let layout = ParkingZoneLayout(areas: Array(repeating: short, count: count))
            XCTAssertEqual(layout.columns, [2, 4].contains(count) ? 2 : 3)
            XCTAssertEqual(layout.isCollapsible, count > 6)
        }
        XCTAssertNil(ParkingZoneLayout(areas: [short, long]).columns)
        XCTAssertNil(ParkingZoneLayout(areas: [short, large]).columns)
    }
}
