//
//  VideoPlayerOverlayView.swift
//  Video_Player
//
//  Created by Alish Kumar on 20/05/2026.
//

import SwiftUI

struct VideoPlayerOverlayView: View {
    @ObservedObject var viewModel: VideoPlayerViewModel
    let onControlInteraction: () -> Void

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [.black.opacity(0.55), .black.opacity(0.05), .black.opacity(0.65)],
                startPoint: .top,
                endPoint: .bottom
            )

            topControls
            centerControls
            bottomControls
        }
        .transition(.opacity)
    }

    private var topControls: some View {
        VStack {
            HStack {
                Spacer()

                controlButton(systemName: viewModel.pictureInPictureImageName, size: 20, dimension: 44) {
                    viewModel.togglePictureInPicture()
                    onControlInteraction()
                }
                .disabled(!viewModel.isPictureInPictureSupported)
                .opacity(viewModel.isPictureInPictureSupported ? 1 : 0.45)

                controlButton(systemName: viewModel.orientationImageName, size: 20, dimension: 44) {
                    viewModel.toggleOrientation()
                    onControlInteraction()
                }
            }
            .padding(.top, viewModel.isLandscapeMode ? 20 : 12)
            .padding(.trailing, viewModel.isLandscapeMode ? 24 : 12)

            Spacer()
        }
    }

    private var centerControls: some View {
        HStack(spacing: 28) {
            controlButton(systemName: "gobackward.10") {
                viewModel.seekBackward()
                onControlInteraction()
            }

            controlButton(systemName: viewModel.playPauseImageName, size: 30, dimension: 64) {
                viewModel.togglePlayPause()
                onControlInteraction()
            }

            controlButton(systemName: "goforward.10") {
                viewModel.seekForward()
                onControlInteraction()
            }
        }
    }

    private var bottomControls: some View {
        VStack {
            Spacer()

            HStack {
                Text(viewModel.timeText)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.black.opacity(0.55), in: Capsule())

                Spacer()
            }
            .padding(.horizontal, viewModel.isLandscapeMode ? 24 : 12)
            .padding(.bottom, 8)

            ProgressView(value: viewModel.progress)
                .progressViewStyle(.linear)
                .tint(.white)
                .background(Color.black.opacity(0.5))
                .frame(height: 6)
        }
    }

    private func controlButton(
        systemName: String,
        size: CGFloat = 22,
        dimension: CGFloat = 52,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: dimension, height: dimension)
                .background(.black.opacity(0.55), in: Circle())
        }
        .buttonStyle(.plain)
    }
}
