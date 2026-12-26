import Foundation
import SafariServices

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        var saved = false
        defer {
            let item = NSExtensionItem()
            item.userInfo = [SFExtensionMessageKey: ["saved": saved]]
            context.completeRequest(returningItems: [item])
        }
        guard let item = context.inputItems.first as? NSExtensionItem,
              let data = item.userInfo?[SFExtensionMessageKey] as? [String: Any],
              let start = (data["start"] as? NSNumber)?.doubleValue,
              let end = (data["end"] as? NSNumber)?.doubleValue else { return }
        saved = (try? SafariExchange.record(from: Date(timeIntervalSince1970: start / 1000),
                                             to: Date(timeIntervalSince1970: end / 1000))) ?? false
    }
}
