// Created by Александр Попов. Copyright © 2026 Sesameware.

import Observation
import RxCocoa
import RxSwift

@MainActor
@Observable
final class CityCameraStore {
    let camera: CityCameraObject
    let parking: ParkingStore?
    private(set) var incidents: [YouTubeVideo] = []

    private let viewModel: CityCameraViewModel
    private let bag = DisposeBag()
    private let back = PublishRelay<Void>()
    private let video = PublishRelay<String>()
    private let record = PublishRelay<Void>()
    private let refresh = PublishRelay<Void>()
    private let refreshed: Driver<Void>

    init(viewModel: CityCameraViewModel) {
        self.viewModel = viewModel
        parking = viewModel.parkingStore
        let output = viewModel.transform(.init(
            backTrigger: back.asDriver(onErrorDriveWith: .empty()),
            videoTrigger: video.asDriver(onErrorDriveWith: .empty()),
            requestRecordTrigger: record.asDriver(onErrorDriveWith: .empty()).throttle(.milliseconds(250), latest: false),
            refreshDataTrigger: refresh.asDriver(onErrorDriveWith: .empty())
        ))
        camera = output.camera
        refreshed = output.reloadingFinished
        output.videos
            .drive(with: self) { owner, videos in owner.incidents = videos }
            .disposed(by: bag)
    }

    func goBack() { back.accept(()) }
    func requestRecord() { record.accept(()) }
    func openIncident(_ incident: YouTubeVideo) { video.accept(incident.url) }

    func refreshContent() async {
        if let parking {
            if !incidents.isEmpty { refresh.accept(()) }
            await parking.refreshManually()
        } else {
            _ = try? await refreshed.asObservable()
                .do(onSubscribed: { [refresh] in refresh.accept(()) })
                .take(1)
                .asSingle()
                .value
        }
    }
}
