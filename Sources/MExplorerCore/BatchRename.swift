import Foundation

public struct BatchRenameOptions: Sendable {
    public var find: String
    public var replace: String
    public var prefix: String
    public var suffix: String
    public var useNumbering: Bool
    public var numberStart: Int
    public var numberPadding: Int

    public init(find: String = "", replace: String = "", prefix: String = "",
                suffix: String = "", useNumbering: Bool = false,
                numberStart: Int = 1, numberPadding: Int = 2) {
        self.find = find
        self.replace = replace
        self.prefix = prefix
        self.suffix = suffix
        self.useNumbering = useNumbering
        self.numberStart = numberStart
        self.numberPadding = numberPadding
    }
}

public enum BatchRename {
    /// 원본 파일명 + 순번(index, 0부터)으로 새 이름 계산.
    public static func newName(for original: String, index: Int,
                               options: BatchRenameOptions) -> String {
        let ext = (original as NSString).pathExtension
        var base = (original as NSString).deletingPathExtension

        if !options.find.isEmpty {
            base = base.replacingOccurrences(of: options.find, with: options.replace)
        }
        if options.useNumbering {
            let number = options.numberStart + index
            let padded = String(format: "%0\(max(1, options.numberPadding))d", number)
            base += padded
        }
        base = options.prefix + base + options.suffix

        return ext.isEmpty ? base : "\(base).\(ext)"
    }

    /// 여러 파일명에 대한 새 이름 목록.
    public static func newNames(for originals: [String],
                                options: BatchRenameOptions) -> [String] {
        originals.enumerated().map { newName(for: $1, index: $0, options: options) }
    }
}
