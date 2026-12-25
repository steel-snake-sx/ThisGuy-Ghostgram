import Foundation
import SwiftSignalKit
import TelegramCore

private let messageNotificationKeyExpr = try? NSRegularExpression(pattern: "m([-\\d]+):([-\\d]+):([-\\d]+)_?", options: [])

public enum NotificationManagedNotificationRequestId: Hashable {
    case messageId(EngineMessage.Id)
    case globallyUniqueId(Int64, EnginePeer.Id?)
    
    public init?(string: String) {
        if string.hasPrefix("m") {
            let matches = messageNotificationKeyExpr!.matches(in: string, options: [], range: NSRange(location: 0, length: string.count))
            if let match = matches.first {
                let nsString = string as NSString
                let peerIdString = nsString.substring(with: match.range(at: 1))
                let namespaceString = nsString.substring(with: match.range(at: 2))
                let idString = nsString.substring(with: match.range(at: 3))
                
                guard let peerId = Int64(peerIdString) else {
                    return nil
                }
                guard let namespace = Int32(namespaceString) else {
                    return nil
                }
                guard let id = Int32(idString) else {
                    return nil
                }
                self = .messageId(EngineMessage.Id(peerId: EnginePeer.Id(peerId), namespace: namespace, id: id))
                return
            }
        }
        return nil
    }
}

public final class ClearNotificationIdsCompletion {
    public let f: ([(String, Int64, NotificationManagedNotificationRequestId)]) -> Void
    
    public init(f: @escaping ([(String, Int64, NotificationManagedNotificationRequestId)]) -> Void) {
        self.f = f
    }
}

public final class ClearNotificationsManager {
    private let getNotificationIds: (ClearNotificationIdsCompletion) -> Void
    private let getPendingNotificationIds: (ClearNotificationIdsCompletion) -> Void
    private let removeNotificationIds: ([String]) -> Void
    private let removePendingNotificationIds: ([String]) -> Void
    
    private var readThrough: [Int64: [EnginePeer.Id: EngineMessage.Id]] = [:]
    private var deleted: [Int64: Set<EngineMessage.Id>] = [:]
    
    private var timer: SwiftSignalKit.Timer?
    
    public init(getNotificationIds: @escaping (ClearNotificationIdsCompletion) -> Void, removeNotificationIds: @escaping ([String]) -> Void, getPendingNotificationIds: @escaping (ClearNotificationIdsCompletion) -> Void, removePendingNotificationIds: @escaping ([String]) -> Void) {
        self.getNotificationIds = getNotificationIds
        self.removeNotificationIds = removeNotificationIds
        self.getPendingNotificationIds = getPendingNotificationIds
        self.removePendingNotificationIds = removePendingNotificationIds
    }
    
    deinit {
        self.timer?.invalidate()
    }
    
    public func clearAll(account: Int64) {
        self.getNotificationIds(ClearNotificationIdsCompletion { [weak self] result in
            Queue.mainQueue().async {
                var removeKeys: [String] = []
                for (identifier, owner, _) in result where owner == account {
                    removeKeys.append(identifier)
                }
                
                if let strongSelf = self, !removeKeys.isEmpty {
                    strongSelf.removeNotificationIds(removeKeys)
                }
            }
        })
        
        self.getPendingNotificationIds(ClearNotificationIdsCompletion { [weak self] result in
            Queue.mainQueue().async {
                var removeKeys: [String] = []
                for (identifier, owner, _) in result where owner == account {
                    removeKeys.append(identifier)
                }
                
                if let strongSelf = self, !removeKeys.isEmpty {
                    strongSelf.removePendingNotificationIds(removeKeys)
                }
            }
        })
    }
    
    public func append(_ id: EngineMessage.Id, account: Int64, exact: Bool = false) {
        if exact {
            self.deleted[account, default: []].insert(id)
        } else if let previous = self.readThrough[account]?[id.peerId], previous >= id {
            return
        } else {
            self.readThrough[account, default: [:]][id.peerId] = id
        }
        guard self.timer == nil else {
            return
        }
        let timer = SwiftSignalKit.Timer(timeout: 2.0, repeat: false, completion: { [weak self] in
            self?.commitNow()
        }, queue: Queue.mainQueue())
        self.timer = timer
        timer.start()
    }
    
    public func commitNow() {
        self.timer?.invalidate()
        self.timer = nil
        
        guard !self.readThrough.isEmpty || !self.deleted.isEmpty else {
            return
        }
        let readThrough = self.readThrough
        let deleted = self.deleted
        self.readThrough.removeAll()
        self.deleted.removeAll()

        func removals(_ entries: [(String, Int64, NotificationManagedNotificationRequestId)]) -> [String] {
            var keys: [String] = []
            for (identifier, owner, requestId) in entries {
                guard case let .messageId(id) = requestId else {
                    continue
                }
                if deleted[owner]?.contains(id) == true {
                    keys.append(identifier)
                } else if let maxId = readThrough[owner]?[id.peerId], id.namespace == maxId.namespace, id <= maxId {
                    keys.append(identifier)
                }
            }
            return keys
        }

        self.getNotificationIds(ClearNotificationIdsCompletion { [weak self] result in
            Queue.mainQueue().async {
                let keys = removals(result)
                if !keys.isEmpty {
                    self?.removeNotificationIds(keys)
                }
            }
        })
        self.getPendingNotificationIds(ClearNotificationIdsCompletion { [weak self] result in
            Queue.mainQueue().async {
                let keys = removals(result)
                if !keys.isEmpty {
                    self?.removePendingNotificationIds(keys)
                }
            }
        })
    }
}
