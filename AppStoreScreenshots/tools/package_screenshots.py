#!/usr/bin/env python3
"""Validate native screenshots, retain capture provenance, and make upload archives."""
from pathlib import Path
import argparse, hashlib, json, struct, zipfile
ROOT=Path(__file__).resolve().parents[2]
PLANS={
 'standard':('AnimalPlayground-AppStore-Screenshots',{
  'iPhone-medium-1206x2622':(1206,2622), 'iPhone-large-1320x2868':(1320,2868),
  'iPad-13-inch-2064x2752':(2064,2752)}),
 'duo':('AnimalPlayground-iPhone-Duo',{
  'iPhone-Duo-outer-1398x2034':(1398,2034), 'iPhone-Duo-inner-2007x2853':(2007,2853)})}
p=argparse.ArgumentParser();p.add_argument('--only',choices=PLANS);p.add_argument('--date',default='2026-12-15');a=p.parse_args()
for manifest,base in [('source-manifest.json',ROOT),('shared-games-source-manifest.json',ROOT/'Packages/Games')]:
    baseline=json.loads((ROOT/'AppStoreScreenshots/tools'/manifest).read_text())
    changed=[name for name,h in baseline.items() if not (base/name).is_file() or hashlib.sha256((base/name).read_bytes()).hexdigest()!=h]
    assert not changed,('Production sources changed since staging',changed)
for key,(prefix,devices) in PLANS.items():
    if a.only and key!=a.only:continue
    folder=ROOT/'AppStoreScreenshots'/(prefix+'-'+a.date)
    records=[]
    for language in ['zh-Hant','en']:
        for device,expected in devices.items():
            files=sorted((folder/language/device).glob('*.png'))
            assert len(files)==(8 if device.startswith('iPhone-large') else 10),(language,device,len(files))
            for f in files:
                content=f.read_bytes();size=struct.unpack('>II',content[16:24])
                assert size==expected and content[24:26]==bytes([8,2]),f
                audit=folder/'checks'/language/device/(f.stem+'.json')
                state=json.loads(audit.read_text());assert state['pid']>0
                assert (round(state['width']*(2 if device.startswith('iPad') else 3)),round(state['height']*(2 if device.startswith('iPad') else 3)))==expected
                reused=f.stem in ['03-animal-pop','04-animal-spin']
                if reused:
                    assert state['captureDate']=='2026-12-09'
                    old=ROOT/'AppStoreScreenshots'/(prefix+'-2026-12-09')/f.relative_to(folder)
                    assert old.read_bytes()==content,('Retained game image changed',f)
                else:
                    assert state['captureDate']==a.date and state['campaignLevels']==18
                    assert state['previewStyle']=='full-piece-card-auto-start-2s'
                    assert state['lockedPieces']==0 and not state['timerRunning']
                    if f.stem=='07-before-start':assert state['awaitingStart']
                records.append(dict(file=str(f.relative_to(folder)),width=size[0],height=size[1],format='8-bit RGB PNG',alpha=False,
                    captureDate=state['captureDate'],reused=reused,sha256=hashlib.sha256(content).hexdigest(),audit=str(audit.relative_to(folder))))
    (folder/'manifest.json').write_text(json.dumps(records,ensure_ascii=False,indent=2)+'\n')
    for manifest in ['source-manifest.json','shared-games-source-manifest.json']:
        shutil_source=ROOT/'AppStoreScreenshots/tools'/manifest
        (folder/manifest).write_bytes(shutil_source.read_bytes())
    for name in ['GenerateFixtures.swift','CaptureScene.swift']:
        (folder/name).write_bytes((ROOT/'AppStoreScreenshots/tools'/name).read_bytes())
    (folder/'capture-fixtures.json').write_bytes(Path('/private/tmp/AnimalPlaygroundCapture-20261215/SquarePuzzle/capture-fixtures.json').read_bytes())
    refreshed=sum(not r['reused'] for r in records)
    device_lines='\n'.join(f'{name}：{w}×{h}' for name,(w,h) in devices.items())
    (folder/'README.txt').write_text(f'''動物遊樂園 / Animal Playground — {a.date} 截圖更新

共 {len(records)} 張原生直式 RGB PNG（繁體中文／英文），其中 {refreshed} 張重新擷取。
{device_lines}

本次更新動物拼拼：18 關、最新最少格數與大板塊規則、完整板塊開局卡片（約 2 秒自動開始）、提示與排行規則。
01-home 主畫面；02-animal-puzzle 普通模式；05-puzzle-large 10×10 · 12 塊；06-puzzle-easy 簡單模式；
07-before-start 完整板塊開局卡片；08-level-select 18 關選關；09-history 示範紀錄；10-tutorial 獨立教學。
03-animal-pop 與 04-animal-spin 沿用 2026-12-09 原圖，保留日期與來源紀錄。
大尺寸 iPhone 提供 8 張新版畫面，未混入不同尺寸的消消／轉轉圖片。

上傳方式：選擇語言與裝置資料夾內的原始 PNG（每組最多 10 張）；overview／preview 僅供挑圖，不要上傳。
原始圖沒有縮放、行銷合成或透明度。已核對 Apple 公開尺寸表（2026-12-15）。
https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/

以最新原生遊戲渲染器與正式出題程式生成有效示範盤面；開局卡片只暫停自動開始以利擷取。
使用獨立 StoreCapture App，不修改正式遊戲與個人存檔，不連線 Firebase／廣告，排除 Debug 專用入口。
manifest.json 記錄尺寸、SHA-256、來源日期；checks/ 記錄執行狀態。未上傳 App Store Connect。
沿用圖片保留原版面狀態（包含先前動物消消在 Duo 外螢幕／iPad 的裁切問題）。
''')
    archive=folder.with_suffix('.zip')
    with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
        for f in sorted(folder.rglob('*')):
            if f.is_file() and f.name!='.DS_Store':z.write(f,f.relative_to(folder.parent))
    with zipfile.ZipFile(archive) as z:
        assert z.testzip() is None
        assert sum(f.endswith('.png') and ('/zh-Hant/' in f or '/en/' in f) for f in z.namelist())==len(records)
    print('PASS:',folder.name,len(records),'native RGB PNG;',refreshed,'refreshed; retained game SHA-256 verified; ZIP integrity;',round(archive.stat().st_size/1024/1024,1),'MB')
