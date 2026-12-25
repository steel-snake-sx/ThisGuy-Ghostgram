import Foundation
import UIKit
import Display
import SwiftSignalKit
import AccountContext
import ItemListUI
import PresentationDataUtils
import PromptUI
import GGCore
import GGSettingsUI
import GGFeaturesShared

enum GGLocalPremiumMenu {
    static let tabId = GGMenuTabID("more.localPremium")
    static let mainSection = GGMenuSectionID("more.localPremium.main")
    static let appearanceSection = GGMenuSectionID("more.localPremium.appearance")

    static func register() {
        GGMenuRegistry.register(
            tab: GGMenuTabDescriptor(
                id: GGLocalPremiumMenu.tabId,
                parent: .category(.more),
                title: { GGStrings.FakeGifts.LocalPremium.title },
                makeScreen: { context in
                    return ggMakeLocalPremiumController(context: context.context)
                },
                searchKeywords: { [GGStrings.FakeGifts.LocalPremium.keywords] }
            ),
            linkIn: .moreTabs,
            order: 250,
            subtitle: { GGStrings.FakeGifts.LocalPremium.subtitle },
            icon: .bundle("Chat/Context Menu/Stars"),
            label: { context in
                return GGLocalPremiumSettings.enabled.value(for: context.accountID) ? GGStrings.FakeGifts.LocalPremium.on : GGStrings.FakeGifts.LocalPremium.off
            }
        )
    }
}

private enum GGLocalPremiumEntry: ItemListNodeEntry {
    case masterToggle(Bool)
    case masterFooter(String)
    case featuresHeader(String)
    case badgeToggle(Bool)
    case appIconsToggle(Bool)
    case translateUiToggle(Bool)
    case hideAdsToggle(Bool)
    case appearanceHeader(String)
    case nameColor(String)
    case profileColor(String)
    case emojiStatus(String)
    case clearEmojiStatus
    case resetAppearance
    case appearanceFooter(String)

    var section: ItemListSectionId {
        switch self {
        case .masterToggle, .masterFooter:
            return 0
        case .featuresHeader, .badgeToggle, .appIconsToggle, .translateUiToggle, .hideAdsToggle:
            return 1
        case .appearanceHeader, .nameColor, .profileColor, .emojiStatus, .clearEmojiStatus, .resetAppearance, .appearanceFooter:
            return 2
        }
    }

    var stableId: Int {
        switch self {
        case .masterToggle: return 0
        case .masterFooter: return 1
        case .featuresHeader: return 10
        case .badgeToggle: return 11
        case .appIconsToggle: return 12
        case .translateUiToggle: return 13
        case .hideAdsToggle: return 14
        case .appearanceHeader: return 20
        case .nameColor: return 21
        case .profileColor: return 22
        case .emojiStatus: return 23
        case .clearEmojiStatus: return 24
        case .resetAppearance: return 25
        case .appearanceFooter: return 26
        }
    }

    static func <(lhs: GGLocalPremiumEntry, rhs: GGLocalPremiumEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! GGLocalPremiumArguments
        switch self {
        case let .masterToggle(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: GGStrings.FakeGifts.LocalPremium.enable, value: value, sectionId: self.section, style: .blocks, updated: { args.toggleMaster($0) })
        case let .masterFooter(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .featuresHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text.uppercased(), sectionId: self.section)
        case let .badgeToggle(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: GGStrings.FakeGifts.LocalPremium.badge, value: value, sectionId: self.section, style: .blocks, updated: { args.toggleBadge($0) })
        case let .appIconsToggle(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: GGStrings.FakeGifts.LocalPremium.appIcons, value: value, sectionId: self.section, style: .blocks, updated: { args.toggleAppIcons($0) })
        case let .translateUiToggle(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: GGStrings.FakeGifts.LocalPremium.translateUi, value: value, sectionId: self.section, style: .blocks, updated: { args.toggleTranslateUi($0) })
        case let .hideAdsToggle(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: GGStrings.FakeGifts.LocalPremium.hideAds, value: value, sectionId: self.section, style: .blocks, updated: { args.toggleHideAds($0) })
        case let .appearanceHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text.uppercased(), sectionId: self.section)
        case let .nameColor(label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: GGStrings.FakeGifts.LocalPremium.nameColor, label: label, sectionId: self.section, style: .blocks, action: { args.editNameColor() })
        case let .profileColor(label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: GGStrings.FakeGifts.LocalPremium.profileColor, label: label, sectionId: self.section, style: .blocks, action: { args.editProfileColor() })
        case let .emojiStatus(label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: GGStrings.FakeGifts.LocalPremium.emojiStatus, label: label, sectionId: self.section, style: .blocks, action: { args.editEmojiStatus() })
        case .clearEmojiStatus:
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: GGStrings.FakeGifts.LocalPremium.clearEmoji, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: { args.clearEmojiStatus() })
        case .resetAppearance:
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: GGStrings.FakeGifts.LocalPremium.resetAppearance, kind: .destructive, alignment: .center, sectionId: self.section, style: .blocks, action: { args.resetAppearance() })
        case let .appearanceFooter(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

private final class GGLocalPremiumArguments {
    let toggleMaster: (Bool) -> Void
    let toggleBadge: (Bool) -> Void
    let toggleAppIcons: (Bool) -> Void
    let toggleTranslateUi: (Bool) -> Void
    let toggleHideAds: (Bool) -> Void
    let editNameColor: () -> Void
    let editProfileColor: () -> Void
    let editEmojiStatus: () -> Void
    let clearEmojiStatus: () -> Void
    let resetAppearance: () -> Void

    init(
        toggleMaster: @escaping (Bool) -> Void,
        toggleBadge: @escaping (Bool) -> Void,
        toggleAppIcons: @escaping (Bool) -> Void,
        toggleTranslateUi: @escaping (Bool) -> Void,
        toggleHideAds: @escaping (Bool) -> Void,
        editNameColor: @escaping () -> Void,
        editProfileColor: @escaping () -> Void,
        editEmojiStatus: @escaping () -> Void,
        clearEmojiStatus: @escaping () -> Void,
        resetAppearance: @escaping () -> Void
    ) {
        self.toggleMaster = toggleMaster
        self.toggleBadge = toggleBadge
        self.toggleAppIcons = toggleAppIcons
        self.toggleTranslateUi = toggleTranslateUi
        self.toggleHideAds = toggleHideAds
        self.editNameColor = editNameColor
        self.editProfileColor = editProfileColor
        self.editEmojiStatus = editEmojiStatus
        self.clearEmojiStatus = clearEmojiStatus
        self.resetAppearance = resetAppearance
    }
}

func ggMakeLocalPremiumController(context: AccountContext) -> ViewController {
    let account = context.account.id.gg
    weak var weakController: ViewController?

    let promptColor: (String, Int, @escaping (Int) -> Void) -> Void = { title, current, apply in
        let value = current >= 0 ? String(current) : ""
        let controller = promptController(context: context, text: title, subtitle: GGStrings.FakeGifts.LocalPremium.colorPromptHint, value: value, placeholder: "0–20", characterLimit: 4, apply: { text in
            guard let text else { return }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                apply(-1)
            } else if let number = Int(trimmed), (0 ... 20).contains(number) {
                apply(number)
            }
        })
        weakController?.present(controller, in: .window(.root))
    }

    let arguments = GGLocalPremiumArguments(
        toggleMaster: { value in
            GGLocalPremiumSettings.enabled.set(value, for: account)
            GGLocalPremiumManager.syncAccountPeer(context: context)
        },
        toggleBadge: { value in
            GGLocalPremiumSettings.badge.set(value, for: account)
            GGLocalPremiumManager.syncAccountPeer(context: context)
        },
        toggleAppIcons: { value in
            GGLocalPremiumSettings.appIcons.set(value, for: account)
        },
        toggleTranslateUi: { value in
            GGLocalPremiumSettings.translateUi.set(value, for: account)
        },
        toggleHideAds: { value in
            GGMessagesSettings.blockAds.set(value)
        },
        editNameColor: {
            promptColor(GGStrings.FakeGifts.LocalPremium.nameColor, GGLocalPremiumSettings.nameColor.value(for: account)) { value in
                GGLocalPremiumSettings.nameColor.set(value, for: account)
                GGLocalPremiumSettings.customColorsEnabled.set(value >= 0 || GGLocalPremiumSettings.profileColor.value(for: account) >= 0, for: account)
                GGLocalPremiumManager.syncAccountPeer(context: context)
            }
        },
        editProfileColor: {
            promptColor(GGStrings.FakeGifts.LocalPremium.profileColor, GGLocalPremiumSettings.profileColor.value(for: account)) { value in
                GGLocalPremiumSettings.profileColor.set(value, for: account)
                GGLocalPremiumSettings.customColorsEnabled.set(value >= 0 || GGLocalPremiumSettings.nameColor.value(for: account) >= 0, for: account)
                GGLocalPremiumManager.syncAccountPeer(context: context)
            }
        },
        editEmojiStatus: {
            let current = GGLocalPremiumSettings.emojiStatusFileId.value(for: account)
            let controller = promptController(context: context, text: GGStrings.FakeGifts.LocalPremium.emojiStatus, subtitle: GGStrings.FakeGifts.LocalPremium.emojiPromptHint, value: current > 0 ? String(current) : "", placeholder: "5370869711888194012", characterLimit: 24, apply: { text in
                guard let text else { return }
                let digits = text.filter { $0.isASCII && $0.isNumber }
                let fileId = Int64(digits) ?? 0
                GGLocalPremiumSettings.emojiStatusFileId.set(fileId, for: account)
                GGLocalPremiumSettings.emojiStatusExpiration.set(0, for: account)
                GGLocalPremiumManager.syncAccountPeer(context: context)
            })
            weakController?.present(controller, in: .window(.root))
        },
        clearEmojiStatus: {
            GGLocalPremiumSettings.emojiStatusFileId.set(0, for: account)
            GGLocalPremiumSettings.emojiStatusExpiration.set(0, for: account)
            GGLocalPremiumManager.syncAccountPeer(context: context)
        },
        resetAppearance: {
            GGLocalPremiumSettings.customColorsEnabled.set(false, for: account)
            GGLocalPremiumSettings.nameColor.set(-1, for: account)
            GGLocalPremiumSettings.replyEmojiId.set(0, for: account)
            GGLocalPremiumSettings.profileColor.set(-1, for: account)
            GGLocalPremiumSettings.profileEmojiId.set(0, for: account)
            GGLocalPremiumSettings.emojiStatusFileId.set(0, for: account)
            GGLocalPremiumSettings.emojiStatusExpiration.set(0, for: account)
            GGLocalPremiumManager.syncAccountPeer(context: context)
        }
    )

    let settingsSignal = combineLatest(
        GGLocalPremiumSettings.enabled.signal(for: account),
        GGLocalPremiumSettings.badge.signal(for: account),
        GGLocalPremiumSettings.appIcons.signal(for: account),
        GGLocalPremiumSettings.translateUi.signal(for: account),
        GGMessagesSettings.blockAds.signal,
        GGLocalPremiumSettings.nameColor.signal(for: account),
        GGLocalPremiumSettings.profileColor.signal(for: account),
        GGLocalPremiumSettings.emojiStatusFileId.signal(for: account)
    )

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, settingsSignal, GGLocalization.shared.languageCodeSignal)
    |> map { presentationData, values, _ -> (ItemListControllerState, (ItemListNodeState, GGLocalPremiumArguments)) in
        let (enabled, badge, appIcons, translateUi, hideAds, nameColor, profileColor, emojiFileId) = values
        var entries: [GGLocalPremiumEntry] = [
            .masterToggle(enabled),
            .masterFooter(GGStrings.FakeGifts.LocalPremium.footer),
            .featuresHeader(GGStrings.FakeGifts.LocalPremium.featuresHeader),
            .badgeToggle(badge),
            .appIconsToggle(appIcons),
            .translateUiToggle(translateUi),
            .hideAdsToggle(hideAds),
            .appearanceHeader(GGStrings.FakeGifts.LocalPremium.appearanceHeader),
            .nameColor(nameColor >= 0 ? "#\(nameColor)" : GGStrings.FakeGifts.LocalPremium.defaultLabel),
            .profileColor(profileColor >= 0 ? "#\(profileColor)" : GGStrings.FakeGifts.LocalPremium.defaultLabel),
            .emojiStatus(emojiFileId > 0 ? String(emojiFileId) : GGStrings.FakeGifts.LocalPremium.defaultLabel)
        ]
        if emojiFileId > 0 {
            entries.append(.clearEmojiStatus)
        }
        entries.append(.resetAppearance)
        entries.append(.appearanceFooter(GGStrings.FakeGifts.LocalPremium.appearanceFooter))

        let itemListPresentationData = ItemListPresentationData(presentationData)
        let controllerState = ItemListControllerState(presentationData: itemListPresentationData, title: .text(GGStrings.FakeGifts.LocalPremium.title), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back), animateChanges: false)
        let listState = ItemListNodeState(presentationData: itemListPresentationData, entries: entries, style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    weakController = controller
    return controller
}
