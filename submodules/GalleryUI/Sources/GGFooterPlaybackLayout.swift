import Foundation

/// Shared availability rule: the center player must not disappear unless the footer can display it.
/// Keep the opt-in row out of narrow/short layouts and ads. No UIKit dependencies.
enum GGFooterPlaybackLayout {
    static let extraHeight: CGFloat = 52.0

    static func isEnabled(setting: Bool, allowed: Bool, isPlayback: Bool, isAd: Bool, width: CGFloat, height: CGFloat) -> Bool {
        // 3 x 44pt targets, two 12pt spacings, and 16pt margin on either side.
        return setting && allowed && isPlayback && !isAd && width >= 188.0 && height >= 320.0
    }
}
