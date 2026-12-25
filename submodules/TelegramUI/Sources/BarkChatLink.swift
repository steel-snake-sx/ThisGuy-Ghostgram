import Foundation

struct BarkChatLink {
    enum PeerKind: String {
        case user, group, channel
    }

    let accountId: Int64
    let peerId: Int64
    let kind: PeerKind
    let messageId: Int32
    let threadId: Int64?

    static func handles(_ url: URL) -> Bool {
        return url.scheme?.lowercased() == "thisguy"
    }

    init?(_ url: URL) {
        guard Self.handles(url), let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.host?.lowercased() == "open", parts.path.isEmpty, parts.user == nil,
              parts.password == nil, parts.port == nil, parts.fragment == nil else {
            return nil
        }

        var values: [String: String] = [:]
        for item in parts.queryItems ?? [] {
            guard ["acc", "peer", "kind", "msg", "thread"].contains(item.name),
                  values[item.name] == nil, let value = item.value else {
                return nil
            }
            values[item.name] = value
        }
        func number(_ key: String, max: Int64) -> Int64? {
            guard let text = values[key], text.utf8.allSatisfy({ (48 ... 57).contains($0) }),
                  let value = Int64(text), value > 0, value <= max else {
                return nil
            }
            return value
        }

        guard let accountId = number("acc", max: 0x00ff_ffff_ffff_ffff),
              let peerId = number("peer", max: 0x00ff_ffff_ffff_ffff),
              let kind = values["kind"].flatMap(PeerKind.init(rawValue:)),
              let messageId = number("msg", max: Int64(Int32.max)) else {
            return nil
        }
        let threadId = number("thread", max: Int64(Int32.max))
        if values["thread"] != nil && (threadId == nil || kind != .channel) {
            return nil
        }
        self.accountId = accountId
        self.peerId = peerId
        self.kind = kind
        self.messageId = Int32(messageId)
        self.threadId = threadId
    }
}
