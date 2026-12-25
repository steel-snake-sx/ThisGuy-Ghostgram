import Foundation

@main
struct BarkChatLinkTests {
    static func main() {
        let dm = BarkChatLink(URL(string: "thisguy://open?acc=12345678901&peer=22345678901&kind=user&msg=42")!)
        precondition(dm?.accountId == 12345678901)
        precondition(dm?.peerId == 22345678901 && dm?.kind == .user && dm?.messageId == 42)
        precondition(dm?.threadId == nil)

        let group = BarkChatLink(URL(string: "thisguy://open?acc=1&peer=2&kind=group&msg=3")!)
        precondition(group?.kind == .group)
        let channel = BarkChatLink(URL(string: "thisguy://open?acc=1&peer=2&kind=channel&msg=3&thread=1")!)
        precondition(channel?.kind == .channel && channel?.threadId == 1)

        for invalid in [
            "tg://open?acc=1&peer=2&kind=group&msg=3",
            "mytg://open?acc=1&peer=2&kind=group&msg=3",
            "thisguy://other?acc=1&peer=2&kind=group&msg=3",
            "thisguy://open?acc=1&acc=2&peer=2&kind=group&msg=3",
            "thisguy://open?acc=1&peer=-2&kind=channel&msg=3",
            "thisguy://open?acc=1&peer=72057594037927936&kind=user&msg=3",
            "thisguy://open?acc=1&peer=2&kind=group&msg=2147483648",
            "thisguy://open?acc=1&peer=2&kind=user&msg=3&thread=4",
            "thisguy://open?acc=1&peer=2&kind=channel&msg=",
            "thisguy://open?acc=1&peer=2&kind=other&msg=3",
        ] {
            precondition(BarkChatLink(URL(string: invalid)!) == nil, invalid)
        }
    }
}
