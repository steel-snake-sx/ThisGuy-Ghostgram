// Compiled into TelegramCore (filegroup //Ghostgram/GGHooks:TelegramCoreHookSources).
// Local Premium projection hooks: records authentic server-side Premium status and appearance
// before local overrides are applied, intercepts server setters for non-paid accounts, and keeps
// server-validated features (transcription, chat translation, 2 GB upload cap) on the real flag.

import Foundation
import Postbox
import SwiftSignalKit
import GGCore

public enum GGLocalPremiumHooks {
    /// Called from `UpdatePeers.swift` whenever the account's own `TelegramUser` arrives from the server.
    /// The handler MUST record the authentic server snapshot before applying local visual overrides.
    public static let transformAccountUser = GGHookPoint<(TelegramUser, AccountRecordId) -> TelegramUser>("localPremium.transformAccountUser")

    /// Called from `_internal_setAccountEmojiStatus`. Return `true` if handled locally (no server RPC).
    public static let interceptSetEmojiStatus = GGHookPoint<(Account, PeerEmojiStatus?) -> Bool>("localPremium.interceptSetEmojiStatus")

    /// Called from `_internal_updateNameColorAndEmoji`. Return `true` if handled locally (no server RPC).
    public static let interceptUpdateNameColor = GGHookPoint<(Account, PeerColor, Int64?, PeerNameColor?, Int64?) -> Bool>("localPremium.interceptUpdateNameColor")

    /// Global flag provider for whether Premium app icons are locally unlocked.
    public static var unlocksAppIcons: () -> Bool = { false }

    /// Global flag provider for whether entire-chat translate UI switch is locally unlocked.
    public static var unlocksTranslateUi: () -> Bool = { false }

    private static let realPremiumByPeerId = Atomic<[PeerId: Bool]>(value: [:])

    public static func recordRealServerPremium(_ isPremium: Bool, accountPeerId: PeerId) {
        let _ = GGLocalPremiumHooks.realPremiumByPeerId.modify { current in
            var copy = current
            copy[accountPeerId] = isPremium
            return copy
        }
    }

    /// Returns the authentic server-side Premium state when known; falls back to `fallback` before first sync.
    public static func hasRealServerPremium(accountPeerId: PeerId, fallback: Bool) -> Bool {
        return GGLocalPremiumHooks.realPremiumByPeerId.with { $0[accountPeerId] } ?? fallback
    }

    /// Pure helper used by `UpdatePeers.swift`: records the authentic server flag and runs feature transforms.
    static func applyAccountUserProjection(_ user: TelegramUser, accountPeerId: PeerId) -> TelegramUser {
        guard user.id == accountPeerId else {
            return user
        }
        GGLocalPremiumHooks.recordRealServerPremium(user.flags.contains(.isPremium), accountPeerId: accountPeerId)
        guard !GGLocalPremiumHooks.transformAccountUser.isEmpty,
              let accountId = GGAccountHooks.accountId(forAccountPeerId: accountPeerId) else {
            return user
        }
        var current = user
        for handler in GGLocalPremiumHooks.transformAccountUser.handlers {
            current = handler(current, accountId)
        }
        return current
    }
}
