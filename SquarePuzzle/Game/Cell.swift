import Foundation

/// 格子座標：c 往右、r 往下（螢幕直覺方向）。
struct Cell: Hashable, Codable {
    var c: Int
    var r: Int
}

