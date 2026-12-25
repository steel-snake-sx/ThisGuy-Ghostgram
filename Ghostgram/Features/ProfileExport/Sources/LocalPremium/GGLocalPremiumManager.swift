import Foundation
import Postbox
import SwiftSignalKit
import TelegramCore
import AccountContext
import GGCore
import GGHooks

public struct GGLocalPremiumSnapshotData: Codable, Equatable {
    public var isPremium: Bool
    public var nameColorRaw: Int32?
    public var hadCollectibleNameColor: Bool?
    public var backgroundEmojiId: Int64?
    public var profileColorRaw: Int32?
    public var profileBackgroundEmojiId: Int64?
    public var emojiStatusFileId: Int64?
    public var emojiStatusExpiration: Int32?

    public init(
        isPremium: Bool = false,
        nameColorRaw: Int32? = nil,
        hadCollectibleNameColor: Bool? = nil,
        backgroundEmojiId: Int64? = nil,
        profileColorRaw: Int32? = nil,
        profileBackgroundEmojiId: Int64? = nil,
        emojiStatusFileId: Int64? = nil,
        emojiStatusExpiration: Int32? = nil
    ) {
        self.isPremium = isPremium
        self.nameColorRaw = nameColorRaw
        self.hadCollectibleNameColor = hadCollectibleNameColor
        self.backgroundEmojiId = backgroundEmojiId
        self.profileColorRaw = profileColorRaw
        self.profileBackgroundEmojiId = profileBackgroundEmojiId
        self.emojiStatusFileId = emojiStatusFileId
        self.emojiStatusExpiration = emojiStatusExpiration
    }
}

public enum GGLocalPremiumManager {
    private static let lock = NSLock()
    private static var activeAccounts = Set<GGAccountID>()

    /// Pure decision helper (tested on host): authentic server Premium is never stripped when toggling Local Premium off.
    public static func restoredIsPremium(serverSnapshotIsPremium: Bool) -> Bool {
        return serverSnapshotIsPremium
    }

    public static func snapshot(from user: TelegramUser) -> GGLocalPremiumSnapshotData {
        var nameColorRaw: Int32? = nil
        var hadCollectibleNameColor = false
        if case let .preset(color)? = user.nameColor {
            nameColorRaw = color.rawValue
        } else if case .collectible? = user.nameColor {
            hadCollectibleNameColor = true
        }
        var emojiFileId: Int64? = nil
        var emojiExpiration: Int32? = nil
        if let status = user.emojiStatus, case let .emoji(fileId) = status.content {
            emojiFileId = fileId
            emojiExpiration = status.expirationDate
        }
        return GGLocalPremiumSnapshotData(
            isPremium: user.flags.contains(.isPremium),
            nameColorRaw: nameColorRaw,
            hadCollectibleNameColor: hadCollectibleNameColor,
            backgroundEmojiId: user.backgroundEmojiId,
            profileColorRaw: user.profileColor?.rawValue,
            profileBackgroundEmojiId: user.profileBackgroundEmojiId,
            emojiStatusFileId: emojiFileId,
            emojiStatusExpiration: emojiExpiration
        )
    }

    private static func saveSnapshot(_ snapshot: GGLocalPremiumSnapshotData, for account: GGAccountID) {
        guard let data = try? JSONEncoder().encode(snapshot),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        GGLocalPremiumSettings.serverSnapshot.set(json, for: account)
    }

    private static func loadSnapshot(for account: GGAccountID) -> GGLocalPremiumSnapshotData? {
        let json = GGLocalPremiumSettings.serverSnapshot.value(for: account)
        guard !json.isEmpty, let data = json.data(using: .utf8) else {
            return nil
        }
        return try? JSONDecoder().decode(GGLocalPremiumSnapshotData.self, from: data)
    }

    public static func applyOverrides(to user: TelegramUser, account: GGAccountID) -> TelegramUser {
        guard GGLocalPremiumSettings.enabled.value(for: account) else {
            return user
        }
        var result = user
        if GGLocalPremiumSettings.badge.value(for: account), !result.flags.contains(.isPremium) {
            var flags = result.flags
            flags.insert(.isPremium)
            result = result.withUpdatedFlags(flags)
        }
        if GGLocalPremiumSettings.customColorsEnabled.value(for: account) {
            let nameColorRaw = GGLocalPremiumSettings.nameColor.value(for: account)
            if nameColorRaw >= 0 {
                result = result.withUpdatedNameColor(.preset(PeerNameColor(rawValue: Int32(nameColorRaw))))
            }
            let replyEmoji = GGLocalPremiumSettings.replyEmojiId.value(for: account)
            if replyEmoji > 0 {
                result = result.withUpdatedBackgroundEmojiId(replyEmoji)
            }
            let profileColorRaw = GGLocalPremiumSettings.profileColor.value(for: account)
            if profileColorRaw >= 0 {
                result = result.withUpdatedProfileColor(PeerNameColor(rawValue: Int32(profileColorRaw)))
            }
            let profileEmoji = GGLocalPremiumSettings.profileEmojiId.value(for: account)
            if profileEmoji > 0 {
                result = result.withUpdatedProfileBackgroundEmojiId(profileEmoji)
            }
        }
        let emojiFileId = GGLocalPremiumSettings.emojiStatusFileId.value(for: account)
        if emojiFileId > 0 {
            let expiration = GGLocalPremiumSettings.emojiStatusExpiration.value(for: account)
            result = result.withUpdatedEmojiStatus(PeerEmojiStatus(content: .emoji(fileId: emojiFileId), expirationDate: expiration > 0 ? Int32(expiration) : nil))
        }
        return result
    }

    private static func withOptionalNameColor(_ user: TelegramUser, _ nameColor: PeerColor?) -> TelegramUser {
        return TelegramUser(
            id: user.id,
            accessHash: user.accessHash,
            firstName: user.firstName,
            lastName: user.lastName,
            username: user.username,
            phone: user.phone,
            photo: user.photo,
            botInfo: user.botInfo,
            restrictionInfo: user.restrictionInfo,
            flags: user.flags,
            emojiStatus: user.emojiStatus,
            usernames: user.usernames,
            storiesHidden: user.storiesHidden,
            nameColor: nameColor,
            backgroundEmojiId: user.backgroundEmojiId,
            profileColor: user.profileColor,
            profileBackgroundEmojiId: user.profileBackgroundEmojiId,
            subscriberCount: user.subscriberCount,
            verificationIconFileId: user.verificationIconFileId,
            linkedCommunityId: user.linkedCommunityId
        )
    }

    public static func restoreServerState(to user: TelegramUser, snapshot: GGLocalPremiumSnapshotData) -> TelegramUser {
        var flags = user.flags
        if GGLocalPremiumManager.restoredIsPremium(serverSnapshotIsPremium: snapshot.isPremium) {
            flags.insert(.isPremium)
        } else {
            flags.remove(.isPremium)
        }
        var result = user.withUpdatedFlags(flags)
        if let raw = snapshot.nameColorRaw {
            result = result.withUpdatedNameColor(.preset(PeerNameColor(rawValue: raw)))
        } else if snapshot.hadCollectibleNameColor != true {
            result = GGLocalPremiumManager.withOptionalNameColor(result, nil)
        }
        result = result.withUpdatedBackgroundEmojiId(snapshot.backgroundEmojiId)
        result = result.withUpdatedProfileColor(snapshot.profileColorRaw.map { PeerNameColor(rawValue: $0) })
        result = result.withUpdatedProfileBackgroundEmojiId(snapshot.profileBackgroundEmojiId)
        if let fileId = snapshot.emojiStatusFileId {
            result = result.withUpdatedEmojiStatus(PeerEmojiStatus(content: .emoji(fileId: fileId), expirationDate: snapshot.emojiStatusExpiration))
        } else {
            result = result.withUpdatedEmojiStatus(nil)
        }
        return result
    }

    public static func syncAccountPeer(context: AccountContext) {
        let account = context.account.id.gg
        let peerId = context.account.peerId
        let enabled = GGLocalPremiumSettings.enabled.value(for: account)
        let _ = context.account.postbox.transaction { transaction -> Void in
            guard let user = transaction.getPeer(peerId) as? TelegramUser else {
                return
            }
            if enabled {
                if GGLocalPremiumManager.loadSnapshot(for: account) == nil {
                    GGLocalPremiumManager.saveSnapshot(GGLocalPremiumManager.snapshot(from: user), for: account)
                }
                let updated = GGLocalPremiumManager.applyOverrides(to: user, account: account)
                if updated != user {
                    updatePeersCustom(transaction: transaction, peers: [updated], update: { _, updated in updated })
                }
            } else if let snapshot = GGLocalPremiumManager.loadSnapshot(for: account) {
                let restored = GGLocalPremiumManager.restoreServerState(to: user, snapshot: snapshot)
                updatePeersCustom(transaction: transaction, peers: [restored], update: { _, updated in updated })
            }
        }.start()
    }

    public static func isAnyAppIconsUnlocked() -> Bool {
        GGLocalPremiumManager.lock.lock()
        let accounts = Array(GGLocalPremiumManager.activeAccounts)
        GGLocalPremiumManager.lock.unlock()
        return accounts.contains { GGLocalPremiumSettings.enabled.value(for: $0) && GGLocalPremiumSettings.appIcons.value(for: $0) }
    }

    public static func isAnyTranslateUiUnlocked() -> Bool {
        GGLocalPremiumManager.lock.lock()
        let accounts = Array(GGLocalPremiumManager.activeAccounts)
        GGLocalPremiumManager.lock.unlock()
        return accounts.contains { GGLocalPremiumSettings.enabled.value(for: $0) && GGLocalPremiumSettings.translateUi.value(for: $0) }
    }

    static func register() {
        GGLocalPremiumSettings.declare()

        GGLocalPremiumHooks.unlocksAppIcons = {
            return GGLocalPremiumManager.isAnyAppIconsUnlocked()
        }
        GGLocalPremiumHooks.unlocksTranslateUi = {
            return GGLocalPremiumManager.isAnyTranslateUiUnlocked()
        }

        GGAccountHooks.accountWillStart.register({ startContext in
            let account = startContext.id.gg
            GGLocalPremiumManager.lock.lock()
            GGLocalPremiumManager.activeAccounts.insert(account)
            GGLocalPremiumManager.lock.unlock()
        }, order: 0)

        GGAccountHooks.accountWillBeRemoved.register({ accountId in
            let account = accountId.gg
            GGLocalPremiumManager.lock.lock()
            GGLocalPremiumManager.activeAccounts.remove(account)
            GGLocalPremiumManager.lock.unlock()
        }, order: 0)

        GGLocalPremiumHooks.transformAccountUser.register({ user, accountId in
            let account = accountId.gg
            GGLocalPremiumManager.saveSnapshot(GGLocalPremiumManager.snapshot(from: user), for: account)
            return GGLocalPremiumManager.applyOverrides(to: user, account: account)
        }, order: 0)

        GGLocalPremiumHooks.interceptSetEmojiStatus.register({ account, emojiStatus in
            let accountId = account.id.gg
            guard GGLocalPremiumSettings.enabled.value(for: accountId) else {
                return false
            }
            if let emojiStatus, case let .emoji(fileId) = emojiStatus.content {
                GGLocalPremiumSettings.emojiStatusFileId.set(fileId, for: accountId)
                GGLocalPremiumSettings.emojiStatusExpiration.set(Int(emojiStatus.expirationDate ?? 0), for: accountId)
            } else {
                GGLocalPremiumSettings.emojiStatusFileId.set(0, for: accountId)
                GGLocalPremiumSettings.emojiStatusExpiration.set(0, for: accountId)
            }
            let peerId = account.peerId
            let _ = account.postbox.transaction { transaction -> Void in
                guard let user = transaction.getPeer(peerId) as? TelegramUser else {
                    return
                }
                updatePeersCustom(transaction: transaction, peers: [user.withUpdatedEmojiStatus(emojiStatus)], update: { _, updated in updated })
            }.start()
            return true
        }, order: 0)

        GGLocalPremiumHooks.interceptUpdateNameColor.register({ account, nameColor, replyEmojiId, profileColor, profileEmojiId in
            let accountId = account.id.gg
            guard GGLocalPremiumSettings.enabled.value(for: accountId) else {
                return false
            }
            GGLocalPremiumSettings.customColorsEnabled.set(true, for: accountId)
            if case let .preset(color) = nameColor {
                GGLocalPremiumSettings.nameColor.set(Int(color.rawValue), for: accountId)
            }
            GGLocalPremiumSettings.replyEmojiId.set(replyEmojiId ?? 0, for: accountId)
            GGLocalPremiumSettings.profileColor.set(profileColor.map { Int($0.rawValue) } ?? -1, for: accountId)
            GGLocalPremiumSettings.profileEmojiId.set(profileEmojiId ?? 0, for: accountId)
            let peerId = account.peerId
            let _ = account.postbox.transaction { transaction -> Void in
                guard let user = transaction.getPeer(peerId) as? TelegramUser else {
                    return
                }
                let updated = user
                    .withUpdatedNameColor(nameColor)
                    .withUpdatedBackgroundEmojiId(replyEmojiId)
                    .withUpdatedProfileColor(profileColor)
                    .withUpdatedProfileBackgroundEmojiId(profileEmojiId)
                updatePeersCustom(transaction: transaction, peers: [updated], update: { _, updated in updated })
            }.start()
            return true
        }, order: 0)

        GGLocalPremiumMenu.register()
    }
}
