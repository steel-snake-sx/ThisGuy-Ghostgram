import Foundation
import Display
import SwiftSignalKit
import AccountContext
import GGCore
import GGSettingsUI
import GGFeaturesShared

final class GhostTimedSession {
    static let shared = GhostTimedSession()

    private var timer: SwiftSignalKit.Timer?

    func remainingMinutes(account: GGAccountID, now: TimeInterval = Date().timeIntervalSince1970) -> Int? {
        let until = GGGhostSettings.timedUntil.value(for: account)
        guard until > now else {
            return nil
        }
        return max(1, Int(ceil((until - now) / 60.0)))
    }

    func start(durationMinutes: Int, account: GGAccountID) {
        let until = Date().timeIntervalSince1970 + TimeInterval(durationMinutes * 60)
        GGGhostSettings.timedUntil.set(until, for: account)
        GGGhostSettings.isEnabled.set(true, for: account)
        self.scheduleCheck()
    }

    func cancel(account: GGAccountID, disableGhost: Bool = true) {
        GGGhostSettings.timedUntil.set(0.0, for: account)
        if disableGhost {
            GGGhostSettings.isEnabled.set(false, for: account)
        }
        self.scheduleCheck()
    }

    func evaluateExpired(accounts: [GGAccountID]) {
        let now = Date().timeIntervalSince1970
        for account in accounts {
            let until = GGGhostSettings.timedUntil.value(for: account)
            if until > 0.0 && now >= until {
                GGGhostSettings.timedUntil.set(0.0, for: account)
                GGGhostSettings.isEnabled.set(false, for: account)
            }
        }
    }

    func scheduleCheck() {
        Queue.mainQueue().async { [weak self] in
            guard let self else { return }
            self.timer?.invalidate()
            self.timer = nil
            let accounts = GGGhostAccounts.shared.contexts.map { $0.account.id.gg }
            self.evaluateExpired(accounts: accounts)
            let now = Date().timeIntervalSince1970
            let nextDeadline = accounts
                .map { GGGhostSettings.timedUntil.value(for: $0) }
                .filter { $0 > now }
                .min()
            guard let deadline = nextDeadline else {
                return
            }
            let delay = max(1.0, min(60.0, deadline - now))
            let timer = SwiftSignalKit.Timer(timeout: delay, repeat: false, completion: { [weak self] in
                self?.scheduleCheck()
            }, queue: Queue.mainQueue())
            self.timer = timer
            timer.start()
        }
    }

    func presentSheet(menuContext: GGMenuContext) {
        let account = menuContext.accountID
        let presentationData = menuContext.presentationData
        let sheet = ActionSheetController(presentationData: presentationData)
        var items: [ActionSheetItem] = []
        if self.remainingMinutes(account: account) != nil {
            items.append(ActionSheetButtonItem(title: GGStrings.GhostMode.Timed.cancel, color: .destructive, action: { [weak self, weak sheet] in
                sheet?.dismissAnimated()
                self?.cancel(account: account)
            }))
        } else {
            for minutes in [15, 60, 240, 480] {
                let title = minutes < 60
                    ? GGStrings.GhostMode.Timed.minutes(count: minutes)
                    : GGStrings.GhostMode.Timed.hours(count: minutes / 60)
                items.append(ActionSheetButtonItem(title: title, color: .accent, action: { [weak self, weak sheet] in
                    sheet?.dismissAnimated()
                    self?.start(durationMinutes: minutes, account: account)
                }))
            }
        }
        sheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            ActionSheetItemGroup(items: [ActionSheetButtonItem(title: presentationData.strings.Common_Cancel, color: .accent, font: .bold, action: { [weak sheet] in
                sheet?.dismissAnimated()
            })])
        ])
        menuContext.present(sheet)
    }
}
