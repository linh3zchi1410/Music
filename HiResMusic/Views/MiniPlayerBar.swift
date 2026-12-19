import SwiftUI

struct MiniPlayerBar: View {
    @EnvironmentObject var player: AudioPlayerManager
    let onTapExpand: () -> Void

    var body: some View {
        if let track = player.currentTrack {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    ArtworkView(url: track.artworkURL, size: 44, cornerRadius: 8)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.primary)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            Text(track.artist)
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                                .lineLimit(1)

                            if player.isPlayingOfflineCopy {
                                Text("• Offline")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.green)
                            }
                        }
                    }

                    Spacer()

                    if player.isBuffering {
                        ProgressView()
                            .padding(.horizontal, 6)
                    } else {
                        Button {
                            player.togglePlayPause()
                        } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 20))
                                .foregroundColor(.primary)
                                .frame(width: 36, height: 36)
                        }
                    }

                    Button {
                        player.nextTrack()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 18))
                            .foregroundColor(.primary)
                            .frame(width: 32, height: 36)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                // Slim progress bar at bottom
                GeometryReader { geo in
                    let ratio = player.duration > 0 ? min(max(player.currentTime / player.duration, 0), 1) : 0
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color.primary.opacity(0.1))
                        Rectangle()
                            .fill(Color.pink)
                            .frame(width: geo.size.width * CGFloat(ratio))
                    }
                }
                .frame(height: 2.5)
            }
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: Color.black.opacity(0.25), radius: 10, x: 0, y: 4)
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
            .contentShape(Rectangle())
            .onTapGesture {
                onTapExpand()
            }
        }
    }
}
