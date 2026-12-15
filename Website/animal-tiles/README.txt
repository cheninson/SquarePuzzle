動物遊樂園 / Animal Playground 網頁 — 2026-12-15

index.html：繁體中文；en.html：English。沿用既有版型與網址。
更新動物拼拼：18 關、新板塊規則、完整板塊開局卡片（約 2 秒自動開始）、免費／廣告提示與提示次數優先排行。
iPhone、iPad、Duo 內／外螢幕的主畫面與拼拼截圖重新擷取；消消與轉轉沿用 2026-12-09 原圖。
網站文字以 HTML 為準；build_web_preview.py 只更新圖片與清單，避免覆蓋人工修改。

本機預覽：python3 -m http.server 8768 --bind 127.0.0.1
公開網址：https://squrepuzzle-animal-playground.web.app/
Firebase 專案：squrepuzzle；Hosting 網站：squrepuzzle-animal-playground。
部署：在 Website 目錄執行 firebase deploy --only hosting --project squrepuzzle。
