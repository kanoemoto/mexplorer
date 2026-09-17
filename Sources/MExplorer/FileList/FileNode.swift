import Foundation
import MExplorerCore

/// 목록의 한 행. NSOutlineView는 행 항목의 **객체 identity**로 펼침·선택을 추적하므로
/// 값 타입인 FileItem을 그대로 줄 수 없다. 같은 URL의 노드는 재사용한다(FileListController).
final class FileNode {
    var item: FileItem
    init(item: FileItem) { self.item = item }
}
