#if DEBUG
import SwiftUI
import UIKit

/// 動物轉轉（寶石旋轉）的關卡測試（只在開發版出現）：選圈數、動物數量、幾隻相連消除，按開始就用這組規格玩。
/// 不計分、不上排行榜、不存殘局；離開遊戲會回到這個畫面，可以換一組再試。
struct GemSpinTestView: View {
    let onStart: (_ rings: Int, _ animals: Int, _ match: Int) -> Void
    let onDone: () -> Void

    // 記住上次測試的設定（只是方便，跟正式遊戲無關）
    @AppStorage("SquarePuzzle.gemSpinTest.rings") private var rings = 3
    @AppStorage("SquarePuzzle.gemSpinTest.animals") private var animals = 10
    @AppStorage("SquarePuzzle.gemSpinTest.match") private var match = 2

    private let mint = Theme.color(Theme.accentPair)
    private let muted = Theme.color(Theme.mutedPair)

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $rings, in: 3...5) {
                        row("圈數", "\(rings) 圈", detail: "不含中心，可轉動的圈數")
                    }
                    Stepper(value: $animals, in: 6...15) {
                        row("動物數量", "\(animals) 種", detail: "每局從 15 隻隨機挑，整局固定不增加")
                    }
                    Stepper(value: $match, in: 2...4) {
                        row("配對數量", "\(match) 隻", detail: "幾隻相同的相連才消除")
                    }
                } footer: {
                    Text("單軌模式（每次轉完隨機換一圈）。過關條件（第 1 關每種 2 隻、每關 +1）、時間跟正式遊戲一樣；不計分、不存殘局。")
                }

                Section {
                    Button {
                        onStart(rings, animals, match)
                    } label: {
                        Text("開始測試")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle("動物轉轉關卡測試")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成", action: onDone).bold()
                }
            }
        }
        .tint(mint)
    }

    private func row(_ title: String, _ value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(value).font(.body.monospacedDigit().weight(.semibold)).foregroundStyle(mint)
            }
            Text(detail).font(.caption).foregroundStyle(muted)
        }
    }
}
#endif
