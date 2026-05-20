//
//  VideoPlayerViewModel.swift
//  Video_Player
//
//  Created by Alish Kumar on 20/05/2026.
//

import AVFoundation
import SwiftUI
import UIKit

@MainActor
final class VideoPlayerViewModel: NSObject, ObservableObject {
    @Published var aspectRatio: CGFloat = 16 / 9
    @Published var progress: Double = 0
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var isLandscapeMode = false
    @Published var isPlaying = false
    @Published var hasEnded = false
    @Published var isBuffering = false
    @Published var playbackErrorMessage: String?

    let player = AVPlayer()

    private let videoURL = URL(string: "https://www.image2url.com/r2/default/videos/1779200164248-5deba42d-2f82-46fd-8d26-c16cc1e74cfc.mp4")
    private let volumeController = SystemVolumeController()
    private var timeObserverToken: Any?
    private var endObserver: NSObjectProtocol?
    private var failureObserver: NSObjectProtocol?
    private var stalledObserver: NSObjectProtocol?
    private var statusObserver: NSKeyValueObservation?
    private var timeControlStatusObserver: NSKeyValueObservation?
    private var hasLoadedVideo = false
    private var volumeAtGestureStart: Float?

    var playPauseImageName: String {
        if hasEnded {
            return "arrow.clockwise"
        }

        return isPlaying ? "pause.fill" : "play.fill"
    }

    var orientationImageName: String {
        isLandscapeMode ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
    }

    var timeText: String {
        "\(Self.formattedTime(currentTime))/\(Self.formattedTime(duration))"
    }

    func loadVideo() async {
        guard !hasLoadedVideo else { return }
        guard let videoURL else {
            playbackErrorMessage = "Video URL is not valid."
            return
        }

        hasLoadedVideo = true
        playbackErrorMessage = nil
        setupAudioSession()

        player.automaticallyWaitsToMinimizeStalling = true

        let asset = AVURLAsset(url: videoURL)
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 2
        item.canUseNetworkResourcesForLiveStreamingWhilePaused = true

        player.replaceCurrentItem(with: item)
        observePlayerStatus()
        observeItemStatus(for: item)
        observePlaybackEnd(for: item)
        observePlaybackFailure(for: item)
        observePlaybackStall(for: item)
        addPeriodicTimeObserver()

        await loadMetadata(from: asset)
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
        let targetOrientation: UIInterfaceOrientationMask = isLandscapeMode ? .portrait : .landscapeRight

        guard let windowScene = activeWindowScene() else {
            playbackErrorMessage = "Orientation change is not available right now."
            return
        }

        playbackErrorMessage = nil
        isLandscapeMode.toggle()

        windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: targetOrientation)) { [weak self] error in
            Task { @MainActor in
                self?.isLandscapeMode.toggle()
                print("Orientation update failed -> \(error)")
            }
        }

        windowScene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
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

    func play() {
        guard player.currentItem != nil else {
            playbackErrorMessage = "Video is not ready yet."
            return
        }

        playbackErrorMessage = nil
        isBuffering = true
        player.play()
        isPlaying = true
    }

    func pause() {
        player.pause()
        isPlaying = false
        isBuffering = false
    }

    private func restart() {
        hasEnded = false
        currentTime = 0
        progress = 0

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

    private func activeWindowScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
    }

    private func loadMetadata(from asset: AVAsset) async {
        do {
            let assetDuration = try await asset.load(.duration)
            duration = assetDuration.seconds.isFinite ? assetDuration.seconds : 0

            if let videoTrack = try await asset.loadTracks(withMediaType: .video).first {
                let size = try await videoTrack.load(.naturalSize)
                let transform = try await videoTrack.load(.preferredTransform)
                let transformedSize = size.applying(transform)
                let width = abs(transformedSize.width)
                let height = abs(transformedSize.height)

                if width > 0, height > 0 {
                    aspectRatio = width / height
                }
            }
        } catch {
            playbackErrorMessage = "Video metadata could not be loaded. Try checking the device internet connection."
            print("Failed to load video metadata ->", error)
        }
    }

    private func observeItemStatus(for item: AVPlayerItem) {
        statusObserver?.invalidate()
        statusObserver = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            Task { @MainActor in
                switch observedItem.status {
                case .readyToPlay:
                    self?.playbackErrorMessage = nil
                case .failed:
                    self?.isPlaying = false
                    self?.isBuffering = false
                    self?.playbackErrorMessage = observedItem.error?.localizedDescription ?? "Video failed to load on this device."
                case .unknown:
                    break
                @unknown default:
                    break
                }
            }
        }
    }

    private func observePlayerStatus() {
        timeControlStatusObserver?.invalidate()
        timeControlStatusObserver = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            Task { @MainActor in
                switch player.timeControlStatus {
                case .playing:
                    self?.isPlaying = true
                    self?.isBuffering = false
                case .paused:
                    self?.isPlaying = false
                    self?.isBuffering = false
                case .waitingToPlayAtSpecifiedRate:
                    self?.isBuffering = self?.isPlaying == true
                @unknown default:
                    break
                }
            }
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
                self?.isBuffering = false
            }
        }
    }

    private func observePlaybackFailure(for item: AVPlayerItem) {
        if let failureObserver {
            NotificationCenter.default.removeObserver(failureObserver)
        }

        failureObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] notification in
            Task { @MainActor in
                self?.isPlaying = false
                self?.isBuffering = false

                if let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error {
                    self?.playbackErrorMessage = error.localizedDescription
                } else {
                    self?.playbackErrorMessage = "Playback failed on this device."
                }
            }
        }
    }

    private func observePlaybackStall(for item: AVPlayerItem) {
        if let stalledObserver {
            NotificationCenter.default.removeObserver(stalledObserver)
        }

        stalledObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemPlaybackStalled,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard self?.isPlaying == true else { return }

                self?.isBuffering = true
                self?.player.play()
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

        if let failureObserver {
            NotificationCenter.default.removeObserver(failureObserver)
        }

        if let stalledObserver {
            NotificationCenter.default.removeObserver(stalledObserver)
        }

        statusObserver?.invalidate()
        timeControlStatusObserver?.invalidate()
    }
}
