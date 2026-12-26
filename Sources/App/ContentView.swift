import SwiftUI

private enum Palette {
    static let background = Color(red: 0.027, green: 0.047, blue: 0.075)
    static let card = Color(red: 0.058, green: 0.094, blue: 0.133)
    static let inset = Color(red: 0.035, green: 0.063, blue: 0.094)
    static let orange = Color(red: 0.84, green: 0.57, blue: 0.40)
    static let mint = Color(red: 0.49, green: 0.83, blue: 0.77)
    static let muted = Color(red: 0.59, green: 0.68, blue: 0.74)
    static let stroke = Color.white.opacity(0.09)
}

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.06, green: 0.15, blue: 0.21), Palette.background],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    PiPPreviewCard(pip: model.pip)
                    BroadcastCard(model: model)
                    GuideCard()
                    ConnectionCard(model: model)
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("IPHONE · 不洗牌专家 · 只给建议")
                .font(.system(size: 11, weight: .bold))
                .tracking(1.2)
                .foregroundColor(Palette.mint)
            Text("地主参谋")
                .font(.system(size: 35, weight: .heavy))
                .foregroundColor(.white)
            Text("屏幕广播负责读牌，画中画显示记牌与 AI 出牌建议。不会自动点击，仍然由你手动出牌。")
                .font(.system(size: 13))
                .foregroundColor(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("提示：第一次开启屏幕广播时，系统会显示红色录制指示，这是正常的屏幕广播提示。")
            Text("电脑端需要保持开机并连接 iPhone 个人热点。")
        }
        .font(.system(size: 11))
        .foregroundColor(Palette.muted.opacity(0.85))
        .padding(.top, 2)
    }
}

private struct PiPPreviewCard: View {
    @ObservedObject var pip: PiPController

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.on.rectangle")
                    .foregroundColor(Palette.mint)
                Text("① 先开启画中画")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Circle()
                    .fill(pip.active ? Palette.mint : Color.white.opacity(0.22))
                    .frame(width: 8, height: 8)
            }

            PiPView(pip: pip)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.white.opacity(0.10), lineWidth: 1))

            Button {
                pip.start()
            } label: {
                Text(pip.active ? "画中画已开启" : "开启画中画")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!pip.possible || pip.active)

            Text(pip.status)
                .font(.system(size: 12))
                .foregroundColor(Palette.muted)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .cardStyle()
    }
}

private struct BroadcastCard: View {
    @ObservedObject var model: AppModel

    private var broadcast: BroadcastDTO? { model.snapshot?.broadcast }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "record.circle")
                    .foregroundColor(Palette.orange)
                Text("② 开始屏幕广播")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.white)
            }

            HStack(alignment: .center, spacing: 13) {
                BroadcastPickerView()
                    .frame(width: 72, height: 72)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white.opacity(0.07)))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1))

                VStack(alignment: .leading, spacing: 5) {
                    Text("点左边圆形录制图标")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                    Text("选择「地主参谋·屏幕广播」，再点「开始直播」。")
                        .font(.system(size: 12))
                        .foregroundColor(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 7) {
                Circle()
                    .fill(broadcast?.connected == true ? Palette.mint : Palette.orange)
                    .frame(width: 7, height: 7)
                if broadcast?.connected == true {
                    Text("屏幕广播已连接 · \(broadcast?.frames ?? 0) 帧")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Palette.mint)
                } else {
                    Text("还没有收到屏幕广播")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Palette.muted)
                }
            }
        }
        .cardStyle()
    }
}

private struct GuideCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "gamecontroller")
                    .foregroundColor(Palette.mint)
                Text("③ 回到斗地主，自己手动出牌")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.white)
            }
            Text("让画中画小窗留在屏幕边缘，它会显示剩余牌、上下家出牌和前三建议。小窗可以拖动到不挡牌的位置。")
                .font(.system(size: 12))
                .foregroundColor(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Text("本 App 只做识别和建议，不操作游戏、不自动点牌。")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Palette.orange)
        }
        .cardStyle()
    }
}

private struct ConnectionCard: View {
    @ObservedObject var model: AppModel

    private var snapshot: SnapshotDTO? { model.snapshot }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: "desktopcomputer")
                    .foregroundColor(Palette.mint)
                Text("电脑端 AI 连接")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Text(model.activeBase?.host ?? "未连接")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(Palette.muted)
            }

            Text(model.linkText)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(snapshot == nil ? Palette.orange : Palette.mint)

            if let snapshot {
                if let message = snapshot.message, !message.isEmpty {
                    Text(message).font(.system(size: 12)).foregroundColor(Palette.muted)
                }
                if let game = snapshot.game {
                    if game.mode == "demo" {
                        Text("当前是演示数据：用于验证画中画显示")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Palette.orange)
                    }
                    let suggestions = Array((game.suggestions ?? []).prefix(3))
                    ForEach(suggestions.indices, id: \.self) { index in
                        let suggestion = suggestions[index]
                        HStack(spacing: 8) {
                            Text("\(index + 1)")
                                .font(.system(size: 12, weight: .heavy))
                                .foregroundColor(Palette.orange)
                                .frame(width: 14)
                            Text(suggestion.label)
                                .font(.system(size: 17, weight: .heavy))
                                .foregroundColor(.white)
                            Text(suggestion.note ?? "")
                                .font(.system(size: 11))
                                .foregroundColor(Palette.muted)
                                .lineLimit(1)
                            Spacer()
                            if let rate = suggestion.winRate {
                                Text("\(Int((rate * 100).rounded()))%")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Palette.mint)
                            }
                        }
                    }
                    if suggestions.isEmpty, let message = game.message {
                        Text(message).font(.system(size: 12)).foregroundColor(Palette.muted)
                    }
                } else {
                    Text("电脑已收到屏幕广播，正在等待识别到牌局…")
                        .font(.system(size: 12))
                        .foregroundColor(Palette.muted)
                }
                Text("电脑端版本 \(snapshot.serverVersion ?? "未知")")
                    .font(.system(size: 10))
                    .foregroundColor(Palette.muted.opacity(0.8))
            } else {
                Text("先让 Windows 连接 iPhone 的热点，再在电脑上运行 server 目录里的启动脚本。")
                    .font(.system(size: 12))
                    .foregroundColor(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .cardStyle()
    }
}

private struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.card))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Palette.stroke, lineWidth: 1))
    }
}

private extension View {
    func cardStyle() -> some View { modifier(CardBackground()) }
}

private struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .bold))
            .foregroundColor(Color(red: 0.03, green: 0.09, blue: 0.07))
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.86, green: 0.66, blue: 0.50),
                                                  Color(red: 0.93, green: 0.78, blue: 0.62)],
                                         startPoint: .leading, endPoint: .trailing))
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.32)
    }
}
