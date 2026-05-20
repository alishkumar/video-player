//
//  VideoPlayerViewModel.swift
//  Video_Player
//
//  Created by Alish Kumar on 20/05/2026.
//

import AVFoundation
import AVKit
import SwiftUI
import UIKit

@MainActor
final class VideoPlayerViewModel: NSObject, ObservableObject {
    @Published var aspectRatio: CGFloat = 16 / 9
    @Published var progress: Double = 0
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var isPlaying = false
    @Published var hasEnded = false
    @Published var isPictureInPictureActive = false
    @Published var isLandscapeMode = false

    let player = AVPlayer()

    private let videoURL = URL(string: "https://www.image2url.com/r2/default/videos/1779200164248-5deba42d-2f82-46fd-8d26-c16cc1e74cfc.mp4")
    private let volumeController = SystemVolumeController()
    private var pipController: AVPictureInPictureController?
    private var timeObserverToken: Any?
    private var endObserver: NSObjectProtocol?
    private var hasLoadedVideo = false
    private var volumeAtGestureStart: Float?

    var isPictureInPictureSupported: Bool {
        AVPictureInPictureController.isPictureInPictureSupported()
    }

    var playPauseImageName: String {
        if hasEnded {
            return "arrow.clockwise"
        }

        return isPlaying ? "pause.fill" : "play.fill"
    }

    var orientationImageName: String {
        isLandscapeMode ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
    }

    var pictureInPictureImageName: String {
        isPictureInPictureActive ? "pip.exit" : "pip.enter"
    }

    var timeText: String {
        "\(Self.formattedTime(currentTime))/\(Self.formattedTime(duration))"
    }

    func loadVideo() async {
        guard !hasLoadedVideo, let videoURL else { return }

        hasLoadedVideo = true
        setupAudioSession()

        let asset = AVAsset(url: videoURL)

        do {
            let _ = try await asset.load(.tracks)

            if let videoTrack = try await asset.loadTracks(withMediaType: .video).first {
                let size = try await videoTrack.load(.naturalSize)

                if size.width > 0, size.height > 0 {
                    aspectRatio = size.width / size.height
                }
            }

            let item = AVPlayerItem(asset: asset)
            player.replaceCurrentItem(with: item)
            duration = item.duration.seconds.isFinite ? item.duration.seconds : 0
            observePlaybackEnd(for: item)
            addPeriodicTimeObserver()
        } catch {
            print("Failed to load Video ->", error)
        }
    }

    func configurePictureInPicture(with playerLayer: AVPlayerLayer) {
        guard pipController == nil, AVPictureInPictureController.isPictureInPictureSupported() else {
            return
        }

        guard let controller = AVPictureInPictureController(playerLayer: playerLayer) else {
            return
        }

        controller.delegate = self
        pipController = controller
    }

    func togglePlayPause() {
        if hasEnded {
            restart()
            return
        }

        isPlaying ? pause() : play()
    }

    func seekBackward() {
        seek(by: -10)
    }

    func seekForward() {
        seek(by: 10)
    }

    func toggleOrientation() {
        isLandscapeMode.toggle()

        let orientationMask: UIInterfaceOrientationMask = isLandscapeMode ? .landscapeRight : .portrait

        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene else {
            return
        }

        windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: orientationMask)) { error in
            print("Orientation update failed -> \(error)")
        }
    }

    func togglePictureInPicture() {
        guard let pipController else { return }

        if pipController.isPictureInPictureActive {
            pipController.stopPictureInPicture()
        } else {
            pipController.startPictureInPicture()
        }
    }

    func adjustVolume(for verticalTranslation: CGFloat) {
        let startVolume = volumeAtGestureStart ?? volumeController.currentVolume
        volumeAtGestureStart = startVolume

        let volumeDelta = Float(-verticalTranslation / 260)
        volumeController.setVolume(startVolume + volumeDelta)
    }

    func finishVolumeAdjustment() {
        volumeAtGestureStart = nil
    }

    func startPictureInPicture() {
        guard let pipController, !pipController.isPictureInPictureActive else {
            return
        }

        pipController.startPictureInPicture()
    }

    func play() {
        player.play()
        isPlaying = true
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    private func restart() {
        hasEnded = false
        currentTime = 0
        progress = 0
        isPlaying = true

        player.seek(to: .zero) { [weak self] _ in
            Task { @MainActor in
                self?.play()
            }
        }
    }

    private func seek(by seconds: Double) {
        guard let item = player.currentItem else { return }

        let duration = item.duration.seconds
        let currentTime = player.currentTime().seconds
        let targetSeconds: Double

        if duration.isFinite, duration > 0 {
            targetSeconds = min(max(currentTime + seconds, 0), duration)
        } else {
            targetSeconds = max(currentTime + seconds, 0)
        }

        let targetTime = CMTime(seconds: targetSeconds, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        player.seek(to: targetTime, toleranceBefore: .zero, toleranceAfter: .zero)
        updateProgress(for: targetSeconds, duration: duration)
    }

    private func setupAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("AudioSession Error -> \(error)")
        }
    }

    private func observePlaybackEnd(for item: AVPlayerItem) {
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.hasEnded = true
                self?.isPlaying = false
            }
        }
    }

    private func addPeriodicTimeObserver() {
        guard timeObserverToken == nil else { return }

        let interval = CMTime(seconds: 1, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard
                let self,
                let duration = self.player.currentItem?.duration.seconds,
                duration.isFinite,
                duration > 0
            else {
                return
            }

            Task { @MainActor in
                self.updateProgress(for: time.seconds, duration: duration)
            }
        }
    }

    private func updateProgress(for currentTime: Double, duration: Double) {
        guard duration.isFinite, duration > 0 else { return }

        self.currentTime = currentTime
        self.duration = duration
        progress = min(max(currentTime / duration, 0), 1)
    }

    private static func formattedTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else {
            return "0:00"
        }

        let totalSeconds = Int(seconds.rounded(.down))
        let minutes = totalSeconds / 60
        let remainingSeconds = totalSeconds % 60

        return "\(minutes):\(String(format: "%02d", remainingSeconds))"
    }

    deinit {
        if let timeObserverToken {
            player.removeTimeObserver(timeObserverToken)
        }

        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
    }
}

extension VideoPlayerViewModel: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.isPictureInPictureActive = true
        }
    }

    nonisolated func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.isPictureInPictureActive = false
        }
    }

    nonisolated func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        failedToStartPictureInPictureWithError error: any Error
    ) {
        print("Entering the PIP Mode failed", error)
    }
}
