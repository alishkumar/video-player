//
//  ContentView.swift
//  Video_Player
//
//  Created by Alish Kumar on 20/05/2026.
//

import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var viewModel = VideoPlayerViewModel()
    @State private var isOverlayVisible = true
    @State private var overlayHideTask: Task<Void, Never>?

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 16) {
                playerSurface
                    .frame(
                        width: viewModel.isLandscapeMode ? proxy.size.width : nil,
                        height: viewModel.isLandscapeMode ? proxy.size.height : nil
                    )
                    .aspectRatio(viewModel.isLandscapeMode ? nil : viewModel.aspectRatio, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .background(Color.black)
                    .ignoresSafeArea(edges: viewModel.isLandscapeMode ? .all : [])

                if !viewModel.isLandscapeMode {
                    Spacer()
                }
            }
            .padding(.top, viewModel.isLandscapeMode ? 0 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
        }
        .statusBarHidden(viewModel.isLandscapeMode)
        .task {
            await viewModel.loadVideo()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            viewModel.startPictureInPicture()
        }
        .onDisappear {
            overlayHideTask?.cancel()
        }
    }

    private var playerSurface: some View {
        ZStack {
            PlayerLayerView(viewModel: viewModel)
                .opacity(viewModel.isPictureInPictureActive ? 0 : 1)

            if isOverlayVisible {
                VideoPlayerOverlayView(
                    viewModel: viewModel,
                    onControlInteraction: scheduleOverlayHideIfNeeded
                )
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
        if viewModel.isPlaying {
            viewModel.pause()
        }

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
