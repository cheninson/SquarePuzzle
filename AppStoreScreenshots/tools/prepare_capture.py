#!/usr/bin/env python3
"""Stage an isolated simulator host using the real game renderer and valid sample games."""
from pathlib import Path
import shutil, json, random, hashlib, re
ROOT = Path(__file__).resolve().parents[2]
STAGE = Path('/private/tmp/AnimalPlaygroundCapture-20261209')
STAGE.mkdir(exist_ok=True)
for pattern in ['*.plist', '*.entitlements']:
    for file in ROOT.glob(pattern):
        shutil.copy2(file, STAGE / file.name)
for folder in ['SquarePuzzle', 'SquarePuzzle.xcodeproj']:
    target = STAGE / folder
    if target.exists():
        shutil.rmtree(target)
    shutil.copytree(ROOT / folder, target, ignore=shutil.ignore_patterns('xcuserdata'))
project = STAGE / 'SquarePuzzle.xcodeproj/project.xcproj'
s = project.read_text().replace('com.cheninson.SquarePuzzle', 'com.cheninson.SquarePuzzle.StoreCapture')
s = s.replace('../KillingTime/Packages/Games', str((ROOT.parent / 'KillingTime/Packages/Games').resolve()))
# The isolated screenshot host never connects to Firebase; compile the existing
# canImport fallback rather than building unused backend SDKs.
project_data = json.loads(re.sub(r',\s*([}\]])', r'\1', s))
project_data['packages'] = [p for p in project_data['packages'] if 'firebase-ios-sdk' not in p.get('repository', '')]
for target in project_data['targets']:
    target['package-product-members'] = [p for p in target['package-product-members'] if p.get('package') != 'firebase-ios-sdk']
project.write_text(json.dumps(project_data, indent=2) + '\n')
# This host makes no ad or backend requests. Production sources are never edited.
(STAGE / 'SquarePuzzle/MyApp.swift').write_text('''import UIKit
import SpriteKit
import KTCore
@main final class CaptureApp: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        if let bundle = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundle)
        }
        UserDefaults.standard.set(false, forKey: "SquarePuzzle.premium.unlocked")
        GameSettings.savedMode = .hard
        TutorialProgress.isDone = true
        return true
    }
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Store Capture", sessionRole: session.role)
        configuration.delegateClass = CaptureWindow.self
        return configuration
    }
}
final class CaptureWindow: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .dark
        let args = ProcessInfo.processInfo.arguments
        let key = args.firstIndex(of: "-captureScene").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } ?? "home"
        if key == "pop" || key == "spin" {
            let game: ArcadeGame = key == "pop" ? .match3 : .gemSpin
            let controller = game.makeViewController(resume: false, onClosed: {})
            window.rootViewController = controller
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                (controller as? GameHostControllable)?.hostDidPause()
                controller.view.layoutIfNeeded()
                let inset = window.safeAreaInsets
                let record: [String: Any] = ["pid": ProcessInfo.processInfo.processIdentifier,
                    "width": window.bounds.width, "height": window.bounds.height,
                    "topInset": inset.top, "bottomInset": inset.bottom,
                    "arcade": key, "checks": ["Current production arcade controller; isolated bundle; timer held for screenshot"]]
                let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                if let data = try? JSONSerialization.data(withJSONObject: record) {
                    try? data.write(to: folder.appendingPathComponent("capture-ready.json"), options: .atomic)
                }
            }
        } else {
            window.rootViewController = CaptureViewController()
        }
        window.makeKeyAndVisible()
        self.window = window
    }
}
final class CaptureLaunchController: UIViewController {
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override func viewDidLoad() {
        super.viewDidLoad()
        let launch = UIStoryboard(name: "LaunchScreen", bundle: .main).instantiateInitialViewController()!
        addChild(launch)
        view.addSubview(launch.view)
        launch.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            launch.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            launch.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            launch.view.topAnchor.constraint(equalTo: view.topAnchor),
            launch.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        launch.didMove(toParent: self)
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            let record: [String: Any] = ["pid": ProcessInfo.processInfo.processIdentifier,
                "width": self.view.bounds.width, "height": self.view.bounds.height,
                "topInset": self.view.window?.safeAreaInsets.top ?? self.view.safeAreaInsets.top]
            let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            if let data = try? JSONSerialization.data(withJSONObject: record) {
                try? data.write(to: folder.appendingPathComponent("capture-ready.json"), options: .atomic)
            }
        }
    }
}
final class CaptureViewController: UIViewController {
    private var game: GameScene?
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override func loadView() {
        let canvas = SKView()
        canvas.ignoresSiblingOrder = true
        canvas.backgroundColor = BrandArtwork.background
        view = canvas
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let canvas = view as? SKView, canvas.bounds.width > 0 else { return }
        if let game {
            game.size = canvas.bounds.size
            game.refreshStoreCaptureLayout()
        } else {
            let scene = GameScene(size: canvas.bounds.size)
            scene.scaleMode = .resizeFill
            canvas.presentScene(scene)
            game = scene
            scene.prepareStoreCapture()
        }
    }
}
''')
# SwiftUI source remains compiled but is not instantiated in the capture host.
scene_path = STAGE / 'SquarePuzzle/Game/GameScene.swift'
s = scene_path.read_text().replace('var result = view?.safeAreaInsets ?? .zero',
    'var result = view?.window?.safeAreaInsets ?? view?.safeAreaInsets ?? .zero')
s = s.replace('final class GameScene: SKScene {', 'final class GameScene: SKScene {\n    private var captureFrameCount = 0\n    private var captureCheckResults: [String] = []')
s += (ROOT / 'AppStoreScreenshots/tools/CaptureScene.swift').read_text()
scene_path.write_text(s)

palette = [.44, .65, .09, .015, .76, .32, .54, .93, .13, .60, .04, .82, .24, .48, .69]
def normalized(cells):
    x, y = min(c[0] for c in cells), min(c[1] for c in cells)
    return sorted((c-x, r-y) for c, r in cells)
def canonical(cells):
    result=[]
    for _ in range(4):
        cells=normalized(cells)
        result.append(tuple(cells))
        cells=[(-r,c) for c,r in cells]
    return min(result)
def puzzle(n,k,seed):
    rng=random.Random(seed)
    best=None
    for attempt in range(1200):
        allcells={(c,r) for c in range(n) for r in range(n)}
        starts=rng.sample(sorted(allcells),k)
        groups=[{c} for c in starts]
        free=allcells-set(starts)
        weights=[rng.uniform(.8,1.2) for _ in range(k)]
        while free:
            options=[]
            for i,g in enumerate(groups):
                front={(x+dx,y+dy) for x,y in g for dx,dy in [(1,0),(-1,0),(0,1),(0,-1)]}&free
                if front: options.append((i,sorted(front)))
            i,front=rng.choices(options,weights=[weights[i]/max(1,len(groups[i]))**.4 for i,_ in options])[0]
            cell=rng.choice(front)
            groups[i].add(cell)
            free.remove(cell)
        sizes=[len(g) for g in groups]
        if min(sizes)<2 or max(sizes)>n*n/k*1.85: continue
        if len({canonical(g) for g in groups})<k: continue
        score=sum((max(x for x,y in g)-min(x for x,y in g)+1)*(max(y for x,y in g)-min(y for x,y in g)+1)-len(g) for g in groups)
        if best is None or score<best[0]: best=(score,groups)
        if score<=n:break
    assert best, 'Unable to generate valid distinct pieces'
    return best[1]
fixtures={}
for name,n,k,seed,locked,placed,elapsed in [
    ('normal',7,8,48,set(),{0,2,4,5},83),
    ('large',10,13,147,set(),{0,2,4,6,8,10},137),
    ('easy',5,5,17,set(),{0,3},0),
    ('before-start',8,10,89,set(),set(),0),
]:
    groups=puzzle(n,k,seed)
    pieces=[]
    for i,g in enumerate(groups):
        origin={'c':min(x for x,y in g),'r':min(y for x,y in g)}
        solution=normalized(g)
        cells=solution
        turns=0 if name=='easy' or i in placed else (i+1)%4
        for _ in range(turns):cells=normalized([(-y,x) for x,y in cells])
        pieces.append(dict(solutionCells=[dict(c=x,r=y) for x,y in solution],solutionOrigin=origin,
            cells=[dict(c=x,r=y) for x,y in cells],gridOrigin=origin if i in placed else None,
            hinted=False,hue=palette[i],brightness=.94,locked=i in locked,initialTurns=turns))
    assert len(set().union(*groups))==n*n
    fixtures[name]={'pieces':pieces,'elapsed':elapsed,'hintCount':0,'started':name != 'before-start'}
(STAGE/'SquarePuzzle/capture-fixtures.json').write_text(json.dumps(fixtures))
manifest={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in (ROOT/'SquarePuzzle').rglob('*') if p.is_file()}
(ROOT/'AppStoreScreenshots/tools/source-manifest.json').write_text(json.dumps(manifest,indent=2))
print('Prepared isolated capture host:',STAGE)
print('Current two-mode fixtures: 5×5 / 5, 7×7 / 8, 8×8 / 10, 10×10 / 13. No locked or prefilled pieces.')
