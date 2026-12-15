#!/usr/bin/env python3
"""Prepare verified store copy and the public support/privacy pages."""
from pathlib import Path
from html import escape
import json

ROOT = Path(__file__).resolve().parents[2]
STORE = ROOT / 'AppStoreMetadata'
WEB = ROOT / 'Website/animal-tiles'
BASE = 'https://squrepuzzle-animal-playground.web.app'
EMAIL = 'cheninson@gmail.com'
OWNER = 'Chen Jen Hsien'

COPY = {
 'zh-Hant': {
  'name': '動物遊樂園：拼拼消消轉轉',
  'subtitle': '拼圖、三消、轉圈配對，三種可愛益智玩法',
  'promotional_text': '和 15 種動物朋友一起拼一拼、消一消、轉一轉！三款益智遊戲，簡單模式悠閒玩，普通模式挑戰時間與分數，隨時保存進度，下次接著玩。',
  'keywords': '方塊,拼圖,三消,配對,旋轉,益智,休閒,邏輯,可愛,排行',
  'description': '''可愛動物，三種玩法。

動物遊樂園把三款益智遊戲放進同一個小天地。和 15 種動物朋友一起填滿正方形、交換消除，或轉動軌道找配對。想放鬆一下，還是挑戰自己的最佳紀錄？選擇喜歡的玩法就能開始。

【動物拼拼：每一塊，都有剛好的位置】
拖曳不同形狀的板塊，填滿盤面，不留空隙、不互相重疊。從 5×5 到 10×10，共 18 關正規挑戰。
• 簡單模式：板塊方向固定，不用旋轉，依自己的步調慢慢拼。
• 普通模式：可以旋轉板塊，挑戰完成時間。
• 每關開始前先列出這關的所有板塊，卡片消失後才開始計時。
• 卡關可使用提示，標出部分板塊的正確位置。普通模式的正規挑戰一開始有 3 次免費提示，每進到更大的方格再送 1 次；用完後可觀看獎勵廣告取得提示。
• 提供教學、選關練習與最近 10 局紀錄重玩。

【動物消消：交換一下，讓可愛連成一線】
交換上下左右相鄰的動物，讓三隻以上相同動物排成橫線或直線就能消除。每關挑選 6 種動物，完成各種動物的收集目標，繼續下一關。
• 簡單模式不限時，「尋找」不限次數。
• 普通模式有倒數，每局可使用 3 次「尋找」，挑戰更高分數。

【動物轉轉：轉動軌道，找到下一對】
沿著圓弧拖曳亮起的軌道，兩隻相同動物相鄰即可消除。3 圈軌道，每局從 15 種動物中挑選 12 種；每次轉動後，可轉動的軌道也會改變。
• 完成各種動物的收集目標，逐關挑戰。
• 簡單模式不限時，輕鬆觀察配對。
• 普通模式限時挑戰，累積消除分數。

【依自己的步調玩】
• 三款遊戲皆提供簡單與普通模式，進度分開保存。
• 尚未結束的遊戲可繼續遊玩，也能重新開始。
• 每款遊戲右上角都有「？」圖文說明。
• 可切換淺色、深色或跟隨系統，並調整音效與震動。
• 支援 iPhone、iPad，以及繁體中文、簡體中文與英文。

【和大家比一比】
普通模式參與線上排行：動物拼拼的正規挑戰全部通關時，先比使用提示的次數、再比總時間，還沒全破的比過到第幾關；動物消消與動物轉轉各自比較最佳分數。簡單模式不列入排行榜；動物拼拼的選關練習與紀錄重玩也不更新線上成績。排行榜需要網路連線。

三款遊戲都能免費遊玩，動物拼拼的 18 關正規挑戰也全部免費。App 包含廣告，動物拼拼的免費提示用完後需觀看獎勵廣告取得提示；可一次購買「免廣告」移除所有廣告，提示也不用再看廣告。免廣告為一次性購買，非訂閱。

今天，就從一個可愛的小挑戰開始。''',
  'whats_new': '全新動物遊樂園，一次收錄動物拼拼、動物消消與動物轉轉。\n• 新版主畫面與 15 種動物朋友。\n• 三款遊戲皆提供簡單、普通模式與進度保存。\n• 各遊戲新增「？」圖文說明。\n• 動物拼拼改為 18 關正規挑戰，新增免費提示，並以使用提示次數與總時間排行。',
  'iap_name': '免廣告', 'iap_description': '一次購買，移除所有廣告，拼圖提示免看廣告。',
 },
 'en': {
  'name': 'Animal Playground: Puzzle Trio',
  'subtitle': 'Block puzzles, match 3 & pairs',
  'promotional_text': 'Meet 15 animal friends in three puzzle games! Fit blocks, swap to match three, or spin rings to find pairs. Relax in Easy or chase your best time and score in Normal.',
  'keywords': 'puzzle,blocks,match3,pairs,rotate,logic,casual,relaxing,cute,brain,spatial,leaderboard',
  'description': '''Cute friends. Three ways to play.

Animal Playground brings three puzzle games into one cozy space. Fit blocks into a square, swap animals to make matches, or spin rings to find pairs. Meet 15 animal friends and choose a game to suit your mood.

ANIMAL TILES — FIND THE PERFECT FIT
Drag shaped pieces onto the board and fill the square without gaps or overlaps. Play through 18 campaign levels, from 5×5 to 10×10.
• Easy: fixed piece orientations, no rotation, and time to think.
• Normal: rotate pieces and challenge your completion time.
• Each level opens with a card listing all of its pieces. The clock starts when the card closes.
• Hints show where some pieces belong. A Normal campaign starts with 3 free hints and adds 1 each time you move up to a bigger grid. After that, watch a rewarded ad for a hint.
• Includes a tutorial, level-select practice, and replays of your last 10 rounds.

ANIMAL POP — SWAP, MATCH, AND COLLECT
Swap animals with their neighbors up, down, left, or right. Line up three or more matching animals in a row or column to clear them. Each level features six animal types and collection goals.
• Easy: no countdown and unlimited Search uses.
• Normal: race the clock, use Search up to three times per run, and aim for a higher score.

ANIMAL SPIN — TURN A RING, FIND A PAIR
Drag along the highlighted ring to bring matching animals together. Two matching neighbors make a pair. Play with three rings and 12 animal types selected from the 15 friends. The active ring changes after each turn.
• Meet each animal's collection goal to advance.
• Easy: untimed play for a relaxed session.
• Normal: a timed challenge to build your score.

PLAY AT YOUR OWN PACE
• Easy and Normal modes in all three games, with separate saved progress.
• Continue an unfinished game or start a new one.
• Illustrated instructions from the question-mark button in each game.
• Light, dark, or system appearance, plus sound and haptic settings.
• Made for iPhone and iPad, in English, Traditional Chinese, and Simplified Chinese.

SEE HOW YOU STACK UP
Normal mode qualifies for online leaderboards. Animal Tiles ranks full campaign clears by fewest hints used, then total time; unfinished runs rank by how far they got. Animal Pop and Animal Spin each compare their own best scores. Easy mode stays off the leaderboards, as do Animal Tiles practice and History replays. Online leaderboards need an internet connection.

All three games are free to play, including all 18 Animal Tiles campaign levels. The app contains ads, and once your free Animal Tiles hints are used up, more hints require a rewarded ad. An optional, one-time Ad-Free purchase removes all ads and the need to watch ads for hints. Ad-Free is not a subscription.

Start with a little challenge. Stay for the cute company.''',
  'whats_new': 'Welcome to Animal Playground, with Animal Tiles, Animal Pop, and Animal Spin in one app.\n• A new home screen and 15 animal friends.\n• Easy and Normal modes with saved progress in all three games.\n• Illustrated instructions in each game.\n• Animal Tiles now has 18 campaign levels, free hints, and leaderboards ranked by hints used and total time.',
  'iap_name': 'Ad-Free', 'iap_description': 'Remove all ads, including ads for hints.',
 },
 'zh-Hans': {
  'name': '动物游乐园：拼拼消消转转',
  'subtitle': '拼图、三消、转圈配对，三种可爱益智玩法',
  'promotional_text': '和 15 种动物朋友一起拼一拼、消一消、转一转！三款益智游戏，简单模式悠闲玩，普通模式挑战时间与分数，随时保存进度，下次接着玩。',
  'keywords': '方块,拼图,三消,配对,旋转,益智,休闲,逻辑,可爱,排行',
  'description': '''可爱动物，三种玩法。

动物游乐园把三款益智游戏放进同一个小天地。和 15 种动物朋友一起填满正方形、交换消除，或转动轨道找配对。想放松一下，还是挑战自己的最佳纪录？选择喜欢的玩法就能开始。

【动物拼拼：每一块，都有刚好的位置】
拖动不同形状的板块，填满盘面，不留空隙、不互相重叠。从 5×5 到 10×10，共 18 关正规挑战。
• 简单模式：板块方向固定，不用旋转，按自己的节奏慢慢拼。
• 普通模式：可以旋转板块，挑战完成时间。
• 每关开始前先列出这关的所有板块，卡片消失后才开始计时。
• 卡关可使用提示，标出部分板块的正确位置。普通模式的正规挑战一开始有 3 次免费提示，每进到更大的方格再送 1 次；用完后可观看奖励广告获取提示。
• 提供教学、选关练习与最近 10 局纪录重玩。

【动物消消：交换一下，让可爱连成一线】
交换上下左右相邻的动物，让三只以上相同动物排成横线或直线就能消除。每关挑选 6 种动物，完成各种动物的收集目标，继续下一关。
• 简单模式不限时，“寻找”不限次数。
• 普通模式有倒计时，每局可使用 3 次“寻找”，挑战更高分数。

【动物转转：转动轨道，找到下一对】
沿着圆弧拖动亮起的轨道，两只相同动物相邻即可消除。3 圈轨道，每局从 15 种动物中挑选 12 种；每次转动后，可转动的轨道也会改变。
• 完成各种动物的收集目标，逐关挑战。
• 简单模式不限时，轻松观察配对。
• 普通模式限时挑战，累积消除分数。

【按自己的节奏玩】
• 三款游戏均提供简单与普通模式，进度分开保存。
• 尚未结束的游戏可继续游玩，也能重新开始。
• 每款游戏右上角都有“？”图文说明。
• 可切换浅色、深色或跟随系统，并调整音效与振动。
• 支持 iPhone、iPad，以及简体中文、繁体中文与英文。

【和大家比一比】
普通模式参与在线排行：动物拼拼的正规挑战全部通关时，先比使用提示的次数、再比总时间，还没全通的比过到第几关；动物消消与动物转转各自比较最佳分数。简单模式不计入排行榜；动物拼拼的选关练习与纪录重玩也不更新在线成绩。排行榜需要联网。

三款游戏都能免费游玩，动物拼拼的 18 关正规挑战也全部免费。App 包含广告，动物拼拼的免费提示用完后需观看奖励广告获取提示；可一次购买“免广告”移除所有广告，提示也不用再看广告。免广告为一次性购买，非订阅。

今天，就从一个可爱的小挑战开始。''',
  'whats_new': '全新动物游乐园，一次收录动物拼拼、动物消消与动物转转。\n• 新版主画面与 15 种动物朋友。\n• 三款游戏均提供简单、普通模式与进度保存。\n• 各游戏新增“？”图文说明。\n• 动物拼拼改为 18 关正规挑战，新增免费提示，并以使用提示次数与总时间排行。',
  'iap_name': '免广告', 'iap_description': '一次购买，移除所有广告，拼图提示免看广告。',
 }
}

REVIEW = '''Animal Playground contains three games: Animal Tiles, Animal Pop, and Animal Spin.
No manual registration, password, or review account is required. Firebase Authentication creates an anonymous user ID for online leaderboards. Leaderboard names are fixed and system-generated; users cannot enter or edit them. The local player sees only "You" in their own leaderboard rows.

1. From the home screen, select a game. Easy and Normal can be selected from the difficulty control or Settings. Each game has illustrated instructions via the top-right question-mark button.
2. Animal Tiles has 18 free campaign levels from 5×5 to 10×10. Each level opens with a card listing its pieces; timing begins when the card closes. Easy uses fixed orientations; Normal permits rotation. The first-launch tutorial, level selection, and History are available.
3. Animal Pop swaps adjacent animals to match three or more. Animal Spin rotates the highlighted ring to match two neighboring animals. Easy is untimed; Normal is timed.
4. Online rankings require a network connection. Only Normal scores qualify. Animal Tiles practice and History replays do not update online rankings.
5. The app contains banner, interstitial, and rewarded ads. A Normal Animal Tiles campaign includes free hints; additional hints (and level-select hints) use rewarded ads. The optional Ad-Free purchase is a non-consumable, not a subscription; all games and campaign levels are accessible without purchasing.
6. To test the purchase, tap Ad-Free at the top right of the home or game screen. Product ID: com.cheninson.SquarePuzzle.fullversion. After purchase, ads are removed, including the rewarded-ad requirement for hints. Restore Purchases is in Settings.
7. Games save unfinished runs locally. There is no cross-device saved-game sync.
8. Debug-only purchase simulation and game test controls are excluded from release builds.
'''

SUPPORT = {
 'zh-Hant': ('支援與聯絡', [
  ('聯絡開發者', f'<p>動物遊樂園（Animal Playground）由 {OWNER} 提供。如遇到遊戲、購買或隱私問題，請寄信至 <a href="mailto:{EMAIL}">{EMAIL}</a>。</p><p>請附上裝置型號、iOS／iPadOS 版本、App 版本、遊戲名稱、難度與問題發生步驟。可附截圖，請先遮蔽個人資料；不要提供密碼或付款卡號。</p>'),
  ('如何繼續遊戲？', '<p>回到主畫面選擇同一款遊戲與難度，依提示繼續尚未結束的一局。簡單與普通模式分開保存。進度儲存在裝置本機，目前沒有跨裝置同步功能。</p>'),
  ('如何購買或恢復免廣告？', '<p>在主畫面或遊戲右上角選擇「免廣告」。這是一次性、非訂閱購買，移除所有廣告，也免除動物拼拼提示的獎勵廣告。已購買時，可使用原購買的 Apple 帳號，在設定按「恢復購買」。三款遊戲與動物拼拼全部 18 關均不需要購買即可遊玩。</p>'),
  ('排行榜沒有更新？', '<p>請確認網路連線與目前使用普通模式。動物拼拼只有正規遊戲更新排行；選關、重玩與簡單模式不計入。動物消消、動物轉轉會在普通模式結束一局後記錄最佳分數。</p>'),
  ('如何查看玩法？', '<p>三款遊戲右上角的「？」提供圖文說明；動物拼拼另有教學關。外觀、音效與震動可在設定調整。</p>'),
  ('資料與刪除請求', f'<p>本機進度、設定與紀錄可隨 App 刪除；這不會自動刪除雲端排行榜資料。需要查詢或刪除排行榜相關資料時，請寄信至 <a href="mailto:{EMAIL}">{EMAIL}</a>，提供排行榜暱稱、遊戲名稱及大約成績與日期，以協助確認紀錄。請勿以真實姓名或聯絡資訊作為公開暱稱。</p>')]),
 'en': ('Support & contact', [
  ('Contact the developer', f'<p>Animal Playground is provided by {OWNER}. For gameplay, purchase, or privacy questions, email <a href="mailto:{EMAIL}">{EMAIL}</a>.</p><p>Include your device model, iOS/iPadOS and app versions, game, difficulty, and steps to reproduce the issue. Screenshots are helpful; remove personal details first. Do not send passwords or payment card information.</p>'),
  ('Continue a game', '<p>Choose the same game and difficulty from the home screen, then continue the unfinished run when prompted. Easy and Normal progress are saved separately on your device. Saved games do not sync across devices.</p>'),
  ('Buy or restore Ad-Free', '<p>Tap Ad-Free at the top right of the home or game screen. This is a one-time, non-subscription purchase. It removes all ads, including rewarded ads for Animal Tiles hints. To restore, use the Apple account that made the purchase and select Restore Purchases in Settings. All three games and all 18 Animal Tiles campaign levels are available without purchasing.</p>'),
  ('Leaderboard not updating?', '<p>Check your internet connection and select Normal mode. Animal Tiles campaign results qualify; practice, History replays, and Easy do not. Animal Pop and Animal Spin record best scores when a Normal-mode run ends.</p>'),
  ('Find the instructions', '<p>Each game has illustrated instructions behind the top-right question-mark button. Animal Tiles also includes a tutorial. Appearance, sound, and haptics can be adjusted in Settings.</p>'),
  ('Data and deletion requests', f'<p>Deleting the app removes its local progress, settings, and records, but does not automatically remove cloud leaderboard records. For access or deletion requests, email <a href="mailto:{EMAIL}">{EMAIL}</a> with your leaderboard nickname, game, and approximate result and date so we can help identify the record. Avoid real names or contact details in public nicknames.</p>')])
}

PRIVACY = {
 'zh-Hant': ('隱私權政策', [
  ('適用範圍', f'<p>本政策適用於 {OWNER} 提供的「動物遊樂園」（Animal Playground），包含動物拼拼、動物消消與動物轉轉。更新日期：2026 年 12 月 9 日。</p>'),
  ('裝置上的遊戲資料', '<p>App 在裝置本機保存難度、設定、暱稱、遊戲進度、未結束的盤面、歷史紀錄、最佳成績與免廣告權益快取。保存進度不等於雲端備份或跨裝置同步。</p>'),
  ('線上服務與排行榜', '<p>App 使用 Google Firebase 的匿名驗證、Firestore、Remote Config 與 App Check。無須手動註冊或輸入電子郵件、密碼；Firebase 仍會建立匿名使用者識別碼，以維持排行榜紀錄及服務安全。</p><p>排行榜傳送使用者識別碼、暱稱、完成時間或分數、遊戲／關卡資訊與更新時間。其他玩家可在排行榜看到暱稱及成績，請勿在暱稱填寫真實姓名、電話或電子郵件。這些紀錄與匿名識別碼相連，並非完全無法識別的資料。服務也可能處理 IP 位址、App 安裝識別及裝置驗證等技術資訊，用於連線、設定與防止濫用。詳見 <a href="https://firebase.google.com/support/privacy">Firebase 隱私資訊</a>。</p>'),
  ('廣告與同意選項', '<p>免費版本使用 Google AdMob 提供橫幅、插頁與獎勵廣告。動物拼拼提示使用獎勵廣告。廣告服務可能處理 IP 位址推估的概略位置、裝置或 App 識別碼、廣告顯示與互動資料，以及當機、效能等診斷資料，以提供、衡量廣告及防止詐欺；實際處理取決於 SDK、廣告設定、地區與同意狀態。這不代表 App 要求存取精確 GPS 位置。</p><p>App 使用 Google UMP 在適用情況顯示同意訊息。若服務要求提供廣告隱私選項，可從 App 設定開啟。裝置層級的追蹤權限由 iOS 控制；未取得允許時，不得以 IDFA 進行需該權限的追蹤。購買免廣告後，App 不再請求或展示廣告。詳見 <a href="https://policies.google.com/privacy">Google 隱私權政策</a>及 <a href="https://developers.google.com/admob/ios/privacy/data-disclosure">AdMob 資料揭露</a>。</p>'),
  ('購買與支援聯絡', '<p>免廣告由 Apple App Store／StoreKit 處理。App 會驗證交易與購買權益以提供及恢復功能；開發者不會取得付款卡號。若你寄送支援信件，我們會使用你提供的電子郵件、問題說明與附件處理該請求，請避免傳送不必要的個人資料。</p>'),
  ('保存、分享與刪除', f'<p>本機資料通常隨 App 刪除；排行榜雲端紀錄不會因此自動移除。排行榜資料會保留供排名與維護，直到刪除、紀錄重設或提出可確認的刪除請求。Firebase、Google 廣告及 Apple 依各自服務需要處理資料，資料可能在你所在國家以外處理。</p><p>要查詢、更正或請求刪除資料，請聯絡 <a href="mailto:{EMAIL}">{EMAIL}</a>，提供暱稱、遊戲名稱與大約成績／日期。我們可能需要更多資訊來確認紀錄與請求人；匿名驗證及裝置遺失可能限制可確認的範圍。</p>'),
  ('兒童與政策更新', '<p>本 App 是一般受眾的益智遊戲，並非專為兒童設計的服務。若你認為兒童提供了不應保存的資料，請聯絡開發者協助處理。當功能或資料處理方式改變時，本政策會更新並標示日期。</p>'),
  ('聯絡方式', f'<p>{OWNER} · <a href="mailto:{EMAIL}">{EMAIL}</a></p>')]),
 'en': ('Privacy policy', [
  ('Scope', f'<p>This policy applies to Animal Playground, provided by {OWNER}, including Animal Tiles, Animal Pop, and Animal Spin. Updated December 9, 2026.</p>'),
  ('Game data on your device', '<p>The app stores difficulty, preferences, nicknames, progress, unfinished boards, history, best results, and cached Ad-Free entitlement on your device. Saved progress is not a cloud backup or cross-device synchronization service.</p>'),
  ('Online services and leaderboards', '<p>The app uses Google Firebase Authentication (anonymous sign-in), Firestore, Remote Config, and App Check. You do not manually register or enter an email or password, but Firebase creates an anonymous user identifier for leaderboard continuity and service security.</p><p>Leaderboard submissions include this identifier, nickname, time or score, game/level details, and update time. Other players can see leaderboard nicknames and results. Avoid real names and contact details in nicknames. Records are linked to an anonymous identifier and are not fully de-identified. Services may process IP addresses, app installation identifiers, and device attestation information for connectivity, configuration, and abuse prevention. See <a href="https://firebase.google.com/support/privacy">Firebase privacy information</a>.</p>'),
  ('Advertising and consent', '<p>The free version uses Google AdMob banner, interstitial, and rewarded ads. Animal Tiles hints use rewarded ads. Advertising services may process approximate location inferred from IP addresses, device or app identifiers, ad impressions and interactions, and crash/performance diagnostics to deliver and measure ads and prevent fraud. Processing depends on SDKs, advertising settings, region, and consent. This does not mean the app requests precise GPS access.</p><p>Google UMP presents consent messages where applicable. Advertising privacy choices are available in Settings when required by the service. iOS controls device tracking permissions; IDFA cannot be used for tracking that requires permission unless it is granted. After Ad-Free is purchased, the app stops requesting and showing ads. See <a href="https://policies.google.com/privacy">Google Privacy Policy</a> and <a href="https://developers.google.com/admob/ios/privacy/data-disclosure">AdMob data disclosure</a>.</p>'),
  ('Purchases and support', '<p>Apple App Store/StoreKit processes Ad-Free purchases. The app verifies transactions and entitlements to provide and restore the feature. The developer does not receive your payment card number. If you email support, we use the email address, issue description, and attachments you provide to handle the request. Please avoid unnecessary personal information.</p>'),
  ('Retention, sharing, and deletion', f'<p>Local data is normally removed when the app is deleted; cloud leaderboard records are not automatically deleted. Leaderboard records are retained for rankings and maintenance until deletion, a record reset, or a verifiable deletion request. Firebase, Google advertising services, and Apple process information as needed for their services, potentially outside your country.</p><p>For access, correction, or deletion requests, contact <a href="mailto:{EMAIL}">{EMAIL}</a> with your nickname, game, and approximate result/date. We may need more information to identify the record and verify the request. Anonymous sign-in and loss of a device can limit what can be verified.</p>'),
  ('Children and policy changes', '<p>This is a general-audience puzzle app, not a service specifically directed at children. Contact the developer if you believe a child has provided information that should not be retained. This policy will be updated and dated when features or data practices change.</p>'),
  ('Contact', f'<p>{OWNER} · <a href="mailto:{EMAIL}">{EMAIL}</a></p>')])
}

SUPPORT['zh-Hans'] = ('支持与联系', [
 ('联系开发者', f'<p>动物游乐园（Animal Playground）由 {OWNER} 提供。如遇到游戏、购买或隐私问题，请发邮件至 <a href="mailto:{EMAIL}">{EMAIL}</a>。</p><p>请附上设备型号、iOS／iPadOS 版本、App 版本、游戏名称、难度与问题发生步骤。可附截图，请先遮盖个人信息；不要提供密码或付款卡号。</p>'),
 ('如何继续游戏？', '<p>返回主画面选择同一款游戏与难度，按提示继续尚未结束的一局。简单与普通模式分开保存。进度保存在设备本地，目前没有跨设备同步功能。</p>'),
 ('如何购买或恢复免广告？', '<p>在主画面或游戏右上角选择“免广告”。这是一次性、非订阅购买，移除所有广告，也免除动物拼拼提示的奖励广告。已购买时，可使用原购买的 Apple 账户，在设置点击“恢复购买”。三款游戏与动物拼拼全部 18 关均无需购买即可游玩。</p>'),
 ('排行榜没有更新？', '<p>请确认网络连接并使用普通模式。动物拼拼只有正规游戏更新排行；选关、重玩与简单模式不计入。动物消消、动物转转会在普通模式结束一局后记录最佳分数。</p>'),
 ('如何查看玩法？', '<p>三款游戏右上角的“？”提供图文说明；动物拼拼另有教学关。外观、音效与振动可在设置调整。</p>'),
 ('数据与删除请求', f'<p>本地进度、设置与记录可随 App 删除；这不会自动删除云端排行榜数据。需要查询或删除排行榜相关数据时，请发邮件至 <a href="mailto:{EMAIL}">{EMAIL}</a>，提供排行榜昵称、游戏名称及大致成绩与日期，以协助确认记录。请勿将真实姓名或联系信息用作公开昵称。</p>')])

PRIVACY['zh-Hans'] = ('隐私政策', [
 ('适用范围', f'<p>本政策适用于 {OWNER} 提供的“动物游乐园”（Animal Playground），包含动物拼拼、动物消消与动物转转。更新日期：2026 年 12 月 9 日。</p>'),
 ('设备上的游戏数据', '<p>App 在设备本地保存难度、设置、昵称、游戏进度、未结束的盘面、历史记录、最佳成绩与免广告权益缓存。保存进度不等于云端备份或跨设备同步。</p>'),
 ('在线服务与排行榜', '<p>App 使用 Google Firebase 的匿名身份验证、Firestore、Remote Config 与 App Check。无需手动注册或输入电子邮件、密码；Firebase 仍会创建匿名用户标识符，以维持排行榜记录及服务安全。</p><p>排行榜传送用户标识符、昵称、完成时间或分数、游戏／关卡信息与更新时间。其他玩家可在排行榜看到昵称及成绩，请勿在昵称填写真实姓名、电话或电子邮件。这些记录与匿名标识符相连，并非完全无法识别的数据。服务也可能处理 IP 地址、App 安装标识及设备验证等技术信息，用于连接、设置与防止滥用。详见 <a href="https://firebase.google.com/support/privacy">Firebase 隐私信息</a>。</p>'),
 ('广告与同意选项', '<p>免费版本使用 Google AdMob 提供横幅、插页与奖励广告。动物拼拼提示使用奖励广告。广告服务可能处理 IP 地址推测的大致位置、设备或 App 标识符、广告展示与互动数据，以及崩溃、性能等诊断数据，以提供、衡量广告及防止欺诈；实际处理取决于 SDK、广告设置、地区与同意状态。这不代表 App 要求访问精确 GPS 位置。</p><p>App 使用 Google UMP 在适用情况下显示同意消息。若服务要求提供广告隐私选项，可从 App 设置打开。设备层级的跟踪权限由 iOS 控制；未取得允许时，不得以 IDFA 进行需该权限的跟踪。购买免广告后，App 不再请求或展示广告。详见 <a href="https://policies.google.com/privacy">Google 隐私政策</a>及 <a href="https://developers.google.com/admob/ios/privacy/data-disclosure">AdMob 数据披露</a>。</p>'),
 ('购买与支持联系', '<p>免广告由 Apple App Store／StoreKit 处理。App 会验证交易与购买权益以提供及恢复功能；开发者不会获取付款卡号。若你发送支持邮件，我们会使用你提供的电子邮件、问题说明与附件处理该请求，请避免发送不必要的个人信息。</p>'),
 ('保存、共享与删除', f'<p>本地数据通常随 App 删除；排行榜云端记录不会因此自动移除。排行榜数据会保留用于排名与维护，直到删除、记录重置或提出可确认的删除请求。Firebase、Google 广告及 Apple 根据各自服务需要处理数据，数据可能在你所在国家以外处理。</p><p>要查询、更正或请求删除数据，请联系 <a href="mailto:{EMAIL}">{EMAIL}</a>，提供昵称、游戏名称与大致成绩／日期。我们可能需要更多信息来确认记录与请求人；匿名身份验证及设备丢失可能限制可确认的范围。</p>'),
 ('儿童与政策更新', '<p>本 App 是面向一般受众的益智游戏，并非专为儿童设计的服务。若你认为儿童提供了不应保存的数据，请联系开发者协助处理。当功能或数据处理方式改变时，本政策会更新并标注日期。</p>'),
 ('联系方式', f'<p>{OWNER} · <a href="mailto:{EMAIL}">{EMAIL}</a></p>')])

def page(kind, lang, title, sections):
    en = lang == 'en'
    file = f'{kind}{"-en" if en else "-zh-Hans" if lang=="zh-Hans" else ""}.html'
    other = f'{kind}{"" if en else "-en"}.html'
    home = 'en.html' if en else 'index.html'
    brand = 'Animal Playground' if en else '动物游乐园' if lang=='zh-Hans' else '動物遊樂園'
    nav = [('support-en.html' if en else 'support.html', 'Support' if en else '支援與聯絡'), ('privacy-en.html' if en else 'privacy.html', 'Privacy policy' if en else '隱私權政策')]
    html = f'''<!doctype html><html lang="{lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>{escape(title)} | {brand}</title><meta name="description" content="{escape(brand+' '+title)}"><link rel="icon" href="assets/icon.png"><link rel="stylesheet" href="style.css"><style>main.document{{max-width:820px;padding-block:38px 64px}}.document h1{{font-size:clamp(2rem,6vw,3rem)}}.document h2{{font-size:1.4rem;margin-top:32px}}.document p{{color:var(--muted);overflow-wrap:anywhere}}.document a{{text-decoration:underline}}.document section{{margin-block:30px}}header nav{{flex-wrap:wrap}}</style></head><body><header class="shell"><a class="brand" href="{home}"><img src="assets/icon.png" width="44" height="44" alt=""><span>{brand}</span></a><nav aria-label="{'Navigation' if en else '導覽'}">{''.join(f'<a href="{url}">{label}</a>' for url,label in nav)}<a href="{other}" lang="{'zh-Hant' if en else 'en'}">{'繁體中文' if en else 'English'}</a></nav></header><main class="shell document"><h1>{escape(title)}</h1>{''.join(f'<section><h2>{escape(h)}</h2>{body}</section>' for h,body in sections)}</main><footer class="shell"><a href="{home}">{'Back to Animal Playground' if en else '回到動物遊樂園'}</a> · {OWNER}</footer></body></html>'''
    if lang=='zh-Hans':
        html=html.replace('support.html','support-zh-Hans.html').replace('privacy.html','privacy-zh-Hans.html').replace('支援與聯絡','支持与联系').replace('隱私權政策','隐私政策').replace('回到動物遊樂園','返回介绍页（繁體中文）').replace('導覽','导航')
    (WEB/file).write_text(html, encoding='utf-8')

def main():
    counts = {}
    for lang, copy in COPY.items():
        folder = STORE/lang
        folder.mkdir(parents=True,exist_ok=True)
        for field, limit in [('name',30),('subtitle',30),('promotional_text',170),('description',4000),('whats_new',4000),('iap_name',30),('iap_description',45)]:
            assert len(copy[field])<=limit,(lang,field,len(copy[field]),limit)
        assert len(copy['keywords'].encode('utf-8'))<=100
        en = lang=='en'
        suffix = '-en' if en else '-zh-Hans' if lang=='zh-Hans' else ''
        copy.update(marketing_url=BASE+('/en.html' if en else '/'),support_url=BASE+f'/support{suffix}.html',privacy_policy_url=BASE+f'/privacy{suffix}.html')
        for field,value in copy.items():
            (folder/f'{field}.txt').write_text(value+'\n',encoding='utf-8')
        counts[lang]={k:({'characters':len(v),'bytes':len(v.encode('utf-8'))}) for k,v in copy.items()}
        labels = {'name':'名稱','subtitle':'副標題','promotional_text':'宣傳文字','description':'描述','keywords':'關鍵字','marketing_url':'行銷 URL','support_url':'支援 URL','privacy_policy_url':'隱私權政策 URL','whats_new':'此版本的新功能（更新版使用；首次上架不需）','iap_name':'免廣告內購名稱','iap_description':'免廣告內購描述'}
        combined = '\n\n'.join(f'{labels.get(k,k)}\n{v}' for k,v in copy.items())
        (folder/'AppStore-Ready-to-Paste.txt').write_text(combined+'\n',encoding='utf-8')
    (STORE/'metadata.json').write_text(json.dumps(COPY,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    (STORE/'character-counts.json').write_text(json.dumps(counts,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    (STORE/'review-notes.txt').write_text(REVIEW,encoding='utf-8')
    shared = dict(bundle_id='com.cheninson.SquarePuzzle',version='1.0',copyright='2026 '+OWNER,primary_language='en-US',primary_category='Games',game_subcategories=['Puzzle','Casual'],review_contact_email=EMAIL,review_sign_in_required=False,iap_product_id='com.cheninson.SquarePuzzle.fullversion',iap_type='Non-Consumable',iap_reference_name='Animal Playground Ad-Free')
    (STORE/'shared.json').write_text(json.dumps(shared,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    (STORE/'submission-notes.txt').write_text('''動物遊樂園 App Store 資料 — 2026-12-09
版權：2026 Chen Jen Hsien
Bundle ID：com.cheninson.SquarePuzzle；目前專案版本 1.0／build 1。
主要分類建議：遊戲（Games）；遊戲子分類：益智（Puzzle）、休閒（Casual）。
三語文案在各語言的 AppStore-Ready-to-Paste.txt；審查備註在 review-notes.txt。
內購：非消耗型，產品 ID com.cheninson.SquarePuzzle.fullversion。名稱與描述在各語言 iap_name／iap_description.txt。
不填寫或更改價格；未送出 App 審查或內購審查。首次上架不需要「此版本的新功能」。
審查聯絡人姓名可用 Chen Jen Hsien、電子郵件 cheninson@gmail.com；電話需使用本人可聯絡的號碼，不杜撰。
App 隱私問卷不能選「不收集資料」：目前有 Firebase 識別碼／暱稱／排行榜遊戲成績與 AdMob SDK。
Firebase 使用者 ID、暱稱與成績彼此連結，用於 App 功能；不應宣稱全部資料都與使用者無關。
AdMob 可能涉及概略位置、裝置識別碼、廣告與互動資料、診斷資料；應依實際封存版本的 SDK Privacy Report、同意與廣告設定逐項確認用途、身分連結與追蹤。
目前原始碼未發現 ATT 授權請求，不可僅憑 UMP 或匿名登入就填「不追蹤」。追蹤問題需要確認正式廣告設定。
年齡分級由 App Store 問卷產生，不預先宣稱 4+；一般益智內容，沒有聊天、暴力、賭博或抽獎功能。公開排行榜只顯示系統產生的固定名稱，自己的名稱不顯示。
不將 App 標記為兒童類別，除非另行完成適用要求與設定。
未宣稱 VoiceOver 等無障礙支援；需經實測才能勾選。

規格參考（2026-12-09 查閱）：
https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/
https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/
https://developer.apple.com/help/app-store-connect/reference/in-app-purchases-and-subscriptions/in-app-purchase-information/
https://developer.apple.com/app-store/app-privacy-details/
https://developers.google.com/admob/ios/privacy/data-disclosure
''',encoding='utf-8')
    for kind,content in [('support',SUPPORT),('privacy',PRIVACY)]:
        for lang,(title,sections) in content.items():
            page(kind,lang,title,sections)
    print('Prepared 3 localizations, review/IAP copy and 6 support/privacy pages.')
    print(json.dumps({lang:{k:v['characters'] for k,v in c.items() if k in ['name','subtitle','promotional_text','description']} for lang,c in counts.items()},ensure_ascii=False))

if __name__=='__main__':
    main()
