import Foundation

@main
struct FooterPlaybackLayoutTests {
    static func main() {
        for flags in 0..<16 {
            let setting = flags & 1 != 0
            let allowed = flags & 2 != 0
            let playback = flags & 4 != 0
            let ad = flags & 8 != 0
            precondition(GGFooterPlaybackLayout.isEnabled(setting: setting, allowed: allowed, isPlayback: playback, isAd: ad, width: 390, height: 844) == (flags == 7))
        }
        for width in [187.0, 188.0, 390.0] {
            for height in [319.0, 320.0, 844.0] {
                precondition(GGFooterPlaybackLayout.isEnabled(setting: true, allowed: true, isPlayback: true, isAd: false, width: width, height: height) == (width >= 188 && height >= 320))
            }
        }
        precondition(GGFooterPlaybackLayout.extraHeight >= 44)
        print("Footer playback: 26 assertions passed")
    }
}
