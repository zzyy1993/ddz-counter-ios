import Foundation
import Combine

@MainActor
final class AppModel: ObservableObject {
    @Published var snapshot: SnapshotDTO?
    @Published var linkText = "正在寻找电脑 AI 服务…"
    @Published var activeBase: URL?

    let pip = PiPController()

    private var timer: Timer?
    private var polling = false

    init() {
        pip.update(snapshot: nil, linkText: linkText)
        timer = Timer.scheduledTimer(withTimeInterval: 0.9, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    deinit {
        timer?.invalidate()
    }

    func refresh() {
        guard !polling else { return }
        polling = true
        let preferred = activeBase
        Task { [weak self] in
            let found = await ServerDiscovery.fetchSnapshot(preferred: preferred)
            guard let self else { return }
            self.polling = false
            if let (base, snapshot) = found {
                self.activeBase = base
                self.snapshot = snapshot
                self.linkText = "已连接电脑 · \(base.host ?? "")"
            } else {
                self.snapshot = nil
                self.linkText = "未连接电脑 AI 服务"
            }
            self.pip.update(snapshot: self.snapshot, linkText: self.linkText)
        }
    }
}
