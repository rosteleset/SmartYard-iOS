// Created by Александр Попов. Copyright © 2026 Sesameware.

import AVFoundation
import SmartYardVideoPlayer
import UIKit

extension CityCameraViewController: PlayerAttachable {
    func setupPlayback() {
        cameraContainer.backgroundColor = .black
        cameraContainer.pinSubview(playerContainerView)
        playerContainerView.pinSubview(livePreview)
        let fullscreen = OnlineCameraFullscreenButton(isFullscreen: false)
        fullscreen.onTap = { [weak self] in self?.showLiveFullscreen() }
        cameraContainer.addSubview(fullscreen) { make in
            make.size.equalTo(44)
            make.trailing.equalToSuperview().inset(10)
            make.top.equalToSuperview()
        }
    }

    func playLiveVideo() {
        guard showsLiveVideo, !isPlayerFullscreen.value, playback == nil else { return }
        let stream = camera.stream
        if livePreview.image == nil {
            livePreview.configure(cameraId: stream.id, url: URL(string: stream.previewURL))
        }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        let provider = CameraStreamProvider(cameras: [stream], transportPolicy: .hlsOnly)
        let playback = OnlinePlaybackCoordinator(provider: provider)
        self.playback = playback
        playback.updateCameraOrder([stream.id])
        playback.setControlsAutoHideEnabled(false)
        playback.setSelectedCamera(id: stream.id, isMuted: true)
        playback.willDisplay(cameraId: stream.id, cell: self)
    }

    func stopLiveVideo() {
        playback?.stopHard()
        playback = nil
    }

    private func showLiveFullscreen() {
        let stream = camera.stream
        guard let playback, presentedViewController == nil,
              showsLiveVideo, !isPlayerFullscreen.value else { return }

        // The coordinator owns the stream. Fullscreen reuses it and only needs the preview metadata.
        let item = CameraViewModel(
            identity: String(stream.id),
            id: stream.id,
            number: stream.cameraNumber,
            resource: SYPlayerResource(
                videos: [],
                previewImage: URL(string: stream.previewURL),
                name: stream.name,
                videoType: .online,
                hasSound: stream.hasSound
            ),
            isMuted: true
        )
        let fullscreen = OnlineFullscreenViewController(
            cameras: [item],
            initialIndex: 0,
            playback: playback
        ) { [weak self] _ in
            guard let self else { return }
            self.isPlayerFullscreen.accept(false)
            self.playback?.setMode(.default)
            self.playback?.setControlsAutoHideEnabled(false)
            self.playback?.willDisplay(cameraId: stream.id, cell: self)
        }
        isPlayerFullscreen.accept(true)
        playback.setMode(.fullscreen)
        fullscreen.modalPresentationStyle = .overFullScreen
        present(fullscreen, animated: true)
    }
}
