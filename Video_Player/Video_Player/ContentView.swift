//
//  ContentView.swift
//  Video_Player
//
//  Created by Alish Kumar on 20/05/2026.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = VideoPlayerViewModel()
    @State private var isOverlayVisible = true
    @State private var overlayHideTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            playerSurface
                .aspectRatio(viewModel.aspectRatio, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .background(Color.black)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .task {
            await viewModel.loadVideo()
        }
        .onDisappear {
            overlayHideTask?.cancel()
        }
    }

    private var playerSurface: some View {
        ZStack {
            PlayerLayerView(player: viewModel.player)

            if isOverlayVisible {
                VideoPlayerOverlayView(
                    viewModel: viewModel,
                    onControlInteraction: scheduleOverlayHideIfNeeded
                )
            }

            if viewModel.isBuffering {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white)
                    .scaleEffect(1.2)
                    .padding(16)
                    .background(.black.opacity(0.6), in: Circle())
            }

            if let playbackErrorMessage = viewModel.playbackErrorMessage {
                Text(playbackErrorMessage)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 8))
                    .padding()
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            handleVideoTap()
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    viewModel.adjustVolume(for: value.translation.height)
                }
                .onEnded { _ in
                    viewModel.finishVolumeAdjustment()
                }
        )
    }

    private func handleVideoTap() {
        showOverlay()
    }

    private func showOverlay() {
        overlayHideTask?.cancel()

        withAnimation(.easeInOut(duration: 0.18)) {
            isOverlayVisible = true
        }
    }

    private func scheduleOverlayHideIfNeeded() {
        overlayHideTask?.cancel()

        guard viewModel.isPlaying else {
            showOverlay()
            return
        }

        overlayHideTask = Task {
            try? await Task.sleep(for: .seconds(2))

            guard !Task.isCancelled else { return }

            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isOverlayVisible = false
                }
            }
        }
    }
}
