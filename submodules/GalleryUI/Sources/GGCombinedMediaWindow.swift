// Ghostgram native implementation of Swiftgram's combined media viewer.
// Design reference: Swiftgram/Telegram-iOS b460f1d8948e725331b34981cc2a563aeeae97fd,
// Swiftgram/SGGalleryUIExtensions/Sources/SGCombinedMediaViewer.swift.
// This pure helper has no UIKit/Postbox dependencies, so it can be tested on a host.
struct GGMediaWindow<Entry> {
    let entries: [Entry]
    let hasEarlier: Bool
    let hasLater: Bool
}

/// The two independently indexed histories have different coverage. Only the common
/// covered range can be safely paged; an exhausted side contributes no bound.
/// Keep a valid anchor and prefer the first source for duplicate IDs.
func ggMergeMediaWindows<Entry, Index: Comparable, ID: Hashable>(
    _ windows: [GGMediaWindow<Entry>], anchorIndex: Index, anchorId: ID,
    anchorEntry: Entry?, index: (Entry) -> Index, id: (Entry) -> ID
) -> GGMediaWindow<Entry> {
    var lower: Index?
    var upper: Index?
    var earlier = false
    var later = false
    for window in windows {
        if window.hasEarlier {
            let boundary = window.entries.first.map(index) ?? anchorIndex
            lower = lower.map { max($0, boundary) } ?? boundary
            earlier = true
        }
        if window.hasLater {
            let boundary = window.entries.last.map(index) ?? anchorIndex
            upper = upper.map { min($0, boundary) } ?? boundary
            later = true
        }
    }
    var seen = Set<ID>()
    var result: [Entry] = []
    for window in windows {
        for entry in window.entries {
            let entryId = id(entry)
            if entryId != anchorId {
                if let lower, index(entry) < lower { earlier = true; continue }
                if let upper, index(entry) > upper { later = true; continue }
            }
            if seen.insert(entryId).inserted { result.append(entry) }
        }
    }
    if let anchorEntry, id(anchorEntry) == anchorId, seen.insert(anchorId).inserted {
        result.append(anchorEntry)
    }
    result.sort { index($0) < index($1) }
    return GGMediaWindow(entries: result, hasEarlier: earlier, hasLater: later)
}
