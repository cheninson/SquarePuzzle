#!/usr/bin/env python3
"""Validate and package the current native screenshot deliverables."""
from pathlib import Path
import argparse, hashlib, json, struct, zipfile
ROOT = Path(__file__).resolve().parents[2]
PLANS = {
    'standard': ('AnimalPlayground-AppStore-Screenshots-2026-12-09', {
        'iPhone-medium-1206x2622': (1206,2622), 'iPad-13-inch-2064x2752': (2064,2752)}),
    'duo': ('AnimalPlayground-iPhone-Duo-2026-12-09', {
        'iPhone-Duo-outer-1398x2034': (1398,2034), 'iPhone-Duo-inner-2007x2853': (2007,2853)})}
p=argparse.ArgumentParser();p.add_argument('--only',choices=PLANS);args=p.parse_args()
# Screenshot scaffolding must never mutate production or shared game sources.
for manifest,base in [('source-manifest.json',ROOT),('shared-games-source-manifest.json',ROOT.parent/'KillingTime/Packages/Games')]:
    baseline=json.loads((ROOT/'AppStoreScreenshots/tools'/manifest).read_text())
    changed=[name for name,h in baseline.items() if not (base/name).is_file() or hashlib.sha256((base/name).read_bytes()).hexdigest()!=h]
    assert not changed, ('Sources changed since capture staging',changed)
for key,(name,devices) in PLANS.items():
    if args.only and key!=args.only:continue
    folder=ROOT/'AppStoreScreenshots'/name
    assert not list(folder.glob('**/iPhone-large-*'))
    records=[]
    for language in ['zh-Hant','en']:
        for device,expected in devices.items():
            files=sorted((folder/language/device).glob('*.png'));assert len(files)==10,(language,device,len(files))
            for f in files:
                content=f.read_bytes();size=struct.unpack('>II',content[16:24])
                assert size==expected and content[24:26]==bytes([8,2]),f
                audit=folder/'checks'/language/device/(f.stem+'.json')
                state=json.loads(audit.read_text());assert state['pid']>0
                if 'Duo' in device:assert (round(state['width']*3),round(state['height']*3))==expected
                records.append(dict(file=str(f.relative_to(folder)),width=size[0],height=size[1],format='8-bit RGB PNG',alpha=False,sha256=hashlib.sha256(content).hexdigest(),audit=str(audit.relative_to(folder))))
    assert len(records)==40
    (folder/'manifest.json').write_text(json.dumps(records,ensure_ascii=False,indent=2)+'\n')
    for manifest in ['source-manifest.json','shared-games-source-manifest.json']:
        (folder/manifest).write_bytes((ROOT/'AppStoreScreenshots/tools'/manifest).read_bytes())
    device_lines='\n'.join(f'{name}：{w}×{h}' for name,(w,h) in devices.items())
    (folder/'README.txt').write_text(f'''動物遊樂園 / Animal Playground — 2026-12-09 新版截圖

共 40 張原生直式 RGB PNG：繁體中文、英文各 20 張；各裝置／語言 10 張。
{device_lines}

01-home：新版三款遊戲主畫面
02-animal-puzzle：動物拼拼（普通模式）
03-animal-pop：動物消消（實際遊戲畫面）
04-animal-spin：動物轉轉（實際遊戲畫面）
05-puzzle-large：10×10 大盤面
06-puzzle-easy：簡單模式
07-before-start：開始前模糊預覽
08-level-select：關卡選擇
09-history：我的紀錄
10-tutorial：獨立教學關

本包沒有 iPhone-large-1320x2868。
請上傳語言／裝置資料夾裡的原始 PNG；overview、preview 只供挑圖，未縮放原始截圖。
圖片使用最新正式遊戲的真實介面與有效示範盤面；未加入行銷文字或重畫假介面。
擷取使用獨立 StoreCapture App，不影響正式 App 的盤面、購買或排行；未上傳 App Store Connect。
Swift 編譯條件排除開發版專用測試入口；截圖 App 不啟動 Firebase 或廣告連線。
checks/ 為執行狀態；manifest.json 含原生尺寸、格式與 SHA-256。

已知原始版面問題：動物消消以固定盤面寬高配置，在 Duo 外螢幕出現下方裁切，目標區也有系統列重疊；iPad 的搜尋工具文字接近／超出底部。這是目前程式的實際畫面，截圖沒有以縮放或修圖掩蓋。是否修正正式程式仍待使用者回覆。

Apple 尺寸參考：https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/
''')
    archive=folder.with_suffix('.zip')
    with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
        for f in sorted(folder.rglob('*')):
            if f.is_file() and f.name!='.DS_Store':z.write(f,f.relative_to(folder.parent))
    with zipfile.ZipFile(archive) as z:
        assert z.testzip() is None
        uploads=[f for f in z.namelist() if '/zh-Hant/' in f or '/en/' in f]
        assert sum(f.endswith('.png') for f in uploads)==40
        assert not any('iPhone-large-' in f for f in z.namelist())
    print('PASS:',name,'40 native RGB screenshots; audit records; source hashes; ZIP integrity;',round(archive.stat().st_size/1024/1024,1),'MB')
    print(archive)
