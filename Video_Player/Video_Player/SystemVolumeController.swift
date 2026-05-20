//
//  SystemVolumeController.swift
//  Video_Player
//
//  Created by Alish Kumar on 20/05/2026.
//

import AVFoundation
import MediaPlayer
import UIKit

final class SystemVolumeController {
    private let volumeView = MPVolumeView(frame: .zero)
    private weak var volumeSlider: UISlider?

    var currentVolume: Float {
        AVAudioSession.sharedInstance().outputVolume
    }

    init() {
        volumeView.alpha = 0.0001
        volumeView.isUserInteractionEnabled = false
        attachVolumeViewIfNeeded()
    }

    func setVolume(_ volume: Float) {
        attachVolumeViewIfNeeded()

        let clampedVolume = min(max(volume, 0), 1)
        volumeSlider?.setValue(clampedVolume, animated: false)
        volumeSlider?.sendActions(for: .touchUpInside)
    }

    private func attachVolumeViewIfNeeded() {
        guard volumeView.superview == nil else {
            updateVolumeSliderReference()
            return
        }

        guard
            let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
            let window = windowScene.windows.first(where: \.isKeyWindow)
        else {
            updateVolumeSliderReference()
            return
        }

        volumeView.frame = CGRect(x: -100, y: -100, width: 1, height: 1)
        window.addSubview(volumeView)
        volumeView.layoutIfNeeded()
        updateVolumeSliderReference()
    }

    private func updateVolumeSliderReference() {
        volumeSlider = volumeView.subviews.compactMap { $0 as? UISlider }.first
    }
}
