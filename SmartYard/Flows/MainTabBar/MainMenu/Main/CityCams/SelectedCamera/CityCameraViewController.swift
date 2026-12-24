// Created by Александр Попов. Copyright © 2026 Sesameware.

import RxCocoa
import RxSwift
import SwiftUI

final class CityCameraViewController: BaseViewController {
    private let store: CityCameraStore
    let cameraContainer = UIView()
    let playerContainerView = UIView()
    let livePreview = OnlineCameraPreviewView(frame: .zero)
    let isPlayerFullscreen = BehaviorRelay(value: false)
    var playback: OnlinePlaybackCoordinator?
    private(set) var showsLiveVideo: Bool
    var camera: CityCameraObject { store.camera }

    private weak var previousPopDelegate: UIGestureRecognizerDelegate?
    private weak var popGesture: UIGestureRecognizer?
    private var wasPopEnabled = false

    init(viewModel: CityCameraViewModel) {
        store = CityCameraStore(viewModel: viewModel)
        showsLiveVideo = viewModel.parkingStore == nil
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupPlayback()
        let screen = CityCameraScreen(
            store: store,
            player: CameraPlayerView(container: cameraContainer),
            preparePreview: { [weak self] in self?.prepareParkingPreview() },
            onLiveChanged: { [weak self] live in self?.setLiveVideo(live) }
        )
        let host = UIHostingController(rootView: screen)
        addChild(host)
        view.pinSubview(host.view)
        host.didMove(toParent: self)
        if let parking = store.parking { bindParkingLifecycle(parking) }
    }

    private func setLiveVideo(_ live: Bool) {
        guard showsLiveVideo != live else { return }
        showsLiveVideo = live
        if live {
            prepareParkingPreview()
            playLiveVideo()
        } else {
            stopLiveVideo()
        }
    }

    private func prepareParkingPreview() {
        guard case let .content(_, frame) = store.parking?.state,
              frame.canReuse,
              livePreview.image !== frame.image || livePreview.alpha == 0 else { return }
        livePreview.reset()
        livePreview.image = frame.image
        livePreview.alpha = 1
    }

    private func bindParkingLifecycle(_ store: ParkingStore) {
        store.onDiscardPreview = { [weak self] image in
            guard let self, livePreview.image === image else { return }
            livePreview.reset()
        }
        let notifications = NotificationCenter.default.rx
        Observable.combineLatest(
            rx.isVisible,
            isPlayerFullscreen.asObservable(),
            Observable.merge(
                notifications.notification(UIApplication.didBecomeActiveNotification).map { _ in true },
                notifications.notification(UIApplication.willResignActiveNotification).map { _ in false }
            )
            .startWith(UIApplication.shared.applicationState == .active)
        )
        .map { $0 && !$1 && $2 }
        .distinctUntilChanged()
        .subscribe(with: store) { owner, active in owner.setActive(active) }
        .disposed(by: disposeBag)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        playLiveVideo()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        enableEdgePop()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        restoreEdgePop()
        if !isPlayerFullscreen.value { stopLiveVideo() }
    }

    deinit {
        playback?.stopHard()
    }
}

extension CityCameraViewController: UIGestureRecognizerDelegate {
    // The city flow hides the system navigation bar. Keep edge-back local to this screen.
    private func enableEdgePop() {
        guard let navigationController, navigationController.isNavigationBarHidden,
              let gesture = navigationController.interactivePopGestureRecognizer,
              gesture.delegate !== self else { return }
        popGesture = gesture
        previousPopDelegate = gesture.delegate
        wasPopEnabled = gesture.isEnabled
        gesture.delegate = self
        gesture.isEnabled = true
    }

    private func restoreEdgePop() {
        guard let popGesture, popGesture.delegate === self else { return }
        popGesture.delegate = previousPopDelegate
        popGesture.isEnabled = wasPopEnabled
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let navigationController else { return false }
        return navigationController.viewControllers.last === self
            && navigationController.viewControllers.count > 1
            && navigationController.transitionCoordinator == nil
    }
}
