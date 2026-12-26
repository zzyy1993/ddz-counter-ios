import Foundation

/// 屏幕广播扩展向电脑端 POST `/api/broadcast` 的最小客户端。
/// 所有可变状态都在私有串行队列上访问。
final class BroadcastServerLink {
    private let session: URLSession
    private let queue = DispatchQueue(label: "com.zzyy1993.ddz.broadcast-link", qos: .utility)
    private var preferredBase: URL?

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 0.55
        configuration.timeoutIntervalForResource = 1.2
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    func send(_ payload: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(payload),
              let body = try? JSONSerialization.data(withJSONObject: payload) else { return }
        queue.async { [weak self] in
            guard let self else { return }
            let bases = SharedConfig.candidateBaseURLs(preferred: self.preferredBase)
            self.attempt(bases: bases, index: 0, body: body)
        }
    }

    private func attempt(bases: [URL], index: Int, body: Data) {
        guard index < bases.count else { return }
        let base = bases[index]
        var request = URLRequest(url: base.appendingPathComponent("api/broadcast"))
        request.httpMethod = "POST"
        request.httpBody = body
        request.timeoutInterval = 0.55
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        session.dataTask(with: request) { [weak self] _, response, error in
            guard let self else { return }
            self.queue.async {
                if error == nil,
                   let http = response as? HTTPURLResponse,
                   (200...299).contains(http.statusCode) {
                    self.preferredBase = base
                    return
                }
                self.attempt(bases: bases, index: index + 1, body: body)
            }
        }.resume()
    }
}
