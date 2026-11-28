import UIKit
import SpriteKit

enum PixelRenderer {
    static func render(_ rows: [[UIColor?]], scale: Int = 3) -> SKTexture {
        let cols = rows.first?.count ?? 0
        guard cols > 0, !rows.isEmpty else { return SKTexture() }
        let w = cols * scale
        let h = rows.count * scale
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: w, height: h))
        let image = renderer.image { ctx in
            ctx.cgContext.interpolationQuality = .none
            ctx.cgContext.setShouldAntialias(false)
            for (row, pixels) in rows.enumerated() {
                for (col, color) in pixels.enumerated() {
                    guard let color else { continue }
                    ctx.cgContext.setFillColor(color.cgColor)
                    ctx.cgContext.fill(CGRect(x: col * scale, y: row * scale,
                                             width: scale, height: scale))
                }
            }
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        return texture
    }
}
