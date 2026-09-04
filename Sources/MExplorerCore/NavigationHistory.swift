import Foundation

/// 브라우저식 뒤로/앞으로 히스토리.
public struct NavigationHistory: Sendable {
    private(set) var backStack: [URL] = []
    private(set) var forwardStack: [URL] = []

    public init() {}

    public var canGoBack: Bool { !backStack.isEmpty }
    public var canGoForward: Bool { !forwardStack.isEmpty }

    /// 새 위치로 이동할 때 호출. 현재 위치를 back에 쌓고 forward를 비운다.
    public mutating func visit(from current: URL) {
        backStack.append(current)
        forwardStack.removeAll()
    }

    public mutating func goBack(from current: URL) -> URL? {
        guard let previous = backStack.popLast() else { return nil }
        forwardStack.append(current)
        return previous
    }

    public mutating func goForward(from current: URL) -> URL? {
        guard let next = forwardStack.popLast() else { return nil }
        backStack.append(current)
        return next
    }
}
