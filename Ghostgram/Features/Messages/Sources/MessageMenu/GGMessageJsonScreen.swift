import Foundation
import UIKit
import Display
import Postbox
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ItemListUI
import UndoUI
import GGCore

func ggFormatMessageJson(_ message: Message) -> String {
    var root: [String: Any] = [
        "id": message.id.id,
        "namespace": message.id.namespace,
        "peerId": message.id.peerId.id._internalGetInt64Value(),
        "timestamp": message.timestamp,
        "isoDate": ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: TimeInterval(message.timestamp))),
        "text": message.text,
        "flags": message.flags.rawValue
    ]
    if let author = message.author {
        var authorInfo: [String: Any] = [
            "id": author.id.id._internalGetInt64Value(),
            "debugName": author.debugDisplayTitle
        ]
        if let user = author as? TelegramUser, let username = user.username {
            authorInfo["username"] = username
        }
        root["author"] = authorInfo
    }
    if let threadId = message.threadId {
        root["threadId"] = threadId
    }
    if let groupingKey = message.groupingKey {
        root["groupingKey"] = groupingKey
    }
    if let forward = message.forwardInfo {
        var info: [String: Any] = ["date": forward.date]
        if let author = forward.author {
            info["authorId"] = author.id.id._internalGetInt64Value()
        }
        if let signature = forward.authorSignature {
            info["signature"] = signature
        }
        root["forwardInfo"] = info
    }
    var mediaSummary: [[String: Any]] = []
    for item in message.media {
        if let file = item as? TelegramMediaFile {
            var entry: [String: Any] = [
                "type": "file",
                "fileId": file.fileId.id,
                "mimeType": file.mimeType
            ]
            if let size = file.size {
                entry["size"] = size
            }
            if let name = file.fileName {
                entry["fileName"] = name
            }
            if let dims = file.dimensions {
                entry["width"] = dims.width
                entry["height"] = dims.height
            }
            mediaSummary.append(entry)
        } else if let image = item as? TelegramMediaImage {
            mediaSummary.append([
                "type": "photo",
                "imageId": image.imageId.id,
                "representations": image.representations.count
            ])
        } else {
            mediaSummary.append(["type": String(describing: type(of: item))])
        }
    }
    if !mediaSummary.isEmpty {
        root["media"] = mediaSummary
    }
    for attr in message.attributes {
        if let edit = attr as? EditedMessageAttribute {
            root["editDate"] = edit.date
        } else if let views = attr as? ViewCountMessageAttribute {
            root["views"] = views.count
        } else if let forwards = attr as? ForwardCountMessageAttribute {
            root["forwards"] = forwards.count
        } else if let reply = attr as? ReplyMessageAttribute {
            root["replyToMessageId"] = reply.messageId.id
        } else if let entities = attr as? TextEntitiesMessageAttribute {
            root["entitiesCount"] = entities.entities.count
        }
    }
    guard let data = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys]),
          let text = String(data: data, encoding: .utf8) else {
        return "{}"
    }
    return text
}

private enum GGMessageJsonEntry: ItemListNodeEntry {
    case copyAction
    case jsonText(String)

    var section: ItemListSectionId {
        switch self {
        case .copyAction: return 0
        case .jsonText: return 1
        }
    }

    var stableId: Int {
        switch self {
        case .copyAction: return 0
        case .jsonText: return 1
        }
    }

    static func <(lhs: GGMessageJsonEntry, rhs: GGMessageJsonEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let copy = arguments as! () -> Void
        switch self {
        case .copyAction:
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: GGStrings.MessageMenu.Json.copy, kind: .generic, alignment: .center, sectionId: self.section, style: .blocks, action: copy)
        case let .jsonText(text):
            return ItemListMultilineTextItem(presentationData: presentationData, text: text, enabledEntityTypes: [], sectionId: self.section, style: .blocks)
        }
    }
}

func ggMakeMessageJsonController(context: AccountContext, message: Message) -> ViewController {
    let json = ggFormatMessageJson(message)
    let copy: () -> Void = {
        UIPasteboard.general.string = json
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        context.sharedContext.mainWindow?.present(UndoOverlayController(presentationData: presentationData, content: .copy(text: GGStrings.MessageMenu.Json.copied), elevatedLayout: false, action: { _ in false }), on: .root)
    }
    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, GGLocalization.shared.languageCodeSignal)
    |> map { presentationData, _ -> (ItemListControllerState, (ItemListNodeState, () -> Void)) in
        let itemListPresentationData = ItemListPresentationData(presentationData)
        let controllerState = ItemListControllerState(presentationData: itemListPresentationData, title: .text(GGStrings.MessageMenu.Json.title), leftNavigationButton: nil, rightNavigationButton: ItemListNavigationButton(content: .text(GGStrings.MessageMenu.Json.copy), style: .regular, enabled: true, action: copy), backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back), animateChanges: false)
        let entries: [GGMessageJsonEntry] = [.copyAction, .jsonText(json)]
        let listState = ItemListNodeState(presentationData: itemListPresentationData, entries: entries, style: .blocks, animateChanges: false)
        return (controllerState, (listState, copy))
    }
    return ItemListController(context: context, state: signal)
}
