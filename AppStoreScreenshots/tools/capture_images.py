#!/usr/bin/env python3
"""Capture current game screens from the isolated native SpriteKit host."""
from pathlib import Path
import subprocess, time, argparse, struct, json, tempfile, shutil
ROOT = Path(__file__).resolve().parents[2]
BUNDLE = 'com.cheninson.SquarePuzzle.StoreCapture'
DEVICES = {
    'iphone': ('AA15A7E8-97F1-44A9-AEB9-2547CE0FB6D5', 'iPhone-medium-1206x2622', (1206, 2622)),
    'iphone-large': ('36E40EC1-12D9-41CF-B6F7-CBDE033DB375', 'iPhone-large-1320x2868', (1320, 2868)),
    'ipad': ('924B49AE-C91C-4AF0-9E18-D8244AECD279', 'iPad-13-inch-2064x2752', (2064, 2752)),
    'duo-outer': ('5AF3BDE7-3A95-4C37-8F76-E0C05B713825', 'iPhone-Duo-outer-1398x2034', (1398, 2034)),
    'duo-inner': ('5AF3BDE7-3A95-4C37-8F76-E0C05B713825', 'iPhone-Duo-inner-2007x2853', (2007, 2853)),
}
DISPLAYS = {'duo-outer': '1', 'duo-inner': '3'}
SCENES = [('home', '01-home'), ('normal', '02-animal-puzzle'),
          ('pop', '03-animal-pop'), ('spin', '04-animal-spin'),
          ('large', '05-puzzle-large'), ('easy', '06-puzzle-easy'),
          ('before-start', '07-before-start'), ('levels', '08-level-select'),
          ('history', '09-history'), ('tutorial', '10-tutorial')]
p = argparse.ArgumentParser()
p.add_argument('--only-device', choices=DEVICES)
p.add_argument('--only-language', choices=['zh-Hant', 'en'])
p.add_argument('--only-scene', choices=[s for s, _ in SCENES])
p.add_argument('--output', type=Path)
p.add_argument('--puzzle-only', action='store_true', help='Reuse the existing Animal Pop and Animal Spin captures')
p.add_argument('--app', type=Path, default=Path('/private/tmp/AnimalPlaygroundCaptureBuild-20261215/Build/Products/Debug-iphonesimulator/SquarePuzzle.app'))
args = p.parse_args()
OUT = (args.output or ROOT/'AppStoreScreenshots'/('AnimalPlayground-iPhone-Duo-2026-12-15' if args.only_device in DISPLAYS else 'AnimalPlayground-AppStore-Screenshots-2026-12-15')).resolve()

def run(*command):
    result = subprocess.run(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if result.returncode:
        raise RuntimeError(f'{command}: {result.stderr}')
    return result.stdout.strip()

for device, (udid, folder, expected) in DEVICES.items():
    if args.only_device and device != args.only_device: continue
    if device in DISPLAYS and not args.only_device: continue
    # Keep an already running simulator available; boot only the capture device.
    state = json.loads(run('xcrun', 'simctl', 'list', 'devices', '-j'))['devices']
    current = next(d for devices in state.values() for d in devices if d['udid'] == udid)
    if current['state'] != 'Booted': run('xcrun', 'simctl', 'boot', udid)
    run('xcrun', 'simctl', 'bootstatus', udid, '-b')
    run('xcrun', 'simctl', 'install', udid, str(args.app))
    container = Path(run('xcrun', 'simctl', 'get_app_container', udid, BUNDLE, 'data'))
    try:
        run('xcrun', 'simctl', 'status_bar', udid, 'override', '--time', '9:41', '--dataNetwork', 'wifi',
            '--wifiMode', 'active', '--wifiBars', '3', '--batteryState', 'discharging', '--batteryLevel', '100')
        for language, locale in [('zh-Hant', 'zh_TW'), ('en', 'en_US')]:
            if args.only_language and language != args.only_language: continue
            directory = OUT/language/folder
            directory.mkdir(parents=True, exist_ok=True)
            for scene, name in SCENES:
                if args.only_scene and scene != args.only_scene: continue
                if args.puzzle_only and scene in ['pop', 'spin']: continue
                launched = run('xcrun', 'simctl', 'launch', '--terminate-running-process', udid, BUNDLE,
                               '-captureScene', scene, '-AppleLanguages', f'({language})', '-AppleLocale', locale)
                pid = int(launched.rsplit(':', 1)[1].strip())
                ready = container/'Documents/capture-ready.json'
                deadline = time.monotonic() + 45
                while True:
                    try: record = json.loads(ready.read_text())
                    except (FileNotFoundError, json.JSONDecodeError): record = {}
                    if record.get('pid') == pid: break
                    if time.monotonic() > deadline: raise RuntimeError(f'Capture did not render: {device}/{scene}')
                    time.sleep(.15)
                if device not in DISPLAYS: assert record['topInset'] > 0, record
                else:
                    assert (round(record['width'] * 3), round(record['height'] * 3)) == expected, ('Wrong Duo pose', record)
                if scene in ['pop', 'spin']:
                    assert record['arcade'] == scene
                else:
                    assert record['campaignLevels'] == 18
                    assert record['previewStyle'] == 'full-piece-card-auto-start-2s'
                    assert record['lockedPieces'] == 0
                    assert not record['timerRunning']
                    if scene == 'before-start': assert record['awaitingStart']
                audit = OUT/'checks'/language/folder
                audit.mkdir(parents=True, exist_ok=True)
                (audit/(name+'.json')).write_text(json.dumps(record, ensure_ascii=False, indent=2)+'\n')
                time.sleep(.35)
                file = directory/(name+'.png')
                # CoreSimulator's daemon cannot write directly into Desktop under macOS privacy rules.
                with tempfile.TemporaryDirectory(prefix='animal-native-capture-', dir='/private/tmp') as temporary:
                    native = Path(temporary)/file.name
                    run('xcrun', 'simctl', 'io', udid, 'screenshot',
                        *(['--display='+DISPLAYS[device]] if device in DISPLAYS else []), str(native))
                    shutil.copy2(native, file)
                run('/private/tmp/snapsquare-opaque-png', str(file))
                header = file.read_bytes()[:33]
                width, height = struct.unpack('>II', header[16:24])
                assert (width, height) == expected, (file, width, height, expected)
                assert header[25] == 2, ('PNG must be RGB without alpha', file)
                print(f'{language} | {folder} | {file.name} | {width}×{height} | RGB PNG', flush=True)
    finally:
        run('xcrun', 'simctl', 'status_bar', udid, 'clear')
print('Capture complete:', OUT, flush=True)
