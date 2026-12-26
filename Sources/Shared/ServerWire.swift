import Foundation

/// `GET /api/snapshot` 的返回结构。所有字段都可缺省，方便电脑端先跑简化版、再逐步补齐。
struct SnapshotDTO: Codable {
    let ok: Bool?
    let serverVersion: String?
    let broadcast: BroadcastDTO?
    let game: GameDTO?
    let message: String?
}

struct BroadcastDTO: Codable {
    let connected: Bool?
    let frames: Int?
    let width: Int?
    let height: Int?
    let orientation: Int?
    let status: String?
    let secondsSinceUpdate: Double?
}

struct RowDTO: Codable {
    let rank: String
    let left: Int
    let max: Int
    let hot: Bool?
}

struct HistoryDTO: Codable {
    let total: Int
    let groups: [String]
}

struct SuggestionDTO: Codable {
    let label: String
    let winRate: Double?
    let score: Double?
    let note: String?
    let cards: [String]?
}

struct GameDTO: Codable {
    let active: Bool?
    let mode: String?
    let role: String?
    let hand: String?
    let message: String?
    let rows: [RowDTO]?
    let up: HistoryDTO?
    let down: HistoryDTO?
    let suggestions: [SuggestionDTO]?
    let landlordWin: Double?
    let peasantWin: Double?
    let suggestionNote: String?
}
