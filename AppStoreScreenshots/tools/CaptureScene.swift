// Appended only to the isolated screenshot host; production GameScene is unchanged.
extension GameScene {
    override func didFinishUpdate() {
        captureFrameCount += 1
        guard captureFrameCount == 24 else { return }
        if awaitingStart {
            precondition(blurLayer.children.count == pieces.count - startPreviewPieceIDs.count)
            precondition((blurLayer.filter?.value(forKey: kCIInputRadiusKey) as? NSNumber)?.doubleValue == 24)
        } else {
            precondition(blurLayer.children.isEmpty)
        }
        let record: [String: Any] = [
            "pid": ProcessInfo.processInfo.processIdentifier,
            "width": size.width, "height": size.height,
            "topInset": insets.top, "bottomInset": insets.bottom,
            "leftInset": insets.left, "rightInset": insets.right,
            "awaitingStart": awaitingStart, "timerRunning": timerRunning,
            "visiblePreviewPieces": awaitingStart ? startPreviewPieceIDs.count : pieces.count,
            "blurredPieces": blurLayer.children.count,
            "blurRadius": blurLayer.filter?.value(forKey: kCIInputRadiusKey) ?? 0,
            "blurAlpha": blurLayer.alpha,
            "pieceCount": pieces.count,
            "lockedPieces": pieces.filter(\.locked).count,
            "checks": captureCheckResults,
        ]
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        if let data = try? JSONSerialization.data(withJSONObject: record) {
            try? data.write(to: folder.appendingPathComponent("capture-ready.json"), options: .atomic)
        }
    }

    func refreshStoreCaptureLayout() { layout() }

    func prepareStoreCapture() {
        let args = ProcessInfo.processInfo.arguments
        let key = args.firstIndex(of: "-captureScene")
            .flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } ?? "normal"
        TutorialProgress.isDone = true
        boards = BoardStore()
        progress = Progress()
        mode = .hard
        GameSettings.savedMode = .hard
        for (index, level) in LevelCatalog.levels.prefix(14).enumerated() {
            progress.recordClear(level, mode: .hard, timeMs: 38000 + index * 5100)
        }
        guard let url = Bundle.main.url(forResource: "capture-fixtures", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let fixtures = try? JSONDecoder().decode([String: SavedBoard].self, from: data) else {
            fatalError("Missing current screenshot fixtures")
        }
        captureCheckResults = ["Current three-game playground UI; real renderer; isolated sample data; no backend or ad requests"]
        if key == "home" {
            showMainMenu()
            return
        }
        if key == "levels" {
            showLevelSelect()
            return
        }
        if key == "history" {
            showHistory()
            historyEntries = ["normal", "large", "easy", "before-start"].enumerated().map { i, name in
                let board = fixtures[name]!
                let size = name == "normal" ? 7 : name == "large" ? 10 : name == "easy" ? 5 : 8
                return HistoryEntry(id: UUID(), playedAt: Date(timeIntervalSince1970: 1796780460 - Double(i) * 3600),
                    mode: name == "easy" ? .easy : .hard, gridSize: size,
                    pieces: board.pieces.map { PuzzlePiece(cells: $0.solutionCells, origin: $0.solutionOrigin, turns: $0.initialTurns) },
                    scoreMs: [83200, 137500, 61800, 152700][i], hints: 0, outcome: .cleared, fromCampaign: true)
            }
            layout()
            return
        }
        if key == "tutorial" {
            startTutorialLevel()
            captureCheckResults.append("Independent 5x5 three-piece tutorial; no ranking or campaign score")
        } else {
            mode = key == "easy" ? .easy : .hard
            GameSettings.savedMode = mode
            let size = key == "large" ? 10 : key == "easy" ? 5 : key == "before-start" ? 8 : 7
            let count = key == "large" ? 13 : key == "easy" ? 5 : key == "before-start" ? 10 : 8
            guard let index = LevelCatalog.levels.firstIndex(where: { $0.gridSize == size && $0.pieceCount == count }),
                  let board = fixtures[key] else { fatalError("Invalid screenshot scene: \(key)") }
            var run = CampaignRun(mode: mode)
            run.levelIndex = index
            run.completedLevels = index
            run.totalMs = index * 64800
            campaignRun = run
            CampaignStore.save(run)
            playContext = .campaign
            phase = .playing
            boards.set(board, forKey: run.boardKey(for: LevelCatalog.levels[index]))
            startLevel(index)
            if key == "before-start" {
                precondition(awaitingStart && !timerRunning)
                startPuzzleTapped()
                precondition(!awaitingStart && blurLayer.children.isEmpty)
                awaitingStart = true
                elapsed = 0
                captureCheckResults.append("Start preview: 3 clear, 7 blurred; Start restores all 10 pieces")
            }
        }
        timerRunning = false
        for piece in pieces { piece.removeAllActions(); piece.alpha = 1 }
        layout()
    }
}
