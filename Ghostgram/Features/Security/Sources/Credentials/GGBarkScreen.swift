import Foundation
import UIKit
import Display
import SwiftSignalKit
import AccountContext
import ItemListUI
import AlertUI
import PresentationDataUtils
import GGCore

private enum GGBarkEntry: ItemListNodeEntry {
    case routingToggle(Bool)
    case routingFooter(String)
    case statusHeader(String)
    case statusServer(String, String)
    case statusKey(String, String)
    case unlockAction(String)
    case configHeader(String)
    case serverInput(String)
    case keyInput(String)
    case encryptionToggle(Bool)
    case encryptionKeyInput(String)
    case generateEncryptionKey(String)
    case saveAction(String)
    case testPush(String, Bool)
    case actionsHeader(String)
    case copyBarkUrl(String)
    case copyDeviceKey(String)
    case copyBridgeJson(String)
    case hideAction(String)
    case clearAction(String)
    case footer(String)

    var section: ItemListSectionId {
        switch self {
        case .routingToggle, .routingFooter:
            return 0
        case .statusHeader, .statusServer, .statusKey, .unlockAction:
            return 1
        case .configHeader, .serverInput, .keyInput, .encryptionToggle, .encryptionKeyInput, .generateEncryptionKey, .saveAction, .testPush:
            return 2
        case .actionsHeader, .copyBarkUrl, .copyDeviceKey, .copyBridgeJson, .hideAction, .clearAction, .footer:
            return 3
        }
    }

    var stableId: Int {
        switch self {
        case .routingToggle: return 0
        case .routingFooter: return 1
        case .statusHeader: return 10
        case .statusServer: return 11
        case .statusKey: return 12
        case .unlockAction: return 13
        case .configHeader: return 20
        case .serverInput: return 21
        case .keyInput: return 22
        case .encryptionToggle: return 23
        case .encryptionKeyInput: return 24
        case .generateEncryptionKey: return 25
        case .saveAction: return 26
        case .testPush: return 27
        case .actionsHeader: return 30
        case .copyBarkUrl: return 31
        case .copyDeviceKey: return 32
        case .copyBridgeJson: return 33
        case .hideAction: return 34
        case .clearAction: return 35
        case .footer: return 36
        }
    }

    static func <(lhs: GGBarkEntry, rhs: GGBarkEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! GGBarkArguments
        switch self {
        case let .routingToggle(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: GGStrings.Security.Bark.routingToggle, value: value, sectionId: self.section, style: .blocks, updated: { args.toggleRouting($0) })
        case let .routingFooter(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .statusHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text.uppercased(), sectionId: self.section)
        case let .statusServer(title, value):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: value, sectionId: self.section, style: .blocks, disclosureStyle: .none, action: nil)
        case let .statusKey(title, value):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: value, sectionId: self.section, style: .blocks, disclosureStyle: .none, action: nil)
        case let .unlockAction(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .center, sectionId: self.section, style: .blocks, action: { args.unlock() })
        case let .configHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text.uppercased(), sectionId: self.section)
        case let .serverInput(text):
            return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(string: GGStrings.Security.Bark.serverLabel, font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: presentationData.theme.list.itemPrimaryTextColor), text: text, placeholder: GGBarkConfig.defaultServerUrl, type: .regular(capitalization: false, autocorrection: false), clearType: .always, sectionId: self.section, textUpdated: { args.updateServer($0) }, action: {})
        case let .keyInput(text):
            return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(string: GGStrings.Security.Bark.keyLabel, font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: presentationData.theme.list.itemPrimaryTextColor), text: text, placeholder: GGStrings.Security.Bark.keyPlaceholder, type: .regular(capitalization: false, autocorrection: false), clearType: .always, sectionId: self.section, textUpdated: { args.updateKey($0) }, action: {})
        case let .encryptionToggle(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: GGStrings.Security.Bark.encryptionToggle, value: value, sectionId: self.section, style: .blocks, updated: { args.toggleEncryption($0) })
        case let .encryptionKeyInput(text):
            return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(string: GGStrings.Security.Bark.encryptionKeyLabel, font: Font.regular(presentationData.fontSize.itemListBaseFontSize), textColor: presentationData.theme.list.itemPrimaryTextColor), text: text, placeholder: GGStrings.Security.Bark.encryptionKeyPlaceholder, type: .regular(capitalization: false, autocorrection: false), clearType: .always, sectionId: self.section, textUpdated: { args.updateEncryptionKey($0) }, action: {})
        case let .generateEncryptionKey(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: { args.generateKey() })
        case let .saveAction(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .center, sectionId: self.section, style: .blocks, action: { args.save() })
        case let .testPush(title, enabled):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: enabled ? .generic : .disabled, alignment: .center, sectionId: self.section, style: .blocks, action: { if enabled { args.sendTest() } })
        case let .actionsHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text.uppercased(), sectionId: self.section)
        case let .copyBarkUrl(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: { args.copyUrl() })
        case let .copyDeviceKey(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: { args.copyKey() })
        case let .copyBridgeJson(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: { args.copyBridgeJson() })
        case let .hideAction(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .center, sectionId: self.section, style: .blocks, action: { args.hide() })
        case let .clearAction(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .destructive, alignment: .center, sectionId: self.section, style: .blocks, action: { args.clear() })
        case let .footer(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

private final class GGBarkArguments {
    let toggleRouting: (Bool) -> Void
    let unlock: () -> Void
    let updateServer: (String) -> Void
    let updateKey: (String) -> Void
    let toggleEncryption: (Bool) -> Void
    let updateEncryptionKey: (String) -> Void
    let generateKey: () -> Void
    let save: () -> Void
    let sendTest: () -> Void
    let copyUrl: () -> Void
    let copyKey: () -> Void
    let copyBridgeJson: () -> Void
    let hide: () -> Void
    let clear: () -> Void

    init(
        toggleRouting: @escaping (Bool) -> Void,
        unlock: @escaping () -> Void,
        updateServer: @escaping (String) -> Void,
        updateKey: @escaping (String) -> Void,
        toggleEncryption: @escaping (Bool) -> Void,
        updateEncryptionKey: @escaping (String) -> Void,
        generateKey: @escaping () -> Void,
        save: @escaping () -> Void,
        sendTest: @escaping () -> Void,
        copyUrl: @escaping () -> Void,
        copyKey: @escaping () -> Void,
        copyBridgeJson: @escaping () -> Void,
        hide: @escaping () -> Void,
        clear: @escaping () -> Void
    ) {
        self.toggleRouting = toggleRouting
        self.unlock = unlock
        self.updateServer = updateServer
        self.updateKey = updateKey
        self.toggleEncryption = toggleEncryption
        self.updateEncryptionKey = updateEncryptionKey
        self.generateKey = generateKey
        self.save = save
        self.sendTest = sendTest
        self.copyUrl = copyUrl
        self.copyKey = copyKey
        self.copyBridgeJson = copyBridgeJson
        self.hide = hide
        self.clear = clear
    }
}

private struct GGBarkScreenState: Equatable {
    var config: GGBarkConfig
    var unlocked: Bool = false
    var sendingTest: Bool = false
}

func ggMakeBarkSettingsController(context: AccountContext) -> ViewController {
    weak var weakController: ViewController?
    let initial = GGBarkScreenState(config: GGBarkStore.shared.current(), unlocked: false, sendingTest: false)
    let stateValue = Atomic<GGBarkScreenState>(value: initial)
    let statePromise = ValuePromise<GGBarkScreenState>(initial, ignoreRepeated: true)

    let updateState: ((inout GGBarkScreenState) -> Void) -> Void = { f in
        let next = stateValue.modify { current in
            var copy = current
            f(&copy)
            return copy
        }
        statePromise.set(next)
    }

    let showAlert: (String) -> Void = { message in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let alert = textAlertController(context: context, title: GGStrings.Security.Bark.title, text: message, actions: [
            TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})
        ])
        weakController?.present(alert, in: .window(.root))
    }

    let observer = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
        updateState { state in
            state.unlocked = false
            state.config = GGBarkStore.shared.current()
        }
    }

    let arguments = GGBarkArguments(
        toggleRouting: { enabled in
            var current = GGBarkStore.shared.current()
            current.routingEnabled = enabled
            try? GGBarkStore.shared.save(current)
            updateState { $0.config.routingEnabled = enabled }
        },
        unlock: {
            GGLocalAuthGate.shared.authenticate(context: context, reason: GGStrings.Security.Bark.authReason) { granted in
                if granted {
                    updateState {
                        $0.config = GGBarkStore.shared.current()
                        $0.unlocked = true
                    }
                }
            }
        },
        updateServer: { text in
            updateState { $0.config.serverUrl = text }
        },
        updateKey: { text in
            let currentServer = stateValue.with { $0.config.serverUrl }
            if let parsed = GGBarkConfig.parseDeviceKeyInput(text, fallbackServerUrl: currentServer) {
                updateState {
                    $0.config.serverUrl = parsed.serverUrl
                    $0.config.deviceKey = parsed.deviceKey
                }
            } else {
                updateState { $0.config.deviceKey = text }
            }
        },
        toggleEncryption: { enabled in
            updateState {
                $0.config.encryptionEnabled = enabled
                if enabled && $0.config.encryptionKey.isEmpty {
                    $0.config.encryptionKey = GGBarkConfig.generateAsciiKey(length: 32)
                }
            }
        },
        updateEncryptionKey: { text in
            updateState { $0.config.encryptionKey = text }
        },
        generateKey: {
            let key = GGBarkConfig.generateAsciiKey(length: 32)
            updateState { $0.config.encryptionKey = key }
        },
        save: {
            let draft = stateValue.with { $0.config }
            do {
                try GGBarkStore.shared.save(draft)
                updateState { $0.config = GGBarkStore.shared.current() }
                weakController?.view.endEditing(true)
                showAlert(GGStrings.Security.Bark.saved)
            } catch GGBarkError.invalidServerUrl {
                showAlert(GGStrings.Security.Bark.errorServer)
            } catch GGBarkError.invalidDeviceKey {
                showAlert(GGStrings.Security.Bark.errorKey)
            } catch GGBarkError.invalidEncryptionKey {
                showAlert(GGStrings.Security.Bark.errorEncryptionKey)
            } catch {
                showAlert(GGStrings.Security.Bark.errorSave)
            }
        },
        sendTest: {
            let draft = stateValue.with { $0.config }
            do {
                try GGBarkStore.shared.save(draft)
            } catch {
                showAlert(GGStrings.Security.Bark.errorKey)
                return
            }
            updateState { $0.sendingTest = true }
            let peerId = context.account.peerId.id._internalGetInt64Value()
            GGBarkStore.shared.sendTestPush(accountPeerId: peerId, title: "Ghostgram · Bark", body: GGStrings.Security.Bark.testBody) { result in
                updateState { $0.sendingTest = false }
                switch result {
                case .success:
                    showAlert(GGStrings.Security.Bark.testSuccess)
                case let .failure(error):
                    showAlert(GGStrings.Security.Bark.testFailed(error: error.localizedDescription))
                }
            }
        },
        copyUrl: {
            if let url = stateValue.with({ $0.config.shareableBarkUrl }) {
                UIPasteboard.general.string = url
                showAlert(GGStrings.Security.Bark.copied)
            } else {
                showAlert(GGStrings.Security.Bark.errorKey)
            }
        },
        copyKey: {
            let key = stateValue.with { $0.config.deviceKey }
            if GGBarkConfig.isValidDeviceKey(key) {
                UIPasteboard.general.string = key
                showAlert(GGStrings.Security.Bark.copied)
            } else {
                showAlert(GGStrings.Security.Bark.errorKey)
            }
        },
        copyBridgeJson: {
            let peerId = context.account.peerId.id._internalGetInt64Value()
            let config = stateValue.with { $0.config }
            if let json = config.bridgeConfigJson(accountPeerId: peerId, accountLabel: "Ghostgram") {
                UIPasteboard.general.string = json
                showAlert(GGStrings.Security.Bark.copied)
            } else {
                showAlert(GGStrings.Security.Bark.errorKey)
            }
        },
        hide: {
            weakController?.view.endEditing(true)
            updateState {
                $0.unlocked = false
                $0.config = GGBarkStore.shared.current()
            }
        },
        clear: {
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let alert = textAlertController(context: context, title: GGStrings.Security.Bark.clearConfirmTitle, text: GGStrings.Security.Bark.clearConfirmText, actions: [
                TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
                TextAlertAction(type: .destructiveAction, title: GGStrings.Security.Bark.clearAction, action: {
                    try? GGBarkStore.shared.clearSecrets()
                    updateState { $0.config = GGBarkStore.shared.current() }
                })
            ])
            weakController?.present(alert, in: .window(.root))
        }
    )

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, statePromise.get(), GGLocalization.shared.languageCodeSignal)
    |> map { presentationData, state, _ -> (ItemListControllerState, (ItemListNodeState, GGBarkArguments)) in
        var entries: [GGBarkEntry] = [
            .routingToggle(state.config.routingEnabled),
            .routingFooter(GGStrings.Security.Bark.routingFooter),
            .statusHeader(GGStrings.Security.Bark.statusHeader),
            .statusServer(GGStrings.Security.Bark.serverLabel, state.config.serverHost ?? "—"),
            .statusKey(GGStrings.Security.Bark.keyLabel, state.config.isConfigured ? "••••••••" : GGStrings.Security.Bark.notConfigured)
        ]
        if !state.unlocked {
            entries.append(.unlockAction(GGStrings.Security.Bark.unlock))
            entries.append(.footer(GGStrings.Security.Bark.footer))
        } else {
            entries.append(.configHeader(GGStrings.Security.Bark.configHeader))
            entries.append(.serverInput(state.config.serverUrl))
            entries.append(.keyInput(state.config.deviceKey))
            entries.append(.encryptionToggle(state.config.encryptionEnabled))
            if state.config.encryptionEnabled {
                entries.append(.encryptionKeyInput(state.config.encryptionKey))
                entries.append(.generateEncryptionKey(GGStrings.Security.Bark.generateKey))
            }
            entries.append(.saveAction(GGStrings.Security.Bark.save))
            entries.append(.testPush(state.sendingTest ? GGStrings.Security.Bark.testSending : GGStrings.Security.Bark.testAction, !state.sendingTest && state.config.isConfigured))
            entries.append(.actionsHeader(GGStrings.Security.Bark.actionsHeader))
            if state.config.isConfigured {
                entries.append(.copyBarkUrl(GGStrings.Security.Bark.copyUrl))
                entries.append(.copyDeviceKey(GGStrings.Security.Bark.copyKey))
                entries.append(.copyBridgeJson(GGStrings.Security.Bark.copyBridge))
            }
            entries.append(.hideAction(GGStrings.Security.Bark.hide))
            if state.config.isConfigured {
                entries.append(.clearAction(GGStrings.Security.Bark.clearAction))
            }
            entries.append(.footer(GGStrings.Security.Bark.footer))
        }
        let itemListPresentationData = ItemListPresentationData(presentationData)
        let controllerState = ItemListControllerState(presentationData: itemListPresentationData, title: .text(GGStrings.Security.Bark.title), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back), animateChanges: false)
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
