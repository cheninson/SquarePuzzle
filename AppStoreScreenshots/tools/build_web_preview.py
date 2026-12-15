#!/usr/bin/env python3
"""Refresh native screenshot assets without regenerating user-edited website copy."""
from pathlib import Path
import argparse, hashlib, json, shutil, struct
ROOT=Path(__file__).resolve().parents[2]
p=argparse.ArgumentParser()
p.add_argument('--date', default='2026-12-15')
a=p.parse_args()
OUT=ROOT/'Website/animal-tiles'
STANDARD=ROOT/'AppStoreScreenshots'/('AnimalPlayground-AppStore-Screenshots-'+a.date)
DUO=ROOT/'AppStoreScreenshots'/('AnimalPlayground-iPhone-Duo-'+a.date)
DEVICES={
 'iphone':(STANDARD,'iPhone-medium-1206x2622',['01-home','02-animal-puzzle','03-animal-pop','04-animal-spin','07-before-start','08-level-select']),
 'ipad':(STANDARD,'iPad-13-inch-2064x2752',['01-home','02-animal-puzzle','04-animal-spin']),
 'duo-outer':(DUO,'iPhone-Duo-outer-1398x2034',['01-home','02-animal-puzzle']),
 'duo-inner':(DUO,'iPhone-Duo-inner-2007x2853',['01-home','02-animal-puzzle'])}
records=[]
for lang in ['zh-Hant','en']:
    for device,(source,folder,scenes) in DEVICES.items():
        for scene in scenes:
            src=source/lang/folder/(scene+'.png')
            content=src.read_bytes()
            width,height=struct.unpack('>II',content[16:24])
            assert content[24:26]==bytes([8,2]),src
            dst=OUT/'assets/screenshots'/lang/device/src.name
            dst.parent.mkdir(parents=True,exist_ok=True)
            shutil.copy2(src,dst)
            records.append(dict(file=str(dst.relative_to(OUT)),source=str(src.relative_to(ROOT)),width=width,height=height,sha256=hashlib.sha256(content).hexdigest()))
(OUT/'README.txt').write_text(f'''動物遊樂園 / Animal Playground 網頁 — {a.date}

index.html：繁體中文；en.html：English。沿用既有版型與網址。
更新動物拼拼：18 關、新板塊規則、完整板塊開局卡片（約 2 秒自動開始）、免費／廣告提示與提示次數優先排行。
iPhone、iPad、Duo 內／外螢幕的主畫面與拼拼截圖重新擷取；消消與轉轉沿用 2026-12-09 原圖。
網站文字以 HTML 為準；build_web_preview.py 只更新圖片與清單，避免覆蓋人工修改。

本機預覽：python3 -m http.server 8768 --bind 127.0.0.1
公開網址：https://squrepuzzle-animal-playground.web.app/
Firebase 專案：squrepuzzle；Hosting 網站：squrepuzzle-animal-playground。
部署：在 Website 目錄執行 firebase deploy --only hosting --project squrepuzzle。
''')
manifest=[]
for f in sorted(OUT.rglob('*')):
    if f.is_file() and f.name not in ['asset-manifest.json','screenshot-sources.json']:
        manifest.append(dict(file=str(f.relative_to(OUT)),bytes=f.stat().st_size,sha256=hashlib.sha256(f.read_bytes()).hexdigest()))
(OUT/'asset-manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
(OUT/'screenshot-sources.json').write_text(json.dumps(records,ensure_ascii=False,indent=2)+'\n')
print('Updated',len(records),'native website screenshots; preserved existing HTML/CSS/JS.')
