import Foundation
import UIKit
import BuildConfig
import Display
import SwiftSignalKit
import AccountContext
import ItemListUI
import AlertUI
import PresentationDataUtils
import GGCore

private enum GGTelegramApiEntry: ItemListNodeEntry {
    case statusHeader(String)
    case sourceRow(String, String)
    case apiIdMasked(String)
    case apiHashMasked(String)
    case unlockAction(String)
    case editHeader(String)
    case apiIdInput(String)
    case apiHashInput(String)
    case saveAction(String)
    case copyHeader(String)
    case copyApiId(String)
    case copyApiHash(String)
    case hideAction(String)
    case resetAction(String)
    case footer(String)

    var section: ItemListSectionId {
        switch self {
        case .statusHeader, .sourceRow, .apiIdMasked, .apiHashMasked, .unlockAction:
            return 0
        case .editHeader, .apiIdInput, .apiHashInput, .saveAction:
            return 1
        case .copyHeader, .copyApiId, .copyApiHash, .hideAction, .resetAction, .footer:
            return 2
        }
    }

    var stableId: Int {
        switch self {
        case .statusHeader: return 0
        case .sourceRow: return 1
        case .apiIdMasked: return 2
        case .apiHashMasked: return 3
        case .unlockAction: return 4
        case .editHeader: return 10
        case .apiIdInput: return 11
        case .apiHashInput: return 12
        case .saveAction: return 13
        case .copyHeader: return 20
        case .copyApiId: return 21
        case .copyApiHash: return 22
        case .hideAction: return 23
        case .resetAction: return 24
        case .footer: return 25
        }
    }

    static func <(lhs: GGTelegramApiEntry, rhs: GGTelegramApiEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! GGTelegramApiArguments
        switch self {
        case let .statusHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text.uppercased(), sectionId: self.section)
        case let .sourceRow(title, value):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: value, sectionId: self.section, style: .blocks, disclosureStyle: .none, action: nil)
        case let .apiIdMasked(value):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: "API ID", label: value, sectionId: self.section, style: .blocks, disclosureStyle: .none, action: nil)
        case let .apiHashMasked(value):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: "API Hash", label: value, sectionId: self.section, style: .blocks, disclosureStyle: .none, action: nil)
        case let .unlockAction(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .center, sectionId: self.section, style: .blocks, action: { args.unlock() })
        case let .editHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text.uppercased(), sectionId: self.section)
        case let .apiIdInput(text):
            return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(string: "API ID", font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: presentationData.theme.list.itemPrimaryTextColor), text: text, placeholder: "12345678", type: .number, spacing: 12.0, clearType: .always, sectionId: self.section, textUpdated: { args.updateApiId($0) }, action: {})
        case let .apiHashInput(text):
            return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(string: "API Hash", font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: presentationData.theme.list.itemPrimaryTextColor), text: text, placeholder: "32 hexadecimal characters", type: .regular(capitalization: false, autocorrection: false), spacing: 12.0, clearType: .always, sectionId: self.section, textUpdated: { args.updateApiHash($0) }, action: {})
        case let .saveAction(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .center, sectionId: self.section, style: .blocks, action: { args.save() })
        case let .copyHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text.uppercased(), sectionId: self.section)
        case let .copyApiId(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: { args.copyApiId() })
        case let .copyApiHash(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: { args.copyApiHash() })
        case let .hideAction(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .center, sectionId: self.section, style: .blocks, action: { args.hide() })
        case let .resetAction(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .destructive, alignment: .center, sectionId: self.section, style: .blocks, action: { args.reset() })
        case let .footer(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

private final class GGTelegramApiArguments {
    let unlock: () -> Void
    let updateApiId: (String) -> Void
    let updateApiHash: (String) -> Void
    let save: () -> Void
    let copyApiId: () -> Void
    let copyApiHash: () -> Void
    let hide: () -> Void
    let reset: () -> Void

    init(
        unlock: @escaping () -> Void,
        updateApiId: @escaping (String) -> Void,
        updateApiHash: @escaping (String) -> Void,
        save: @escaping () -> Void,
        copyApiId: @escaping () -> Void,
        copyApiHash: @escaping () -> Void,
        hide: @escaping () -> Void,
        reset: @escaping () -> Void
    ) {
        self.unlock = unlock
        self.updateApiId = updateApiId
        self.updateApiHash = updateApiHash
        self.save = save
        self.copyApiId = copyApiId
        self.copyApiHash = copyApiHash
        self.hide = hide
        self.reset = reset
    }
}

private struct GGTelegramApiState: Equatable {
    var hasCustom: Bool
    var unlocked: Bool
    var apiIdText: String
    var apiHashText: String
}

func ggMakeTelegramApiController(context: AccountContext) -> ViewController {
    let bundleId = Bundle.main.bundleIdentifier ?? ""
    let sharedPath = GGCore.environment?.appGroupPath
    weak var weakController: ViewController?

    let loadInitial: () -> GGTelegramApiState = {
        let config = BuildConfig(baseAppBundleId: bundleId)
        return GGTelegramApiState(
            hasCustom: BuildConfig.hasCustomApiCredentials(forBaseAppBundleId: bundleId),
            unlocked: false,
            apiIdText: String(config.apiId),
            apiHashText: config.apiHash
        )
    }

    let initial = loadInitial()
    let stateValue = Atomic<GGTelegramApiState>(value: initial)
    let statePromise = ValuePromise<GGTelegramApiState>(initial, ignoreRepeated: true)
    let updateState: ((inout GGTelegramApiState) -> Void) -> Void = { f in
        let next = stateValue.modify { current in
            var copy = current
            f(&copy)
            return copy
        }
        statePromise.set(next)
    }

    let showAlert: (String) -> Void = { message in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let alert = textAlertController(context: context, title: GGStrings.Security.Api.title, text: message, actions: [
            TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})
        ])
        weakController?.present(alert, in: .window(.root))
    }

    let observer = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
        let locked = loadInitial()
        updateState { $0 = locked }
    }

    let arguments = GGTelegramApiArguments(
        unlock: {
            GGLocalAuthGate.shared.authenticate(context: context, reason: GGStrings.Security.Api.authReason) { granted in
                if granted {
                    let config = BuildConfig(baseAppBundleId: bundleId)
                    updateState {
                        $0.hasCustom = BuildConfig.hasCustomApiCredentials(forBaseAppBundleId: bundleId)
                        $0.apiIdText = String(config.apiId)
                        $0.apiHashText = config.apiHash
                        $0.unlocked = true
                    }
                }
            }
        },
        updateApiId: { text in
            let digits = String(text.filter { $0.isASCII && $0.isNumber }.prefix(10))
            updateState { $0.apiIdText = digits }
        },
        updateApiHash: { text in
            let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            updateState { $0.apiHashText = String(cleaned.prefix(32)) }
        },
        save: {
            let state = stateValue.with { $0 }
            guard let parsedId = Int64(state.apiIdText), parsedId >= 1, parsedId <= Int64(Int32.max) else {
                showAlert(GGStrings.Security.Api.invalidInput)
                return
            }
            let hash = state.apiHashText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let validHash = hash.count == 32 && hash.utf8.allSatisfy { (48 ... 57).contains($0) || (97 ... 102).contains($0) }
            guard validHash else {
                showAlert(GGStrings.Security.Api.invalidInput)
                return
            }
            do {
                try BuildConfig.setCustomApiId(Int32(parsedId), apiHash: hash, baseAppBundleId: bundleId, sharedContainerPath: sharedPath)
                updateState {
                    $0.hasCustom = true
                    $0.apiIdText = String(parsedId)
                    $0.apiHashText = hash
                }
                weakController?.view.endEditing(true)
                showAlert(GGStrings.Security.Api.savedRestart)
            } catch {
                showAlert(GGStrings.Security.Api.invalidInput)
            }
        },
        copyApiId: {
            let value = stateValue.with { $0.apiIdText }
            UIPasteboard.general.string = value
            showAlert(GGStrings.Security.Api.copied)
        },
        copyApiHash: {
            let value = stateValue.with { $0.apiHashText }
            UIPasteboard.general.string = value
            showAlert(GGStrings.Security.Api.copied)
        },
        hide: {
            weakController?.view.endEditing(true)
            let locked = loadInitial()
            updateState { $0 = locked }
        },
        reset: {
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let alert = textAlertController(context: context, title: GGStrings.Security.Api.resetConfirmTitle, text: GGStrings.Security.Api.resetConfirmText, actions: [
                TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
                TextAlertAction(type: .destructiveAction, title: GGStrings.Security.Api.reset, action: {
                    _ = BuildConfig.clearCustomApiCredentials(baseAppBundleId: bundleId, sharedContainerPath: sharedPath)
                    let config = BuildConfig(baseAppBundleId: bundleId)
                    updateState {
                        $0.hasCustom = false
                        $0.apiIdText = String(config.apiId)
                        $0.apiHashText = config.apiHash
                    }
                    showAlert(GGStrings.Security.Api.savedRestart)
                })
            ])
            weakController?.present(alert, in: .window(.root))
        }
    )

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, statePromise.get(), GGLocalization.shared.languageCodeSignal)
    |> map { presentationData, state, _ -> (ItemListControllerState, (ItemListNodeState, GGTelegramApiArguments)) in
        var entries: [GGTelegramApiEntry] = [
            .statusHeader(GGStrings.Security.Api.statusHeader),
            .sourceRow(GGStrings.Security.Api.sourceLabel, state.hasCustom ? GGStrings.Security.Api.sourceCustom : "API not configured")
        ]
        if !state.unlocked {
            entries.append(.apiIdMasked("••••••••"))
            entries.append(.apiHashMasked("••••••••••••••••"))
            entries.append(.unlockAction(GGStrings.Security.Api.unlock))
        } else {
            entries.append(.editHeader(GGStrings.Security.Api.editHeader))
            entries.append(.apiIdInput(state.apiIdText))
            entries.append(.apiHashInput(state.apiHashText))
            entries.append(.saveAction(GGStrings.Security.Api.save))
            entries.append(.copyHeader(GGStrings.Security.Api.copyHeader))
            entries.append(.copyApiId(GGStrings.Security.Api.copyId))
            entries.append(.copyApiHash(GGStrings.Security.Api.copyHash))
            entries.append(.hideAction(GGStrings.Security.Api.hide))
            if state.hasCustom {
                entries.append(.resetAction(GGStrings.Security.Api.reset))
            }
        }
        entries.append(.footer(GGStrings.Security.Api.footer))
        let itemListPresentationData = ItemListPresentationData(presentationData)
        let controllerState = ItemListControllerState(presentationData: itemListPresentationData, title: .text(GGStrings.Security.Api.title), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back), animateChanges: false)
        let listState = ItemListNodeState(presentationData: itemListPresentationData, entries: entries, style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    controller.willDisappear = { _ in
        NotificationCenter.default.removeObserver(observer)
    }
    weakController = controller
    return controller
}
