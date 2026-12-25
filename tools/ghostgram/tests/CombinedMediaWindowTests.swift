// Host tests use the exact GalleryUI helper, not a second model of it.
@main
struct CombinedMediaWindowTests {
    struct Entry: Equatable { let id: Int; let index: Int; let label: String }
    static func e(_ id: Int, _ index: Int? = nil, _ label: String = "") -> Entry { Entry(id: id, index: index ?? id, label: label) }
    static func w(_ entries: [Entry], _ earlier: Bool = false, _ later: Bool = false) -> GGMediaWindow<Entry> { .init(entries: entries, hasEarlier: earlier, hasLater: later) }
    static func merge(_ windows: [GGMediaWindow<Entry>], anchor: Int = 50, fallback: Entry? = nil) -> GGMediaWindow<Entry> {
        ggMergeMediaWindows(windows, anchorIndex: anchor, anchorId: anchor, anchorEntry: fallback, index: { $0.index }, id: { $0.id })
    }
    static func main() {
        // Both histories exhausted: complete chronological union, deduplicate by ID.
        var result = merge([w([e(10), e(50, 50, "photo")]), w([e(20), e(50, 50, "gif"), e(80)])])
        precondition(result.entries.map(\.id) == [10, 20, 50, 80])
        precondition(result.entries[2].label == "photo" && !result.hasEarlier && !result.hasLater)
        // Sparse GIF index spans outside dense photo window; cannot skip hidden photos.
        result = merge([w([e(40), e(50), e(60)], true, true), w([e(1), e(45), e(55), e(99)], true, true)])
        precondition(result.entries.map(\.id) == [40,45,50,55,60])
        precondition(result.hasEarlier && result.hasLater)
        // An exhausted source must not narrow the window; a missing anchor may be restored from live Postbox.
        result = merge([w([e(40),e(60)], true, true), w([e(45)])], fallback: e(50))
        precondition(result.entries.map(\.id) == [40,45,50,60])
        // Deleted anchor stays deleted; fallback must match the requested ID.
        result = merge([w([e(40), e(60)]), w([])], fallback: e(51))
        precondition(result.entries.map(\.id) == [40,60])
        // Empty but not exhausted side must not claim coverage beyond the anchor.
        result = merge([w([e(40),e(50),e(60)]), w([],true,true)])
        precondition(result.entries.map(\.id) == [50] && result.hasEarlier && result.hasLater)
        // Full chronological index, rather than raw message ID, defines ordering.
        result = merge([w([e(999,10),e(50,50)]), w([e(1,20)])])
        precondition(result.entries.map(\.id) == [999,1,50])
        // A tagged copy wins over the fallback; duplicate IDs across media types are removed.
        result = merge([w([e(50,50,"tagged")]),w([e(50,50,"duplicate")])], fallback:e(50,50,"fallback"))
        precondition(result.entries.count == 1 && result.entries[0].label == "tagged")
        print("Combined media window: 7 cases passed")
    }
}
