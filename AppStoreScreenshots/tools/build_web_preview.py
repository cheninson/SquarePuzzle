#!/usr/bin/env python3
"""Refresh the existing bilingual Animal Playground website from current assets."""
from pathlib import Path
from html import escape
import hashlib, json, shutil, struct
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'Website/animal-tiles'
STANDARD=ROOT/'AppStoreScreenshots/AnimalPlayground-AppStore-Screenshots-2026-12-09'
DUO=ROOT/'AppStoreScreenshots/AnimalPlayground-iPhone-Duo-2026-12-09'
ASSETS=OUT/'assets'
ASSETS.mkdir(parents=True,exist_ok=True)
for name,path in [('hero.png','PlaygroundLogo.imageset/PlaygroundLogo.png'),('icon.png','AppIcon.appiconset/AppIcon.png')]:
    shutil.copy2(ROOT/'SquarePuzzle/Assets.xcassets'/path,ASSETS/name)
# Old exports have been backed up before this update. Ship only referenced captures.
shots=ASSETS/'screenshots'
if shots.exists():shutil.rmtree(shots)
DEVICES={
 'iphone':(STANDARD,'iPhone-medium-1206x2622',['01-home','02-animal-puzzle','03-animal-pop','04-animal-spin','07-before-start','08-level-select']),
 'ipad':(STANDARD,'iPad-13-inch-2064x2752',['01-home','02-animal-puzzle','04-animal-spin']),
 'duo-outer':(DUO,'iPhone-Duo-outer-1398x2034',['01-home','02-animal-puzzle']),
 'duo-inner':(DUO,'iPhone-Duo-inner-2007x2853',['01-home','02-animal-puzzle'])}
COPY={
 'zh-Hant':dict(file='index.html',other='en.html',language='English',name='動物遊樂園',tag='ANIMAL PLAYGROUND',
 title='動物遊樂園 Animal Playground｜拼一拼、消一消、轉一轉',
 description='動物拼拼、動物消消、動物轉轉，三款可愛動物益智遊戲。選擇簡單或普通模式，在 iPhone 與 iPad 上享受拼圖、三消與軌道配對。',
 nav=['三款遊戲','兩種步調','實際畫面','常見問題'],eyebrow='拼一拼、消一消、轉一轉',headline='可愛動物，<br>三種玩法。',
 lead='想慢慢拼出一個正方形，交換動物湊成一排，還是轉動軌道找一對？15 種動物朋友，在同一個遊樂園陪你玩。',cta='認識三款遊戲',cta2='看最新遊戲畫面',
 stats=[('3','款益智遊戲'),('15','種動物朋友'),('簡單 · 普通','依心情選擇步調')],
 games_heading='今天想玩哪一款？',games_intro='從主畫面直接選擇喜歡的玩法，三款遊戲都能在簡單與普通模式之間切換。',
 games=[('puzzle','動物拼拼','把每一塊，放進剛好的位置。','拖曳不同形狀的板塊、調整方向，填滿整個正方形。',
 ['從 5×5 到 10×10，共 24 關正規挑戰。','簡單模式方向固定；普通模式可旋轉並計時。','卡關可用提示，標出部分板塊的正確位置。'],'02-animal-puzzle'),
 ('pop','動物消消','交換一下，讓可愛連成一線。','交換上下左右相鄰的動物，讓三隻以上一樣的動物排成直線就能消除。',
 ['每關隨機挑選 6 種動物，完成各種動物的收集目標。','普通模式有倒數，消除會補回一點時間。','「尋找」普通模式一局可用 3 次，簡單模式不限次數。'],'03-animal-pop'),
 ('spin','動物轉轉','轉動軌道，讓相同的動物靠在一起。','沿著圓弧拖曳亮起的軌道，兩隻一樣的動物相鄰即可消除。',
 ['3 圈軌道，每局從 15 種朋友裡挑選 12 種動物。','每次轉動後，會隨機換成另一圈可以轉動。','完成各種動物的收集目標，繼續挑戰下一關。'],'04-animal-spin')],
 modes_heading='今天想放鬆，還是挑戰一下？',modes_intro='從主畫面的難度按鈕切換。簡單模式不列入排行榜；普通模式依各款遊戲的規則比時間或分數。',
 mode_headers=['遊戲','簡單模式','普通模式'],mode_rows=[('動物拼拼','方向固定，慢慢拼合','可旋轉、計時；正規遊戲比較完成時間'),('動物消消','不限時，尋找不限次數','限時挑戰；尋找一局 3 次，比較分數'),('動物轉轉','不限時，輕鬆找配對','限時挑戰，累積收集與消除分數')],
 preview_label='動物拼拼 · 開始前預覽',preview_heading='準備好了，再開始。',preview_body='開始前只清楚露出部分板塊，其餘保持模糊。按下「開始拼圖」後才會揭露全部板塊，並開始計時。',
 screenshots_heading='看看現在的遊樂園',screenshots_intro='新版主畫面、三款遊戲與不同螢幕的實際畫面。點選圖片可查看原始截圖。',
 devices=[('iphone','iPhone'),('ipad','iPad'),('duo-outer','Duo 外螢幕'),('duo-inner','Duo 內螢幕')],
 captions={'01-home':'新版主畫面','02-animal-puzzle':'動物拼拼','03-animal-pop':'動物消消','04-animal-spin':'動物轉轉','07-before-start':'開始前模糊預覽','08-level-select':'關卡選擇'},
 gallery_label='選擇要看的螢幕',gallery_count='張畫面',
 ranking_heading='一個排行榜，各有擅長的挑戰。',
 rankings=[('動物拼拼，比完成時間','普通模式的正規遊戲提供全破總時間與單局最佳時間排行。選關練習、重玩不更新線上成績；放棄或超時不列入單局排行，正規遊戲總時間則以上限計入該關。'),('動物消消、動物轉轉，比分數','普通模式結束一局後，依各款遊戲的最佳分數參與排名。想悠閒地玩，選擇簡單模式即可，不會列入排行榜。')],
 ranking_note='線上排行榜需要網路連線。三款遊戲的成績依各自規則分開比較。',
 faq_heading='開始前，你可能想知道',faqs=[('三款遊戲都能免費玩嗎？','三款遊戲都能免費遊玩，動物拼拼的 24 關正規挑戰也全部免費。遊戲包含廣告，可一次購買「免廣告」移除所有廣告，動物拼拼的提示也不用再看廣告。'),('第一次玩，要從哪裡開始？','先從主畫面選一款喜歡的遊戲。每款遊戲右上角都有「？」圖文說明，可以隨時查看；動物拼拼另有獨立教學關。'),('可以玩到一半，下次再繼續嗎？','可以。動物拼拼會保存盤面與正規遊戲進度；動物消消與動物轉轉也會保留尚未結束的一局，回來時可選擇繼續或重新開始。簡單與普通模式的進度分開保存。'),('動物拼拼的提示會怎麼計分？','普通模式提示加時會隨已玩的時間逐漸減少，到該盤面的提示門檻後不再加時。每關平常可提示一次，超時後另有額外提示選項。'),('三款遊戲都會計入排行榜嗎？','只有普通模式會參與排行。動物拼拼比較正規遊戲完成時間，動物消消與動物轉轉比較分數；簡單模式、動物拼拼的選關練習與紀錄重玩不更新線上成績。'),('可以調整外觀、音效和震動嗎？','可以在設定選擇淺色、深色或跟隨系統，也能開關音效與震動。動物圖案會固定顯示，方便辨認不同板塊與配對。'),('有哪些語言？','App 支援繁體中文、簡體中文與英文；本介紹頁提供繁體中文及英文版本。')],
 footer='動物遊樂園 / Animal Playground · 內容與畫面更新：2026-12-09',skip='跳到主要內容'),
 'en':dict(file='en.html',other='index.html',language='繁體中文',name='Animal Playground',tag='動物遊樂園',
 title='Animal Playground｜Fit, pop, and spin',
 description='Animal Tiles, Animal Pop, and Animal Spin: three cute animal puzzle games in one playground. Pick Easy or Normal mode and play on iPhone or iPad.',
 nav=['The games','Your pace','Screenshots','Questions'],eyebrow='FIT, POP, AND SPIN',headline='Fit, pop,<br>and spin.',
 lead='Fit pieces into a square, swap animals into a line, or turn a track to make a pair. Meet 15 animal friends in one colorful playground.',cta='Meet the three games',cta2='See the latest screens',
 stats=[('3','puzzle games'),('15','animal friends'),('Easy · Normal','choose your pace')],
 games_heading='What would you like to play?',games_intro='Choose a game straight from the home screen. All three games offer Easy and Normal modes.',
 games=[('puzzle','Animal Tiles','A perfect little place for every piece.','Drag different shapes into the board, find the right orientation, and fill the square.',
 ['24 campaign levels, from 5×5 to 10×10.','Fixed orientations in Easy; rotation and timing in Normal.','Hints show the correct positions of several pieces.'],'02-animal-puzzle'),
 ('pop','Animal Pop','A little swap. A lovely line.','Swap neighboring animals up, down, left, or right. Match three or more in a straight line to clear them.',
 ['Each level picks 6 animal types with collection goals to complete.','Normal mode has a countdown; clearing animals adds a little time.','Search can be used 3 times per Normal run, or without limit in Easy.'],'03-animal-pop'),
 ('spin','Animal Spin','Turn a track. Bring a pair together.','Drag along the highlighted track. Two identical neighboring animals make a match.',
 ['3 tracks, with 12 animal types chosen from the 15 friends each run.','After every turn, a different track is chosen at random.','Meet each animal’s collection goal to reach the next level.'],'04-animal-spin')],
 modes_heading='A quiet moment, or a little challenge?',modes_intro='Switch difficulty from the home screen. Easy mode stays off the leaderboards. Normal mode ranks time or score according to the game.',
 mode_headers=['Game','Easy','Normal'],mode_rows=[('Animal Tiles','Fixed orientations; relaxed fitting','Rotate and race the clock; campaign time rankings'),('Animal Pop','Untimed; unlimited Search','Timed; 3 Searches per run; score rankings'),('Animal Spin','Untimed matching','Timed collection and matching; score rankings')],
 preview_label='ANIMAL TILES · BEFORE YOU START',preview_heading='Ready when you are.',preview_body='Only a few pieces are clear before you start; the others stay blurred. Tap Start to reveal every piece and start the clock.',
 screenshots_heading='Step inside the playground',screenshots_intro='See the latest home screen, the three games, and real captures on different displays. Select an image to open the original screenshot.',
 devices=[('iphone','iPhone'),('ipad','iPad'),('duo-outer','Duo outer'),('duo-inner','Duo inner')],
 captions={'01-home':'Playground home','02-animal-puzzle':'Animal Tiles','03-animal-pop':'Animal Pop','04-animal-spin':'Animal Spin','07-before-start':'Blurred start preview','08-level-select':'Level selection'},
 gallery_label='Choose a display',gallery_count='screens',
 ranking_heading='Different games. Your kind of challenge.',
 rankings=[('Animal Tiles ranks completion time','Normal-mode campaigns offer total completion and single-level best-time rankings. Level-select practice and History replays do not update online scores. Giving up or timing out does not qualify for single-level rankings; the campaign total includes that round at its score cap.'),('Animal Pop and Animal Spin rank scores','Finish a Normal-mode run to submit your best score for that game. Pick Easy mode for a relaxed, untimed session that stays off the leaderboards.')],
 ranking_note='Online leaderboards need an internet connection. Each game’s results are compared separately.',
 faq_heading='Good to know before you play',faqs=[('Are all three games free?','Yes. All three games are free to play, including all 24 Animal Tiles campaign levels. The app contains ads. A one-time Ad-Free purchase removes all ads, including the need to watch an ad for Animal Tiles hints.'),('Where should I start?','Choose a game from the home screen. Each game has a question-mark button at the top right for an illustrated guide. Animal Tiles also has a separate tutorial round.'),('Can I continue later?','Yes. Animal Tiles saves your board and campaign progress. Animal Pop and Animal Spin preserve an unfinished run, so you can continue or start over. Easy and Normal progress are saved separately.'),('How are Animal Tiles hints scored?','In Normal mode, the hint’s time penalty gradually decreases as you play and reaches zero at the board’s hint threshold. Each round normally offers one hint, with extra hint options after timing out.'),('Do all games have leaderboards?','Only Normal mode qualifies. Animal Tiles compares campaign completion times; Animal Pop and Animal Spin compare scores. Easy mode, Animal Tiles level-select practice, and History replays do not update online scores.'),('Can I adjust appearance, sound, and haptics?','Settings lets you choose light, dark, or system appearance and toggle sound and haptics. Animal artwork is always shown to help distinguish pieces and matches.'),('Which languages are available?','The app supports English, Traditional Chinese, and Simplified Chinese. This website is available in English and Traditional Chinese.')],
 footer='Animal Playground / 動物遊樂園 · Content and screens updated December 9, 2026',skip='Skip to main content')}

def shot(language,device,scene):
    base,folder,_=DEVICES[device]
    source=base/language/folder/(scene+'.png')
    target=ASSETS/'screenshots'/language/device/(scene+'.png');target.parent.mkdir(parents=True,exist_ok=True)
    if not target.exists():shutil.copy2(source,target)
    w,h=struct.unpack('>II',source.read_bytes()[16:24])
    return dict(src=str(target.relative_to(OUT)),width=w,height=h,caption=COPY[language]['captions'][scene])

def figure(item,eager=False):
    e=escape
    return f'<figure><a href="{e(item["src"])}" target="_blank" rel="noopener"><img src="{e(item["src"])}" width="{item["width"]}" height="{item["height"]}" alt="{e(item["caption"])}" loading="{"eager" if eager else "lazy"}" decoding="async"></a><figcaption>{e(item["caption"])}</figcaption></figure>'

for lang,t in COPY.items():
    e=escape
    gallery={device:[shot(lang,device,scene) for scene in plan[2]] for device,plan in DEVICES.items()}
    cards=[]
    for kind,name,tag,body,points,scene in t['games']:
        cards.append(f'<article class="game-card {kind}" id="{kind}"><div class="game-copy"><h3>{e(name)}</h3><p class="game-tag">{e(tag)}</p><p>{e(body)}</p><ul>'+''.join(f'<li>{e(p)}</li>' for p in points)+'</ul></div>'+figure(shot(lang,'iphone',scene))+'</article>')
    stats=''.join(f'<div><strong>{e(value)}</strong><span>{e(label)}</span></div>' for value,label in t['stats'])
    rows=''.join('<tr>'+''.join(f'<{tag}{" scope=\"row\"" if tag=="th" else ""}>{e(value)}</{tag}>' for tag,value in zip(['th','td','td'],row))+'</tr>' for row in t['mode_rows'])
    modes='<div class="table-scroll"><table><thead><tr>'+''.join(f'<th scope="col">{e(h)}</th>' for h in t['mode_headers'])+'</tr></thead><tbody>'+rows+'</tbody></table></div>'
    device_buttons=''.join(f'<button type="button" data-device="{device}" aria-pressed="{str(device=="iphone").lower()}" aria-controls="gallery">{e(label)}</button>' for device,label in t['devices'])
    rankings=''.join(f'<div><h3>{e(title)}</h3><p>{e(body)}</p></div>' for title,body in t['rankings'])
    faq=''.join(f'<details><summary>{e(q)}</summary><p>{e(a)}</p></details>' for q,a in t['faqs'])
    gallery_json=json.dumps(gallery,ensure_ascii=False).replace('<','\\u003c')
    html=f'''<!doctype html>
<html lang="{lang}">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>{e(t['title'])}</title><meta name="description" content="{e(t['description'])}"><meta name="theme-color" content="#111827"><link rel="icon" href="assets/icon.png"><link rel="stylesheet" href="style.css"><link rel="alternate" hreflang="zh-Hant" href="index.html"><link rel="alternate" hreflang="en" href="en.html"><script defer src="gallery.js"></script></head>
<body><a class="skip" href="#main">{e(t['skip'])}</a>
<header class="shell"><a class="brand" href="{t['file']}"><img src="assets/icon.png" width="44" height="44" alt=""><span>{e(t['name'])}<small>{e(t['tag'])}</small></span></a><nav aria-label="{'主要導覽' if lang=='zh-Hant' else 'Main navigation'}"><a href="#games">{e(t['nav'][0])}</a><a href="#modes">{e(t['nav'][1])}</a><a href="#screens">{e(t['nav'][2])}</a><a href="#faq">{e(t['nav'][3])}</a><a class="language" href="{t['other']}" lang="{'en' if lang=='zh-Hant' else 'zh-Hant'}">{e(t['language'])}</a></nav></header>
<main id="main"><section class="hero shell"><div><p class="eyebrow">{e(t['eyebrow'])}</p><h1>{t['headline']}</h1><p class="lead">{e(t['lead'])}</p><div class="actions"><a class="button" href="#games">{e(t['cta'])}</a><a class="text-button" href="#screens">{e(t['cta2'])}</a></div></div><img class="hero-art" src="assets/hero.png" alt="{e(t['name'])}" width="1536" height="1024" fetchpriority="high"></section>
<div class="stats shell">{stats}</div>
<section class="shell section" id="games"><p class="eyebrow">ANIMAL PLAYGROUND</p><h2>{e(t['games_heading'])}</h2><p class="section-intro">{e(t['games_intro'])}</p><div class="games">{''.join(cards)}</div></section>
<section class="shell section modes" id="modes"><h2>{e(t['modes_heading'])}</h2><p class="section-intro">{e(t['modes_intro'])}</p>{modes}</section>
<section class="preview-band"><div class="shell preview"><div><p class="eyebrow">{e(t['preview_label'])}</p><h2>{e(t['preview_heading'])}</h2><p>{e(t['preview_body'])}</p></div>{figure(shot(lang,'iphone','07-before-start'))}</div></section>
<section class="shell section" id="screens"><h2>{e(t['screenshots_heading'])}</h2><p class="section-intro">{e(t['screenshots_intro'])}</p><div class="devices" role="group" aria-label="{e(t['gallery_label'])}" hidden>{device_buttons}</div><p class="gallery-status" id="gallery-status" aria-live="polite" data-count-label="{e(t['gallery_count'])}">iPhone · 6 {e(t['gallery_count'])}</p><div class="gallery" id="gallery" data-count="6">{''.join(figure(item) for item in gallery['iphone'])}</div><script type="application/json" id="gallery-data">{gallery_json}</script></section>
<section class="shell ranking"><h2>{e(t['ranking_heading'])}</h2><div class="rankings">{rankings}</div><p class="muted">{e(t['ranking_note'])}</p></section>
<section class="shell section" id="faq"><h2>{e(t['faq_heading'])}</h2><div class="faq">{faq}</div></section></main><footer class="shell">{e(t['footer'])}<p><a href="{'support.html' if lang=='zh-Hant' else 'support-en.html'}">{'支援與聯絡' if lang=='zh-Hant' else 'Support & contact'}</a> · <a href="{'privacy.html' if lang=='zh-Hant' else 'privacy-en.html'}">{'隱私權政策' if lang=='zh-Hant' else 'Privacy policy'}</a></p></footer></body></html>'''
    (OUT/t['file']).write_text(html)
(OUT/'gallery.js').write_text('''
(() => {
  const controls = document.querySelector('.devices');
  const grid = document.getElementById('gallery');
  const status = document.getElementById('gallery-status');
  const source = document.getElementById('gallery-data');
  if (!controls || !grid || !status || !source) return;
  let galleries;
  try { galleries = JSON.parse(source.textContent); } catch { return; }
  controls.hidden = false;
  controls.addEventListener('click', event => {
    const button = event.target.closest('button[data-device]');
    if (!button || !controls.contains(button)) return;
    const entries = galleries[button.dataset.device];
    if (!Array.isArray(entries) || entries.length === 0) return;
    const fragment = document.createDocumentFragment();
    entries.forEach(entry => {
      const figure = document.createElement('figure');
      const link = document.createElement('a');
      link.href = entry.src; link.target = '_blank'; link.rel = 'noopener';
      const image = document.createElement('img');
      image.src = entry.src; image.alt = entry.caption;
      image.width = entry.width; image.height = entry.height;
      image.loading = 'lazy'; image.decoding = 'async';
      const caption = document.createElement('figcaption');
      caption.textContent = entry.caption;
      link.append(image); figure.append(link, caption); fragment.append(figure);
    });
    grid.replaceChildren(fragment);
    grid.dataset.count = String(entries.length);
    controls.querySelectorAll('button[data-device]').forEach(item => item.setAttribute('aria-pressed', String(item === button)));
    status.textContent = `${button.textContent} · ${entries.length} ${status.dataset.countLabel}`;
  });
})();
''')
(OUT/'style.css').write_text('''
:root{color-scheme:dark;--bg:#111827;--surface:#1b2537;--mint:#84dec5;--peach:#ffb08a;--lavender:#bdb0f5;--text:#f9fafb;--muted:#afbacd;--line:#334155;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI","PingFang TC",sans-serif;font-size:16px;line-height:1.75}*{box-sizing:border-box}html{scroll-behavior:smooth;scroll-padding-top:24px}body{margin:0;background:var(--bg);color:var(--text)}[hidden]{display:none!important}a{color:inherit}a:focus-visible,button:focus-visible,summary:focus-visible{outline:3px solid var(--mint);outline-offset:5px}.shell{width:min(1160px,calc(100% - 48px));margin-inline:auto}header{display:flex;align-items:center;justify-content:space-between;padding-block:24px;gap:22px}.brand{display:flex;gap:12px;align-items:center;text-decoration:none;font-weight:700;line-height:1.3}.brand img{border-radius:12px}.brand small{display:block;color:var(--muted);font-size:.875rem;font-weight:400;margin-top:4px}nav{display:flex;align-items:center;gap:22px;font-size:.9375rem;flex-wrap:wrap}nav a{text-decoration:none}nav a:hover{color:var(--mint)}.language{border:1px solid var(--line);padding:6px 14px;border-radius:999px}.hero{display:grid;grid-template-columns:1fr 1fr;gap:40px;align-items:center;padding-block:54px 68px}.eyebrow{color:var(--mint);font-size:.875rem;letter-spacing:.07em;font-weight:600;margin:0 0 16px}h1{font-size:clamp(2.7rem,5.5vw,4.6rem);line-height:1.17;letter-spacing:-.035em;margin:0 0 28px}h2{font-size:clamp(1.65rem,3.3vw,2.4rem);line-height:1.35;letter-spacing:-.025em;margin:0 0 20px}h3{font-size:1.35rem;line-height:1.35;margin:0 0 12px}.lead{color:var(--muted);font-size:1.125rem;margin:0;max-width:540px}.hero-art{width:100%;height:auto;filter:drop-shadow(0 20px 44px rgba(189,176,245,.1))}.actions{display:flex;align-items:center;gap:24px;margin-top:30px;flex-wrap:wrap}.button{background:var(--mint);color:var(--bg);padding:12px 22px;border-radius:12px;font-weight:700;text-decoration:none}.button:hover{background:#adeddc}.text-button{text-underline-offset:5px}.stats{display:grid;grid-template-columns:repeat(3,1fr);border-block:1px solid var(--line);padding:25px 0;gap:24px}.stats div{text-align:center}.stats strong{display:block;color:var(--mint);font-size:1.8rem;line-height:1.5}.stats div:nth-child(2) strong{color:var(--peach)}.stats div:nth-child(3) strong{color:var(--lavender)}.stats span{font-size:.9375rem;color:var(--muted)}.section{padding-block:76px}.section-intro{max-width:800px;color:var(--muted);margin:0 0 30px}.games{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:22px}.game-card{--game:var(--mint);background:var(--surface);border:1px solid var(--line);border-top:3px solid var(--game);border-radius:20px;overflow:hidden;padding:26px 22px 22px;display:flex;flex-direction:column}.game-card.pop{--game:var(--peach)}.game-card.spin{--game:var(--lavender)}.game-card h3{color:var(--game);font-size:1.65rem}.game-tag{font-weight:600;color:var(--text)!important}.game-copy>p{color:var(--muted)}.game-copy ul{padding-left:20px;color:var(--muted);font-size:1rem;margin-bottom:28px}.game-copy li+li{margin-top:8px}figure{margin:0;min-width:0}figure img{display:block;width:100%;height:auto;border:1px solid var(--line);border-radius:18px}figure a{display:block}figcaption{color:var(--muted);font-size:.875rem;text-align:center;margin-top:9px}.game-card figure{margin-top:auto}.game-card figure img{max-height:430px;width:auto;max-width:100%;margin-inline:auto}.modes{padding-top:0}.table-scroll{overflow-x:auto;border:1px solid var(--line);border-radius:16px}table{border-collapse:collapse;width:100%;text-align:left;background:var(--surface)}th,td{padding:18px 22px;border-bottom:1px solid var(--line)}thead th{color:var(--mint);font-size:1.05rem}tbody th{font-weight:600;white-space:nowrap}td{color:var(--muted)}tbody tr:last-child>*{border:0}.preview-band{background:#182234;border-block:1px solid var(--line)}.preview{display:grid;grid-template-columns:1fr 270px;gap:80px;align-items:center;padding-block:48px}.preview>div>p:not(.eyebrow){color:var(--muted);max-width:620px}.preview figure img{max-height:530px;width:auto;max-width:100%;margin-inline:auto}.devices{display:flex;gap:10px;flex-wrap:wrap;margin-top:28px}.devices button{font:inherit;font-size:1rem;padding:9px 17px;border:1px solid var(--line);border-radius:999px;background:var(--surface);color:var(--text);cursor:pointer}.devices button[aria-pressed=true]{background:var(--mint);color:var(--bg);border-color:var(--mint);font-weight:600}.devices button:hover{border-color:var(--mint)}.gallery-status{color:var(--muted);font-size:.875rem;margin:15px 0 26px}.gallery{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:30px 22px;align-items:start}.gallery[data-count="2"]{grid-template-columns:repeat(2,minmax(0,1fr));max-width:820px;margin-inline:auto}.gallery img{background:var(--surface)}.ranking{border-left:3px solid var(--mint);padding:28px 32px;background:var(--surface);border-radius:0 18px 18px 0}.rankings{display:grid;grid-template-columns:1fr 1fr;gap:40px}.rankings h3{font-size:1.1875rem}.rankings p,.muted{color:var(--muted)}.muted{font-size:.9375rem}.faq{max-width:940px}details{border-bottom:1px solid var(--line);padding:20px 0}summary{cursor:pointer;font-size:1.0625rem;font-weight:600}details p{color:var(--muted);margin:14px 0 0;max-width:880px}footer{border-top:1px solid var(--line);padding-block:28px;color:var(--muted);font-size:.875rem}.skip{position:absolute;left:12px;top:-80px;z-index:9;background:var(--mint);color:var(--bg);padding:10px}.skip:focus{top:12px}@media(max-width:980px){header{align-items:flex-start;flex-wrap:wrap}nav{gap:18px}.hero{gap:24px}.games{gap:14px}.game-card{padding:22px 16px}.game-card h3{font-size:1.4rem}.game-card figure img{max-height:350px}}@media(max-width:720px){.shell{width:calc(100% - 36px)}header{padding-block:20px}nav{gap:14px;font-size:.875rem}.hero{grid-template-columns:1fr;padding-block:28px 42px}.hero-art{max-width:440px;justify-self:center}.hero h1{font-size:clamp(2.6rem,10vw,3.8rem)}.stats{gap:10px}.stats strong{font-size:1.25rem}.stats span{font-size:.875rem}.section{padding-block:52px}.games{grid-template-columns:1fr;gap:24px}.game-card{padding:26px 22px}.game-card h3{font-size:1.65rem}.game-card figure img{max-height:470px}.modes{padding-top:0}th,td{padding:14px;min-width:140px}.preview{grid-template-columns:1fr;gap:24px}.preview figure img{max-height:480px}.gallery{grid-template-columns:repeat(2,minmax(0,1fr));gap:24px 14px}.gallery[data-count="2"]{max-width:100%}.ranking{padding:24px}.rankings{grid-template-columns:1fr;gap:20px}.actions{gap:18px}}@media(prefers-reduced-motion:reduce){html{scroll-behavior:auto}}
''')
(OUT/'README.txt').write_text('''動物遊樂園 / Animal Playground 網頁 — 2026-12-09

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
''')
manifest=[]
for p in sorted(OUT.rglob('*')):
    if p.is_file() and p.name!='asset-manifest.json':manifest.append(dict(file=str(p.relative_to(OUT)),bytes=p.stat().st_size,sha256=hashlib.sha256(p.read_bytes()).hexdigest()))
(OUT/'asset-manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
print('Updated bilingual Animal Playground pages:',OUT)
print('Screenshot assets:',len(list(shots.rglob('*.png'))))
