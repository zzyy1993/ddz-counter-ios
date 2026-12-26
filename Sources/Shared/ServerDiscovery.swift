import Foundation

/// 在 iPhone 热点网段里寻找电脑上的本地 AI 服务。
/// 主 App 用它拉取快照，屏幕广播扩展也用它发送识别结果。
enum ServerDiscovery {
    static func fetchSnapshot(preferred: URL?) async -> (URL, SnapshotDTO)? {
        for base in SharedConfig.candidateBaseURLs(preferred: preferred) {
            var request = URLRequest(url: base.appendingPathComponent("api/snapshot"))
            request.httpMethod = "GET"
            request.timeoutInterval = 0.7
            request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { continue }
                let snapshot = try JSONDecoder().decode(SnapshotDTO.self, from: data)
                return (base, snapshot)
            } catch {
                continue
            }
        }
        return nil
    }
}
