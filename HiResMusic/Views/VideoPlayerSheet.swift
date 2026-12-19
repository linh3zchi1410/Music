import SwiftUI
import AVKit

struct VideoPlayerSheet: View {
    let track: Track
    let mediaURL: URL
    @Environment(\.presentationMode) var presentationMode

    var body: some View {
        NavigationView {
            AVPlayerContainer(url: mediaURL)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(track.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Đóng") {
                            presentationMode.wrappedValue.dismiss()
                        }
                    }
                }
        }
    }
}

private struct AVPlayerContainer: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        let player = AVPlayer(url: url)
        controller.player = player
        controller.allowsPictureInPicturePlayback = true
        player.play()
        return controller
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ uiViewController: AVPlayerViewController, coordinator: ()) {
        uiViewController.player?.pause()
        uiViewController.player = nil
    }
}
