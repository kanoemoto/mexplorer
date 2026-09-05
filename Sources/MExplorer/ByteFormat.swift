import Foundation

/// 소수 자릿수를 지정할 수 있는 바이트 용량 포매터 (10진 단위).
enum ByteFormat {
    static func string(_ bytes: Int64, decimals: Int) -> String {
        let units = ["bytes", "KB", "MB", "GB", "TB", "PB"]
        var value = Double(bytes)
        var index = 0
        while value >= 1000, index < units.count - 1 {
            value /= 1000
            index += 1
        }
        if index == 0 { return "\(Int(value)) \(units[index])" }
        return String(format: "%.\(decimals)f %@", value, units[index])
    }
}
