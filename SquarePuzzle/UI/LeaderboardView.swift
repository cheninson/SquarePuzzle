import Foundation
import SwiftUI

/// 排行榜：先選遊戲，每個玩家只列最佳成績；自己的名次固定在最下面。
/// - 動物拼拼：普通模式的正規遊戲（闖關）：全破的比總時間，沒全破的比過到第幾關（只顯示其中一個）
/// - Match3：一局的最高分（越高越前面）
/// - 寶石旋轉：一局的最高分（目前只開放單軌模式）
struct LeaderboardView: View {
    let onDone: () -> Void

    private enum LoadState: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    /// 排行榜上的一列：text 是顯示的成績（動物拼拼：總時間或「過到第幾關」；其他遊戲：分數）
    private struct Row: Identifiable, Equatable {
        let id: String
        let nickname: String
        let text: String
    }

    static let topCount = 50

    @State private var game: RankingGame = RankingPreferences.lastGame ?? .animal
    @State private var gemSpinBoard: ScoreBoard = {
        let last = RankingPreferences.lastGemSpinBoard
        return last.flatMap { ScoreBoard.gemSpinBoards.contains($0) ? $0 : nil } ?? ScoreBoard.gemSpinBoards[0]
    }()
    @State private var rows: [Row] = []
    @State private var state: LoadState = .loading
    @State private var myRank: Int?
    @State private var myID: String?
    /// 每次載入 +1；回來的結果不是最新一次的請求就丟掉（快速切換遊戲或模式時，舊請求不會蓋掉新畫面）
    @State private var requestID = 0

    // 跟著外觀（淺色／深色）自動換色
    private let mint = Theme.color(Theme.accentPair)
    private let muted = Theme.color(Theme.mutedPair)
    private let surface = Theme.color(Theme.surfacePair)

    private struct LoadKey: Equatable {
        let game: RankingGame
        let gemSpinBoard: ScoreBoard
    }

    /// 目前看的分數排行榜（動物拼拼是時間排行，回傳 nil）
    private var scoreBoard: ScoreBoard? { scoreBoard(for: game, gemSpinBoard: gemSpinBoard) }

    private func scoreBoard(for game: RankingGame, gemSpinBoard: ScoreBoard) -> ScoreBoard? {
        switch game {
        case .animal: return nil
        case .match3: return .match3
        case .gemSpin: return gemSpinBoard
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $game) {
                    ForEach(RankingGame.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, showsGemSpinPicker ? 6 : 10)

                // 寶石旋轉有兩個以上模式開放時才顯示模式分頁
                if showsGemSpinPicker {
                    Picker("", selection: $gemSpinBoard) {
                        ForEach(ScoreBoard.gemSpinBoards) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 48)
                    .padding(.bottom, 10)
                }

                Text(boardDescription)
                    .font(.caption)
                    .foregroundStyle(muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)

                content
            }
            .background(Theme.color(Theme.backgroundPair))
            // 自己的名次固定在最下面
            .safeAreaInset(edge: .bottom) { myRow }
            .navigationTitle(L("排行榜"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L("完成"), action: onDone).bold()
                }
            }
        }
        .tint(mint)
        .task(id: LoadKey(game: game, gemSpinBoard: gemSpinBoard)) { await load() }
        .onChange(of: game) { _, value in RankingPreferences.lastGame = value }
        .onChange(of: gemSpinBoard) { _, value in RankingPreferences.lastGemSpinBoard = value }
    }

    private var showsGemSpinPicker: Bool { game == .gemSpin && ScoreBoard.gemSpinBoards.count > 1 }

    private var boardDescription: String {
        switch game {
        case .animal:
            let n = LevelCatalog.levels.last?.gridSize ?? 10
            return L("普通模式從 5×5 第 1 關連續闖關：全部通關（到 %@）的先比提示次數（少的在前），再比總時間；還沒全破的比過到第幾關", "\(n)×\(n)")
        case .match3:
            return L("普通模式一局（時間到為止）的最高分數")
        case .gemSpin:
            return L("普通模式一局（時間到為止）的最高分數")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            Spacer()
            ProgressView()
            Spacer()
        case .failed(let message):
            Spacer()
            VStack(spacing: 12) {
                Text(message).foregroundStyle(muted).multilineTextAlignment(.center)
                Button(L("重新載入")) { Task { await load() } }
            }
            .padding()
            Spacer()
        case .loaded:
            if rows.isEmpty {
                Spacer()
                Text(L("還沒有人上榜，快來搶第一名！")).foregroundStyle(muted)
                Spacer()
            } else {
                List {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, entry in
                        row(rank: index + 1, name: entry.nickname, value: entry.text, isMe: entry.id == myID)
                            .listRowBackground(entry.id == myID ? mint.opacity(0.12) : surface)
                    }
                }
                .scrollContentBackground(.hidden)
                .refreshable { await load() }
            }
        }
    }

    private func row(rank: Int?, name: String, value: String?, isMe: Bool) -> some View {
        HStack(spacing: 12) {
            Text(rankText(rank))
                .font(.headline.monospacedDigit())
                .frame(width: 44, alignment: .leading)
                .foregroundStyle(rank.map { $0 <= 3 } == true ? mint : .primary)
            Text(isMe ? L("你") : name)
                .font(.body.weight(isMe ? .bold : .regular))
                .lineLimit(1)
            Spacer()
            Text(value ?? "—")
                .font(.title3.monospacedDigit().weight(.semibold))
        }
        .padding(.vertical, 4)
    }

    private func rankText(_ rank: Int?) -> String {
        guard let rank else { return "—" }
        switch rank {
        case 1: return "🥇"
        case 2: return "🥈"
        case 3: return "🥉"
        default: return "\(rank)"
        }
    }

    /// 自己目前排行榜的最佳成績（顯示用文字）
    private var myBest: String? {
        if let scoreBoard { return ScoreRankingStore.shared.best(scoreBoard)?.formatted() }
        return TimeRankingStore.shared.bests.run?.displayText
    }

    /// 自己那一列：一直固定在畫面最下面
    private var myRow: some View {
        VStack(spacing: 6) {
            row(rank: myBest == nil ? nil : myRank, name: "", value: myBest, isMe: true)
            if myBest == nil {
                Text(game == .animal
                     ? L("用普通模式開始遊戲，過了第 1 關就能上榜")
                     : L("用普通模式玩完一局（時間到）就能上榜"))
                    .font(.caption)
                    .foregroundStyle(muted)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(surface.shadow(.drop(color: .black.opacity(0.4), radius: 8, y: -2)))
        .overlay(alignment: .top) { Rectangle().fill(mint.opacity(0.35)).frame(height: 1) }
    }

    /// 自己已經在前幾名裡（或排行榜沒載入成功）：不用另外查名次
    private static func contains(_ top: [Row]?, _ playerID: String?) -> Bool {
        guard let top, let playerID else { return top == nil }
        return top.contains(where: { $0.id == playerID })
    }

    private func load() async {
        // 固定這次請求的參數：之後就算使用者切換遊戲或模式，也只用這組參數查詢
        requestID += 1
        let request = requestID
        let requestBoard = scoreBoard
        /// 這次請求還有效：沒被取消、也沒有更新的請求
        func isCurrent() -> Bool { !Task.isCancelled && request == requestID }

        state = .loading
        rows = []
        myRank = nil

        // 先把自己的最新成績傳上去，名次才會正確
        let top: [Row]?
        var rank: Int?
        let playerID: String?
        if let requestBoard {
            guard let service = Services.scoreRanking else {
                state = .failed(L("排行榜需要連線到 Firebase"))
                return
            }
            await ScoreRankingStore.shared.sync()
            guard isCurrent() else { return }
            playerID = await PlayerIdentity.currentID()
            guard isCurrent() else { return }
            top = await service.fetchTopScores(requestBoard, limit: Self.topCount)?
                .map { Row(id: $0.id, nickname: $0.nickname, text: $0.score.formatted()) }
            guard isCurrent() else { return }
            if !Self.contains(top, playerID), let best = ScoreRankingStore.shared.best(requestBoard) {
                rank = await service.fetchScoreRank(requestBoard, score: best)
                guard isCurrent() else { return }
            }
        } else {
            guard let service = Services.ranking else {
                state = .failed(L("排行榜需要連線到 Firebase"))
                return
            }
            await TimeRankingStore.shared.sync()
            guard isCurrent() else { return }
            playerID = await PlayerIdentity.currentID()
            guard isCurrent() else { return }
            top = await service.fetchTopRuns(limit: Self.topCount)?
                .map { Row(id: $0.id, nickname: $0.nickname, text: $0.result.displayText) }
            guard isCurrent() else { return }
            if !Self.contains(top, playerID), let best = TimeRankingStore.shared.bests.run {
                rank = await service.fetchRunRank(best)
                guard isCurrent() else { return }
            }
        }

        guard let loaded = top else {
            state = .failed(L("無法載入排行榜，請檢查網路連線"))
            return
        }
        if let playerID, let index = loaded.firstIndex(where: { $0.id == playerID }) {
            rank = index + 1
        }
        // 全部確認是最新的請求，才一次寫回畫面
        myID = playerID
        rows = loaded
        myRank = rank
        state = .loaded
    }
}
