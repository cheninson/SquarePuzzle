# SquarePuzzle × Firebase 設定步驟

> 2026-12 改版：排行榜改成只看時間（全部／單局）、拿掉題庫與付費關卡、新的提示規則。
> 要做的事：**第 5 節換安全規則**、**第 6 節清掉舊集合**；Remote Config 改用 `game_config_v3`（不設定也可以，用預設值）。

目前 App **不裝 Firebase 也能直接執行**（使用內建預設值、排行榜資料先存在本機佇列）。
照下面步驟加入 Firebase 後，`Services/FirebaseServices.swift` 裡的實作會自動啟用（用 `#if canImport` 判斷）。

## 1. Firebase 專案與 iOS App

- Firebase 專案：`squrepuzzle`（專案 ID 建立後無法更改，但玩家看不到，不影響）
- iOS App 的 Bundle ID：**`com.cheninson.SquarePuzzle`**
- 桌面顯示名稱：方塊拼圖

步驟：
1. Firebase Console → 專案設定 → 一般 → 「新增應用程式」→ iOS，Bundle ID 填 `com.cheninson.SquarePuzzle`。
2. 下載這個新 App 的 `GoogleService-Info.plist`，**取代** `SquarePuzzle/SquarePuzzle/GoogleService-Info.plist`（資料夾會自動同步進 target）。
3. 舊的 `com.cheninson.SqurePuzzle` App 確認新的可以用之後，可以從專案設定刪掉。
   - 沒有這個檔案時 App 不會初始化 Firebase，也不會閃退。

## 2. Swift Package Manager 套件

專案已加入 `firebase-ios-sdk` 的這些產品（在專案檔裡設定好，打開 Xcode 會自動解析）：
- `FirebaseRemoteConfig`（遊戲設定）
- `FirebaseFirestore`（排行榜）
- `FirebaseAuth`（匿名登入）
- `FirebaseAppCheck`（確認請求來自正版 App）
- 若編譯時出現找不到 `FirebaseCore`，再到 Target → General → Frameworks 加入 `FirebaseCore`

## 3. Remote Config：遠端調整遊戲內容

參數 key 改成 **`game_config_v3`**（類型選 JSON；2026-12-15 關卡改成 18 關時從 `game_config_v2` 換過來）。舊的 `game_config`、`game_config_v2` 新版 App 不再讀取；`game_config_v2` 還在用舊版 App 的玩家會讀，舊版都更新後再刪掉。
欄位都可省略，省略的用 App 內建預設值（下面就是預設值）：

```json
{
  "stages": [
    { "gridSize": 5,  "minPieces": 4,  "maxPieces": 6, "minCells": 1 },
    { "gridSize": 6,  "minPieces": 6,  "maxPieces": 8, "minCells": 2 },
    { "gridSize": 7,  "minPieces": 7,  "maxPieces": 9, "minCells": 3 },
    { "gridSize": 8,  "minPieces": 8,  "maxPieces": 10, "minCells": 4 },
    { "gridSize": 9,  "minPieces": 9,  "maxPieces": 11, "minCells": 5 },
    { "gridSize": 10, "minPieces": 10, "maxPieces": 12, "minCells": 6 }
  ],
  "hintRules": [
    { "gridSize": 5,  "penaltyMinutes": 2, "minPieces": 2 },
    { "gridSize": 6,  "penaltyMinutes": 3, "minPieces": 2 },
    { "gridSize": 7,  "penaltyMinutes": 4, "minPieces": 3 },
    { "gridSize": 8,  "penaltyMinutes": 5, "minPieces": 3 },
    { "gridSize": 9,  "penaltyMinutes": 6, "minPieces": 4 },
    { "gridSize": 10, "penaltyMinutes": 7, "minPieces": 4 }
  ],
  "hintCellsMin": 0.3333,
  "hintCellsMax": 0.5,
  "giveUpMinutes": 10,
  "adRequiredForHint": true,
  "adRequiredForRefresh": true,
  "starThresholds": [1, 1.5, 2.5, 4.5],
  "freeHintMinPieces": 10,
  "freeHintsPerLevel": 1,
  "bigPieceRule": { "singleMin": 1.4, "singleMax": 1.6, "pairMin": 2.0, "pairMax": 2.4, "excludedLevels": [] }
}
```

| 欄位 | 說明 |
|---|---|
| `stages` | 依序遊玩的階段：方格大小（3~12）與板塊數範圍。最後一關就是最後一個階段的最大塊數（預設 10×10 的 12 塊，共 18 關），所有關卡都免費。`minCells`：每塊板塊最少幾格（省略 = 邊長 − 4）；只改 `minCells` 不會開新的排行榜，但電腦難度星等是照預設值校正的（StructureAnalyzer），改了要重新校正 |
| `hintRules` | 每種方格大小的提示懲罰（分鐘）與一次提示至少幾塊板塊 |
| `hintCellsMin` / `hintCellsMax` | 一次提示標出的格子數佔盤面的比例範圍（預設 1/3 ~ 1/2） |
| `giveUpMinutes` | 放棄、超時的基本時間（分鐘）。成績上限 = 這個時間 + 提示懲罰 |
| `adRequiredForHint` | 提示是否要看廣告（購買「免廣告」的玩家一律不用；關掉就是全部免費）。每按 3~5 次提示會改跳「看廣告拿提示／購買免廣告」。`adRequiredForRefresh` 已無作用：遊戲不再提供重整 |
| `starThresholds` | 開局卡片「電腦難度」的星等門檻 |
| `bigPieceRule` | 大板塊規則：每關至少一塊的格數落在「邊長 × singleMin～singleMax」，或最大兩塊合計落在「邊長 × pairMin～pairMax」。`excludedLevels` 的關卡不套用（預設空的：18 關全部套用）；生成時 0.3 秒內生不出來也會不套用。五個欄位要一起寫；寫 `null` 就是關掉。改了不會開新排行榜，但星等要重新校正（StructureAnalyzer） |
| `freeHintMinPieces` / `freeHintsPerLevel` | 已無作用：沒購買免廣告的玩家，提示一律要看廣告 |

注意：
- **改 `stages` 會自動開一個新的「全部」排行榜**（關卡不同，總時間不能比）。玩家手機裡玩到一半的正規遊戲，關卡清單變了就會作廢。單局排行榜以關卡（例如 `7x7-9`）分開，沒改到的關卡成績照樣保留。
- 新設定在「下次啟動」才生效。開發版（DEBUG）每次啟動都會抓最新設定。

## 4. 遊戲規則（排行榜用的成績怎麼算）

**新手教學關**：5×5 3 塊，第一次按「開始遊戲」（或在設定按「重看新手教學」）才會出現；不計時、不記錄、不排名。玩完或略過後，正規遊戲從 5×5 4 塊開始。

**正規遊戲・普通模式（闖關，上排行榜）**
- 提示：一開始 3 次，整次遊戲共用；每關最多用 1 次；每進到更大的方格（5×5 → 6×6 …）多送 1 次；不用看廣告、不加時間
- 放棄：直接看答案，**這次遊戲結束**，不會進下一關
- 單局超過 15 分鐘：一樣**這次遊戲結束**（拖著最後一塊超過時間才放上去也算輸）
- 排行榜：全破的比總時間，沒全破的比過到第幾關（每過一關就更新）；畫面上只顯示其中一個
- 開始前不計時，開局卡片會列出這關所有的板塊（不模糊）

**選擇關卡・普通模式**（不上排行榜，維持舊規則）
- 提示每局一次、要看廣告；懲罰時間：5×5 2 分鐘、6×6 3 分鐘…10×10 7 分鐘，「補到懲罰時間為止」；玩超過懲罰時間才提示不加時間
- 「放棄」：成績 = 10 分鐘 + 懲罰；超過「10 分鐘 + 懲罰」時可以繼續玩完、拿提示或看結果
- 一次提示至少標出 2 塊（5、6）／3 塊（7、8）／4 塊（9、10），格子數佔盤面 1/3 ~ 1/2，優先標還沒放對的

**簡單模式**：沒有提示懲罰、沒有超時，也不上榜
- 確認視窗出現時照常計時；只有播廣告、看說明時暫停
- 教學在獨立的教學關進行，不影響任何成績
- 「我的紀錄」重玩、簡單模式：不上傳

## 5. Firestore：排行榜

所有排行都放在「排行榜版本」底下。版本 = 關卡組 + 計分規則，任何一項改了就是全新的排行榜：

```
rankings/{version}/runs/{uid}    // 動物拼拼：普通模式正規遊戲（闖關）最好的一次
  playerID, nickname, version, levelsCleared, levelCount, timeMs, hintsUsed, rankScore, updatedAt
```

- `levelsCleared`：過了幾關；`= levelCount` 就是全破，`timeMs` 是全破總時間（沒全破就是過的那幾關的時間總和）
- `hintsUsed`：這次遊戲總共用了幾次提示（免費 + 看廣告，0 ~ 999）
- `rankScore`：越大越前面
  - 全破：`levelsCleared × 10000000000000 − hintsUsed × 10000000000 − timeMs`（提示少的在前，提示一樣時間短的在前）
  - 沒全破：`levelsCleared × 10000000000000 − timeMs`（過的關多的在前，關數一樣時間短的在前，不看提示）
- 排行榜畫面：全破的顯示「總時間 · 💡 提示次數」，沒全破的顯示「過到第 N 關」
- 每過一關就更新一次（中途離開也有成績）
- 闖關規則（scoringRevision 4）：一開始 3 次免費提示、每升一級方格 +1；免費用完可以看廣告拿（免廣告玩家直接拿）；每關最多 1 次、提示不加時間；沒有時間上限，每玩 10 分鐘問一次要不要提示；放棄就結束這次遊戲
- 舊的 `levels/…`（單局）與 `campaign/…`（全部）已經不用了

`version` 例：`s4~5x4-6_6x6-8_7x7-9_8x8-10_9x9-11_10x10-12~h5p2m2_6p3m2_7p4m3_8p5m3_9p6m4_10p7m4~c33.3333-50~g10~r3+1`
- `s4`：計分算法版本（`RankingVersion.scoringRevision`，程式裡的公式改了要手動 +1）
- 結尾的 `~r3+1`：闖關規則（一開始 3 次免費提示、升級 +1）
- 關卡組（`stages`）、`h…`：每種大小的懲罰分鐘與最少提示塊數、`c…`：提示格子比例、`g…`：放棄時間
- 用 Remote Config 改了上面任何一項，App 下次啟動就換新版本：新的排行榜、手機裡舊版本的個人最佳與玩到一半的正規遊戲都作廢，不會上傳

其他說明：
- 每個玩家只有一筆（文件 id = 自己的 uid），只存最佳成績。
- 讀前 50 名用 `order(by: rankScore, descending: true)`；自己的名次用 count（rankScore 比自己大的人數 + 1）。單一欄位排序，不用建索引。
- 上傳前會先讀自己的那一筆：伺服器上已經比較快就不覆蓋（只更新暱稱）。
- 上傳失敗的會留在手機裡，下次啟動、過關或打開排行榜時再傳。
- 玩家改暱稱時，自己所有的成績會重新上傳一次（時間不變，只換名字）。
- 手機裡的個人最佳存在 `SquarePuzzle.personalBests.v3`；舊版 `v1`、`v2`（單局／全部時間排行）啟動時直接刪掉，不上傳。

### 安全規則

把 Firestore → 規則 **整份換成**下面這份，按「發布」：

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {

    function signedIn() {
      return request.auth != null;
    }

    // 共同欄位檢查：只能寫自己的 uid、版本要對、時間要是正整數、暱稱 1~20 字
    function validEntry(version, uid) {
      let d = request.resource.data;
      return signedIn()
          && uid == request.auth.uid
          && d.playerID == uid
          && d.version == version
          && d.nickname is string && d.nickname.size() > 0 && d.nickname.size() <= 20
          && d.timeMs is int && d.timeMs > 0;
    }

    // 動物拼拼闖關：每個版本、每個玩家一筆，只能越來越好（或一樣時改暱稱）
    match /rankings/{version}/runs/{uid} {
      allow read: if true;
      allow create: if validEntry(version, uid) && validRun();
      allow update: if validEntry(version, uid) && validRun()
                    && request.resource.data.rankScore >= resource.data.rankScore;
      allow delete: if false;
    }

    // 闖關成績：關數在 1 ~ 總關數之間，rankScore 要跟關數、提示次數（全破才算）、時間對得上
    function validRun() {
      let d = request.resource.data;
      let base = d.levelsCleared * 10000000000000 - d.timeMs;
      return d.levelsCleared is int && d.levelCount is int && d.hintsUsed is int
          && d.levelsCleared > 0 && d.levelsCleared <= d.levelCount
          && d.hintsUsed >= 0 && d.hintsUsed <= 999
          && d.timeMs < 10000000000
          && d.rankScore is int
          && ((d.levelsCleared == d.levelCount && d.rankScore == base - d.hintsUsed * 10000000000)
              || (d.levelsCleared < d.levelCount && d.rankScore == base));
    }

    // Match3、寶石旋轉的分數排行：每個排行榜（board，例如 match3-v1）每個玩家一筆，只能越來越高（或一樣高時改暱稱）
    function validScore(board, uid) {
      let d = request.resource.data;
      return signedIn()
          && uid == request.auth.uid
          && d.playerID == uid
          && d.board == board
          && d.nickname is string && d.nickname.size() > 0 && d.nickname.size() <= 20
          && d.score is int && d.score > 0;
    }

    match /arcade/{board}/players/{uid} {
      allow read: if true;
      allow create: if validScore(board, uid);
      allow update: if validScore(board, uid)
                    && request.resource.data.score >= resource.data.score;
      allow delete: if false;
    }

    // 其他（舊的 leaderboards、puzzles、players、levelRankings、campaignRankings、
    // 以及 rankings 底下舊的 levels、campaign）一律不能讀寫
  }
}
```

- 規則只能檢查格式與「只能變快」，無法證明時間是真的。之後如果要更嚴格，可以改用 Cloud Functions 在伺服器檢查。
- 不用另外建索引。

## 6. 清除舊資料（舊版排行榜、題庫）

新版不再使用這些集合：`leaderboards`（舊的每關成績）、`puzzles`（題庫，含子集合 `plays`）、`players`（舊的分數排行），以及開發中用過的 `levelRankings`、`campaignRankings`（如果有出現的話）。
提示規則與關卡都改了，舊成績不能跟新成績比，建議清掉。**先發布新版 App、再清**，順序反了也不會壞，只是舊版 App 還會寫進去。

**方法 A：Firebase Console（最簡單）**
1. Firebase Console → Firestore Database → 資料。
2. 點集合 `leaderboards` 旁邊的「⋮」→「刪除集合」→ 輸入集合名稱確認。子集合會一起刪掉。
3. 對 `puzzles`、`players` 重複一次。

**方法 B：Firebase CLI（集合很大、Console 刪不完時）**
```
npm install -g firebase-tools
firebase login
firebase firestore:delete leaderboards --recursive --project squrepuzzle
firebase firestore:delete puzzles --recursive --project squrepuzzle
firebase firestore:delete players --recursive --project squrepuzzle
```

新的 `rankings` 不用先建立，第一筆成績上傳時會自動出現。換版本後，舊版本的 `rankings/{舊 version}` 不會再被讀到，不需要可以刪掉。
Remote Config 的舊參數 `game_config` 也可以一併刪掉（`game_config_v2` 等舊版 App 都更新後再刪）。

手機端：新版第一次啟動時會自動清掉手機裡的舊題庫快取與舊排行統計（`LegacyCleanup`），玩家的關卡解鎖進度保留。

## 7. 匿名登入與 App Check

### Authentication（匿名登入）
Firebase Console → Authentication → 開始使用 → 登入方式 → 啟用「**匿名**」。
- 沒啟用的話，主畫面下方的診斷會顯示「匿名登入失敗」，成績會留在手機裡，啟用後自動補傳。

### App Check（確認請求來自正版 App）
1. Firebase Console → App Check → 應用程式 → 選 iOS App（`com.cheninson.SquarePuzzle`）→ 註冊 **App Attest**。
2. **開發版／模擬器用偵錯權杖**：用 Xcode 執行一次，主控台會出現一行
   `Firebase App Check Debug Token: XXXXXXXX-...`，
   把這串權杖貼到 App Check → 應用程式 → 選單「管理偵錯權杖」裡新增。
   每台模擬器、每次重新安裝可能會產生新的權杖，要再登記一次。
3. 專案已加好 App Attest entitlement（`SquarePuzzle.entitlements`）。如果 Xcode 簽署時報錯，到 Signing & Capabilities 按「+ Capability」加入 **App Attest**。
4. **先觀察、再強制**：App Check 頁面會顯示「已驗證／未驗證」的請求比例。確認自己的開發版和正式版都是已驗證後，再到 API 分頁對 **Cloud Firestore** 按「強制執行」。
   - 太早強制的話，沒登記權杖的開發版和還沒更新的舊版 App 都會被擋掉。

## 8. 廣告

`Services/Services.swift` 的 `RewardedAdService`：實作一個 AdMob 版本（看完呼叫 `completion(true)`），在 `Services.bootstrap()` 裡把 `ads` 換掉即可。

## 檔案結構

```
SquarePuzzle.entitlements    App Attest（App Check 用）
SquarePuzzle/
├── MyApp.swift              App 入口：Services.bootstrap()、背景抓遠端設定
├── ContentView.swift        SpriteView 全螢幕顯示 GameScene
├── Game/
│   ├── GameScene.swift      主畫面、正規遊戲、選關、我的紀錄、遊戲本體、提示／放棄／超時
│   ├── PuzzleModel.swift    關卡、提示規則（RoundRules、HintPicker）、進度與盤面存檔
│   ├── PlayRecords.swift    正規遊戲進度（CampaignStore）、我的紀錄（PlayHistory，最近 10 局）
│   └── Ranking.swift        時間排行：個人最佳與上傳佇列（TimeRankingStore）、暱稱
├── Config/GameConfig.swift  可遠端調整的遊戲設定（預設值 = 目前設定）
├── UI/LeaderboardView.swift 排行榜（全部／單局兩個分頁）
└── Services/
    ├── Services.swift          服務介面與註冊（設定來源、排行榜、廣告）
    ├── FirebaseServices.swift  Firebase 實作（加 SDK 後自動啟用）
    └── PremiumStore.swift      移除廣告（內購）；所有關卡都免費
```
