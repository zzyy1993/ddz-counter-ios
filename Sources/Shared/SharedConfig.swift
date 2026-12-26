import Foundation

/// 主 App、屏幕广播扩展和电脑端服务共享的固定配置。
///
/// 我们没有使用 App Groups（免费 Apple ID 签名通常拿不到该权限）。
/// 主 App 和屏幕广播扩展都直接访问电脑上的本地 HTTP 服务。
/// 推荐让 Windows 连接 iPhone 的个人热点，此时电脑通常获得 172.20.10.2。
enum SharedConfig {
    static let appDisplayName = "地主参谋"
    static let broadcastExtensionBundleID = "com.zzyy1993.ddzcounter.broadcast"
    static let serverPort = 8765
    static let hotspotHosts = ["172.20.10.2", "172.20.10.3", "172.20.10.4", "172.20.10.5", "172.20.10.6"]
    static let apiVersion = "0.1.0"

    static func candidateBaseURLs(preferred: URL? = nil) -> [URL] {
        var result: [URL] = []
        var seen = Set<String>()
        func add(_ url: URL?) {
            guard let url, let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https",
                  url.host != nil else { return }
            let key = url.absoluteString
            if seen.insert(key).inserted { result.append(url) }
        }
        add(preferred)
        for host in hotspotHosts {
            add(URL(string: "http://\(host):\(serverPort)"))
        }
        return result
    }
}
