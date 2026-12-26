# 地主参谋 · iPhone（第一阶段：链路验证版）

这是“iPhone 不洗牌 AI 出牌建议”的原生 iOS 工程。当前版本先验证最难的一段链路：

```
iPhone 屏幕广播扩展 ──HTTP──> Windows 电脑端服务 (ddz_server.py)
          │                              │
          └─ 只上报广播心跳               └─ 返回 --demo 演示记牌/建议
                                                    │
iPhone 主 App 画中画（AVSampleBufferDisplayLayer）<──┘
```

- **不自动点牌**，只显示记牌与 AI 建议；
- 没有使用 App Groups（免费 Apple ID 签名通常没有这个能力）；
- 主 App、屏幕广播扩展都直接访问 iPhone 热点内的电脑：`172.20.10.2 ~ .6:8765`；
- 没有 Mac 也能编译：GitHub Actions 的 `macos-15` 云端 Mac 生成未签名 `.ipa`，Windows 上的 Sideloadly 再用 Apple ID 签名安装。

## 目录

| 路径 | 作用 |
| --- | --- |
| `project.yml` | XcodeGen 工程配置（App + 屏幕广播扩展） |
| `Sources/App/` | SwiftUI 主界面、画中画控制器、画中画视频帧绘制 |
| `Sources/BroadcastUpload/` | ReplayKit Broadcast Upload 扩展；第一阶段只发心跳，下一步接 Vision OCR |
| `Sources/Shared/` | 主 App / 扩展共用的接口 DTO 与电脑地址扫描 |
| `server/ddz_server.py` | Windows 电脑端 HTTP 服务（Python 标准库，无第三方依赖） |
| `server/start_server_demo.bat` | 双击启动 `--demo` 演示模式的批处理 |
| `.github/workflows/ios.yml` | 免费 GitHub Actions 云端 Mac 编译未签名 IPA |
| `scripts/package-ipa.sh` | 把构建出的 `.app` 打成未签名 `.ipa` |

## 第一阶段怎么验证

1. 在 Windows 上双击 `server/start_server_demo.bat`。它会监听 `0.0.0.0:8765` 并返回演示数据。
   - 如果 Windows 防火墙弹窗，选择允许 **专用网络**。
2. iPhone 打开 **个人热点**，Windows 连接这个热点（手机仍用 5G/蜂窝数据）。
3. iPhone 打开本 App，等画中画就绪，点 **开启画中画**。
4. 点页面上屏幕广播图标 → 选 **地主参谋·屏幕广播** → **开始直播**。
5. 回到桌面或斗地主。此时：
   - 主 App 应显示“已连接电脑 · 172.20.10.x”和“屏幕广播已连接 · N 帧”；
   - 画中画小窗应显示演示记牌数字和 3 条演示建议。
6. 如果画中画只显示“等待牌局数据”，但广播帧数在增加，说明链路已通，只是演示数据没加载（检查服务器是否用 `--demo` 启动）。

> 第一阶段的扩展只发“帧数/宽高/方向”的心跳。要让真实屏幕内容被识别，下一阶段会在 `Sources/BroadcastUpload/SampleHandler.swift` 里加入 Vision OCR 并解析欢乐斗地主不洗牌的牌局状态。

## 当前的接口

- `POST /api/broadcast`：扩展每秒上报 `{state,frames,width,height,orientation}`。
- `GET /api/snapshot`：主 App 每 0.9 秒拉取；返回广播连接状态与可选的 `game` 演示数据。
- `GET /api/ping`：检查电脑服务是否存活。

## 安全与边界

- 只识别你屏幕上公开可见的牌面（发牌手牌、公开出牌、底牌等），不读取对手暗牌、不改游戏数据、不自动操作游戏。
- 免费签名 7 天左右过期，重新用 Sideloadly 安装即可。
- 如果你在游戏中使用辅助功能，请自行确认并遵守游戏用户协议；自动点击等功能不在本工程范围内。
