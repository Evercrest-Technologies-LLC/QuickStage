// Puts the tops of all the pictures in build/shots on a few sheets, to look at in one go.
import AppKit

let folder = URL(fileURLWithPath: "build/shots")
let files = try! FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "png" }.sorted { $0.path < $1.path }
let w = 400, h = 360, columns = 5, perSheet = 10
try! FileManager.default.createDirectory(atPath: "build/sheets", withIntermediateDirectories: true)
for n in stride(from: 0, to: files.count, by: perSheet) {
    let part = files[n..<min(n + perSheet, files.count)], rows = 2
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w * columns, pixelsHigh: h * rows, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    for (i, f) in part.enumerated() {
        guard let cg = NSBitmapImageRep(data: try! Data(contentsOf: f))?.cgImage else { continue }
        // Pictures from a sharp display are twice the size.
        let k = cg.width > 2100 ? 2 : 1
        let crop = cg.cropping(to: CGRect(x: cg.width / 2 - w * k / 2, y: 0, width: w * k, height: h * k))!
        NSGraphicsContext.current!.cgContext.draw(crop, in: CGRect(x: i % columns * w, y: (rows - 1 - i / columns) * h, width: w, height: h))
    }
    NSGraphicsContext.current!.flushGraphics()
    let name = String(format: "build/sheets/%02d.jpg", n / perSheet)
    try! rep.representation(using: .jpeg, properties: [.compressionFactor: 0.82])!.write(to: URL(fileURLWithPath: name))
    print(name, part.map { $0.deletingPathExtension().lastPathComponent }.joined(separator: " "))
}
