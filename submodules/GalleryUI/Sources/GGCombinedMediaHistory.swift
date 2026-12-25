import AccountContext
import SwiftSignalKit
import TelegramCore

/// Preserve the chat location, saved-message custom tag and namespaces for both
/// independent indexes. Never combine a loaded snapshot with a still-loading one.
func ggCombinedMediaHistory(context: AccountContext, location: EngineChatLocationInput,
                            anchor: EngineMessage.Index, namespaces: EngineMessageIdNamespaces,
                            tag: EngineHistoryViewInputTag) -> Signal<GGMediaWindow<EngineRawMessageHistoryEntry>, NoError> {
    func history(_ mediaTag: EngineMessage.Tags) -> Signal<EngineRawMessageHistoryView, NoError> {
        let input: EngineHistoryViewInputTag
        switch tag {
        case .tag: input = .tag(mediaTag)
        case let .customTag(customTag, _): input = .customTag(customTag, mediaTag)
        }
        return context.engine.messages.galleryHistoryWindow(location: location, anchor: anchor, namespaces: namespaces, tag: input)
    }
    let anchorMessage = context.engine.data.subscribe(TelegramEngine.EngineData.Item.Messages.Message(id: anchor.id))
    |> map { $0?._asMessage() }
    return combineLatest(history(.photoOrVideo), history(.gif), anchorMessage)
    |> filter { photos, gifs, _ in
        [photos, gifs].allSatisfy { !$0.isLoading && !$0.isAnchorOnlyWhileLoading && !$0.isLoadingEarlier && !$0.holeEarlier && !$0.holeLater }
    }
    |> map { photos, gifs, message in
        func galleryEntry(_ entry: EngineRawMessageHistoryEntry) -> EngineRawMessageHistoryEntry {
            // Neither tag's position/count represents the combined gallery.
            EngineRawMessageHistoryEntry(message: entry.message, isRead: entry.isRead, location: nil,
                                         monthLocation: nil, attributes: entry.attributes)
        }
        let windows = [photos, gifs].map { view in
            GGMediaWindow(entries: view.entries.map(galleryEntry), hasEarlier: view.earlierId != nil,
                          hasLater: view.laterId != nil)
        }
        let fallback = message.flatMap { message -> EngineRawMessageHistoryEntry? in
            guard namespaces.contains(message.id.namespace) else { return nil }
            return EngineRawMessageHistoryEntry(message: message, isRead: false, location: nil, monthLocation: nil,
                                                attributes: EngineRawMutableMessageHistoryEntryAttributes(authorIsContact: false))
        }
        let merged = ggMergeMediaWindows(windows, anchorIndex: anchor, anchorId: anchor.id,
                                         anchorEntry: fallback, index: { $0.index }, id: { $0.message.id })
        // Do not widen view-once/secret media access when combining the indexes.
        return GGMediaWindow(entries: merged.entries.filter {
            !$0.message.containsSecretMedia && $0.message.id.peerId.namespace != Namespaces.Peer.SecretChat
        }, hasEarlier: merged.hasEarlier, hasLater: merged.hasLater)
    }
}
