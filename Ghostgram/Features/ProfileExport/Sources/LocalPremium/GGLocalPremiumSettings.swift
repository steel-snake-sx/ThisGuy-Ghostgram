import Foundation
import GGCore

public enum GGLocalPremiumSettings {
    public static let enabled = GGAccountSetting<Bool>("localPremium.v2.enabled", default: false)
    public static let badge = GGAccountSetting<Bool>("localPremium.v2.badge", default: true)
    public static let appIcons = GGAccountSetting<Bool>("localPremium.v2.appIcons", default: true)
    public static let translateUi = GGAccountSetting<Bool>("localPremium.v2.translateUi", default: true)
    public static let customColorsEnabled = GGAccountSetting<Bool>("localPremium.v2.customColorsEnabled", default: false)
    public static let nameColor = GGAccountSetting<Int>("localPremium.v2.nameColor", default: -1)
    public static let replyEmojiId = GGAccountSetting<Int64>("localPremium.v2.replyEmojiId", default: 0)
    public static let profileColor = GGAccountSetting<Int>("localPremium.v2.profileColor", default: -1)
    public static let profileEmojiId = GGAccountSetting<Int64>("localPremium.v2.profileEmojiId", default: 0)
    public static let emojiStatusFileId = GGAccountSetting<Int64>("localPremium.v2.emojiStatusFileId", default: 0)
    public static let emojiStatusExpiration = GGAccountSetting<Int>("localPremium.v2.emojiStatusExpiration", default: 0)

    /// Cached JSON of `GGLocalPremiumServerSnapshot` (not exported).
    public static let serverSnapshot = GGAccountSetting<String>("localPremium.v2.serverSnapshot", default: "", flags: [.noExport])

    static func declare() {
        let _ = GGLocalPremiumSettings.enabled
        let _ = GGLocalPremiumSettings.badge
        let _ = GGLocalPremiumSettings.appIcons
        let _ = GGLocalPremiumSettings.translateUi
        let _ = GGLocalPremiumSettings.customColorsEnabled
        let _ = GGLocalPremiumSettings.nameColor
        let _ = GGLocalPremiumSettings.replyEmojiId
        let _ = GGLocalPremiumSettings.profileColor
        let _ = GGLocalPremiumSettings.profileEmojiId
        let _ = GGLocalPremiumSettings.emojiStatusFileId
        let _ = GGLocalPremiumSettings.emojiStatusExpiration
        let _ = GGLocalPremiumSettings.serverSnapshot
    }
}
