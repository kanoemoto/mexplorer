import AppKit

// 원화(정사각, 배경 포함 풀블리드) → macOS 아이콘 규격 1024 PNG
// 1024 캔버스 가운데 824 스퀘어클로 잘라내고 사방 100px 여백과 옅은 그림자를 넣는다.
// 원화 쪽에서 스퀘어클 모양이나 여백을 맞출 필요가 없다.
let args = CommandLine.arguments
guard args.count >= 3 else {
    FileHandle.standardError.write("사용: compose-icon.swift <원화.png> <출력.png>\n".data(using: .utf8)!)
    exit(1)
}
guard let img = NSImage(contentsOfFile: args[1]),
      let tiff = img.tiffRepresentation,
      let src = NSBitmapImageRep(data: tiff) else {
    FileHandle.standardError.write("원화를 읽지 못했다: \(args[1])\n".data(using: .utf8)!)
    exit(1)
}

let size = 1024.0, body = 824.0, radius = 185.0
let inset = (size - body) / 2

guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

let squircle = NSBezierPath(
    roundedRect: NSRect(x: inset, y: inset, width: body, height: body),
    xRadius: radius, yRadius: radius)

// 시스템 아이콘처럼 아래로 옅은 그림자 (먼저 불투명하게 채워 그림자를 만든다)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24,
              color: NSColor.black.withAlphaComponent(0.25).cgColor)
NSColor.white.setFill()
squircle.fill()
ctx.restoreGState()

// 원화를 스퀘어클에 꽉 차게(가로세로비 유지, 넘치는 부분은 잘림)
ctx.saveGState()
squircle.addClip()
let cover = max(body / Double(src.pixelsWide), body / Double(src.pixelsHigh))
let w = Double(src.pixelsWide) * cover, h = Double(src.pixelsHigh) * cover
img.draw(in: NSRect(x: size/2 - w/2, y: size/2 - h/2, width: w, height: h),
         from: .zero, operation: .sourceOver, fraction: 1.0)
ctx.restoreGState()

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: URL(fileURLWithPath: args[2]))
