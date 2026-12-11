# 動物遊樂園（SquarePuzzle）

iOS 遊戲 App，主畫面有三款遊戲：

- **動物拼拼**：把板塊拼進方格（SpriteKit，程式在 `SquarePuzzle/Game/`）
- **動物消消**：交換動物、三隻連成一排就消除
- **動物轉轉**：轉動圓環，兩隻一樣的動物靠在一起就消除

## 編譯需要

1. **共用遊戲套件**：動物消消、動物轉轉的原始碼在另一個專案 KillingTime 的 `Packages/Games`，
   專案以本機套件引用 `../KillingTime/Packages/Games`。請把 KillingTime 放在跟這個資料夾**同一層**：

   ```
   side project/
   ├── SquarePuzzle/      ← 這個 repository
   └── KillingTime/       ← 共用套件 Packages/Games（Match3、GemSpin、KTCore）
   ```

2. **Firebase 設定檔**：`SquarePuzzle/GoogleService-Info.plist` 沒有放進 repository，
   請從 Firebase Console 下載後放到 `SquarePuzzle/` 資料夾（設定方式見 `FIREBASE_SETUP.md`）。
   沒有這個檔案 App 也能跑，只是排行榜與遠端設定不會啟用。

3. Xcode 開啟 `SquarePuzzle.xcodeproj`，Signing & Capabilities 確認 Team 後執行。

## 套件快取缺失

若 Build 出現 `There is no XCFramework found`，且路徑位於 DerivedData 的
`SourcePackages/artifacts`，先在 Xcode 選擇 **File → Packages → Resolve Package Versions**，
完成後重新 Build。這會補齊 Firebase、gRPC 等套件的二進位檔，不需要移除程式中的 SDK。

也可在專案目錄執行以下命令，再回到 Xcode 執行一次 Resolve Package Versions，
讓已開啟的工作區重新載入套件狀態：

```sh
xcodebuild -resolvePackageDependencies -project SquarePuzzle.xcodeproj -scheme SquarePuzzle
```

## 開發版才有的功能

只在 Debug build 出現（`#if DEBUG`），Archive／TestFlight／上架版不會有：
設定頁的「模擬已購買」與開發診斷、主畫面的「動物轉轉關卡測試」。
