import Foundation
import UIKit
import Display
import SwiftSignalKit
import AccountContext
import GGCore

func ggSpoofMakeDeviceController(context: AccountContext) -> ViewController {
    let account = context.account.id.gg
    weak var weakController: ViewController?

    let modelDraft = Atomic<String?>(value: nil)
    let systemDraft = Atomic<String?>(value: nil)
    let appDraft = Atomic<String?>(value: nil)
    let draftVersion = ValuePromise<Int>(0, ignoreRepeated: false)
    let bumpDraft: () -> Void = {
        draftVersion.set(Int.random(in: 1 ... Int.max))
    }

    let model = combineLatest(
        queue: .mainQueue(),
        GGNetworkSpoofSettings.deviceSpoofEnabled.signal(for: account),
        GGNetworkSpoofSettings.deviceSpoofPreset.signal(for: account),
        GGNetworkSpoofSettings.deviceSpoofCustomModel.signal(for: account),
        GGNetworkSpoofSettings.deviceSpoofCustomSystemVersion.signal(for: account),
        GGNetworkSpoofSettings.deviceSpoofCustomAppVersion.signal(for: account),
        draftVersion.get(),
        GGLocalization.shared.languageCodeSignal
    )
    |> map { enabled, presetId, customModel, customSystem, customApp, _, _ -> GGSpoofScreenModel in
        var screen = GGSpoofScreenModel(title: GGStrings.NetworkSpoof.Device.title)
        screen.sections.append([
            GGSpoofRow(id: "enabled", kind: .toggle(title: GGStrings.NetworkSpoof.Device.enable, value: enabled, enabled: true)),
            GGSpoofRow(id: "enabled.footer", kind: .footer(GGStrings.NetworkSpoof.Device.footer))
        ])
        screen.toggle["enabled"] = { value in
            GGNetworkSpoofSettings.deviceSpoofEnabled.set(value, for: account)
        }

        var presetRows: [GGSpoofRow] = [GGSpoofRow(id: "presets.header", kind: .header(GGStrings.NetworkSpoof.Device.presetsHeader))]
        for preset in GGDeviceSpoof.presets {
            let rowId = "preset.\(preset.id)"
            presetRows.append(GGSpoofRow(id: rowId, kind: .check(title: preset.model, label: preset.systemVersion, checked: presetId == preset.id)))
            screen.tap[rowId] = {
                GGNetworkSpoofSettings.deviceSpoofPreset.set(preset.id, for: account)
            }
        }
        presetRows.append(GGSpoofRow(id: "preset.custom", kind: .check(title: GGStrings.NetworkSpoof.Device.customPreset, label: "", checked: presetId == GGDeviceSpoof.customPresetId)))
        screen.tap["preset.custom"] = {
            GGNetworkSpoofSettings.deviceSpoofPreset.set(GGDeviceSpoof.customPresetId, for: account)
        }
        screen.sections.append(presetRows)

        let modelText = modelDraft.with { $0 } ?? customModel
        let systemText = systemDraft.with { $0 } ?? customSystem
        let appText = appDraft.with { $0 } ?? customApp
        var customRows: [GGSpoofRow] = [GGSpoofRow(id: "custom.header", kind: .header(GGStrings.NetworkSpoof.Device.customHeader))]
        if presetId == GGDeviceSpoof.customPresetId {
            customRows.append(GGSpoofRow(id: "custom.model", kind: .input(text: modelText, placeholder: GGStrings.NetworkSpoof.Device.modelPlaceholder)))
            customRows.append(GGSpoofRow(id: "custom.system", kind: .input(text: systemText, placeholder: GGStrings.NetworkSpoof.Device.systemPlaceholder)))
        }
        customRows.append(GGSpoofRow(id: "custom.app", kind: .input(text: appText, placeholder: GGStrings.NetworkSpoof.Device.appPlaceholder)))
        customRows.append(GGSpoofRow(id: "custom.footer", kind: .footer(GGStrings.NetworkSpoof.Device.restartFooter)))
        screen.sections.append(customRows)

        screen.text["custom.model"] = { text in
            let _ = modelDraft.swap(text)
            bumpDraft()
        }
        screen.text["custom.system"] = { text in
            let _ = systemDraft.swap(text)
            bumpDraft()
        }
        screen.text["custom.app"] = { text in
            let _ = appDraft.swap(text)
            bumpDraft()
        }

        let hasDraft = modelDraft.with { $0 != nil } || systemDraft.with { $0 != nil } || appDraft.with { $0 != nil }
        if hasDraft {
            screen.rightButton = (GGStrings.NetworkSpoof.done, {
                if let value = modelDraft.swap(nil) {
                    GGNetworkSpoofSettings.deviceSpoofCustomModel.set(GGDeviceSpoof.sanitize(value, limit: 64), for: account)
                }
                if let value = systemDraft.swap(nil) {
                    GGNetworkSpoofSettings.deviceSpoofCustomSystemVersion.set(GGDeviceSpoof.sanitize(value, limit: 32), for: account)
                }
                if let value = appDraft.swap(nil) {
                    GGNetworkSpoofSettings.deviceSpoofCustomAppVersion.set(GGDeviceSpoof.sanitize(value, limit: 32), for: account)
                }
                bumpDraft()
                weakController?.view.endEditing(true)
            })
        }
        return screen
    }

    let controller = ggSpoofMakeListController(context: context, model: model)
    weakController = controller
    return controller
}
