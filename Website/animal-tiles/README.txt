動物遊樂園 / Animal Playground 網頁 — 2026-12-09

index.html：繁體中文；en.html：English。既有網址檔名保留。
更新內容：新版 Logo 與主畫面、三款遊戲的玩法、共用難度與各別排行、提示規則、進度保存、最新實拍截圖。
移除舊的動物大頭開關說明；加入 iPhone、iPad、Duo 內／外螢幕畫面切換。
畫面選用原生實拍 PNG，不重畫或修圖。Duo 展示主頁與動物拼拼；尚有版面問題的動物消消 Duo 圖不作為網頁宣傳畫面。
網站包含所需圖片、CSS、JavaScript，沒有外部字型或 CDN 依賴。
未開啟 JavaScript 時，預設 iPhone 圖庫與所有文字仍可使用。

本機預覽：在此資料夾執行 python3 -m http.server 8768 --bind 127.0.0.1
開啟 http://127.0.0.1:8768/ ，英文版為 /en.html。

Firebase 專案：squrepuzzle；獨立 Hosting 網站：squrepuzzle-animal-playground。
公開網址：https://squrepuzzle-animal-playground.web.app/
部署：在 Website 目錄執行 firebase deploy --only hosting --project squrepuzzle。
支援與隱私政策由 AppStoreMetadata/tools/prepare_release.py 產生。
