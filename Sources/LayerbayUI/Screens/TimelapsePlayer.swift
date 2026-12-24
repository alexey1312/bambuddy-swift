#if os(iOS) || os(macOS)
    import AVKit
    import LayerbayDesign
    import SwiftUI

    /// Plays the timelapse from the server. The video repeats, because it takes only some seconds.
    struct TimelapsePlayer: View {
        let onClose: () -> Void
        @State var player: AVQueuePlayer
        @State var looper: AVPlayerLooper

        init(url: URL, onClose: @escaping () -> Void) {
            self.onClose = onClose
            let player = AVQueuePlayer()
            _player = State(initialValue: player)
            _looper = State(initialValue: AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url)))
        }

        var body: some View {
            VStack(spacing: Space.regular) {
                VideoPlayer(player: player).clipShape(RoundedRectangle(cornerRadius: Radius.large))
                PillButton(title: L("Close"), kind: .normal, action: onClose)
            }
            .padding(Space.regular)
            .background(Color.app(.base))
            .onAppear { player.play() }
            .onDisappear { player.pause() }
            #if os(macOS)
                .frame(width: 720, height: 480)
            #endif
        }
    }
#endif
