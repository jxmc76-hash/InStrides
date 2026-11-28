import UIKit

// Pixel art sprite definitions — 8×14 game pixels, rendered at 3× = 24×42pt
// Proportions matched to authentic Sensible Soccer (Mega Drive) sprites:
// narrow head, wide T-shaped shirt that is the broadest point of the silhouette.
enum PlayerSprites {

    // MARK: - Field player (facing camera)

    static func fieldPlayer(
        kit: UIColor,
        shorts: UIColor = UIColor(red: 0.10, green: 0.10, blue: 0.35, alpha: 1),
        socks: UIColor = .white,
        skin: UIColor = UIColor(red: 0.82, green: 0.63, blue: 0.45, alpha: 1),
        hair: UIColor = UIColor(red: 0.10, green: 0.06, blue: 0.00, alpha: 1)
    ) -> [[UIColor?]] {
        let H = hair
        let S = skin
        let K = kit;  let k = kit.darker(by: 0.20)
        let D = shorts; let d = shorts.darker(by: 0.15)
        let W = socks
        let B = UIColor(red: 0.12, green: 0.10, blue: 0.08, alpha: 1) // boots
        let n: UIColor? = nil

        //      0  1  2  3  4  5  6  7
        return [
            [n, n, H, H, H, n, n, n],  //  0  hair crown (narrow)
            [n, H, H, S, S, H, H, n],  //  1  head with hair sides
            [n, H, S, S, S, S, H, n],  //  2  face
            [n, n, H, S, S, H, n, n],  //  3  chin (narrower than head)
            [n, K, K, K, K, K, K, n],  //  4  shirt top
            [K, K, K, K, K, K, K, K],  //  5  shirt — FULL WIDTH (widest point)
            [K, K, k, K, K, k, K, K],  //  6  shirt — full width, shadow stripes
            [n, K, K, K, K, K, K, n],  //  7  shirt taper
            [n, n, D, D, D, D, n, n],  //  8  shorts
            [n, n, d, D, D, d, n, n],  //  9  shorts (slightly darker edge)
            [n, W, W, n, W, W, n, n],  // 10  socks — two legs
            [n, W, W, n, W, W, n, n],  // 11  socks
            [n, B, B, n, B, B, n, n],  // 12  boots
            [B, B, n, n, n, B, B, n],  // 13  boots (wide flat)
        ]
    }

    // MARK: - Goalkeeper (green shirt, yellow shorts, green gloves)

    static func goalkeeper(
        skin: UIColor = UIColor(red: 0.82, green: 0.63, blue: 0.45, alpha: 1),
        hair: UIColor = UIColor(red: 0.10, green: 0.06, blue: 0.00, alpha: 1)
    ) -> [[UIColor?]] {
        let H = hair
        let S = skin
        // Classic SWOS GK: bright green shirt
        let K = UIColor(red: 0.10, green: 0.68, blue: 0.22, alpha: 1)
        let k = K.darker(by: 0.20)
        let D = UIColor(red: 0.85, green: 0.68, blue: 0.00, alpha: 1) // yellow shorts
        let d = D.darker(by: 0.15)
        let W = UIColor.white
        let B = UIColor(red: 0.12, green: 0.10, blue: 0.08, alpha: 1)
        let G = UIColor(red: 0.75, green: 0.52, blue: 0.10, alpha: 1) // brown/gold gloves
        let n: UIColor? = nil

        return [
            [n, n, H, H, H, n, n, n],
            [n, H, H, S, S, H, H, n],
            [n, H, S, S, S, S, H, n],
            [n, n, H, S, S, H, n, n],
            [n, K, K, K, K, K, K, n],
            [G, K, K, K, K, K, K, G],  // shirt + gloves at sides
            [G, K, k, K, K, k, K, G],
            [n, K, K, K, K, K, K, n],
            [n, n, D, D, D, D, n, n],
            [n, n, d, D, D, d, n, n],
            [n, W, W, n, W, W, n, n],
            [n, W, W, n, W, W, n, n],
            [n, B, B, n, B, B, n, n],
            [B, B, n, n, n, B, B, n],
        ]
    }

    // MARK: - Football (8×8 game pixels, 2× scale = 16×16pt)

    static func ball() -> [[UIColor?]] {
        let W = UIColor.white
        let G = UIColor(red: 0.15, green: 0.15, blue: 0.15, alpha: 1)
        let g = UIColor(red: 0.70, green: 0.70, blue: 0.70, alpha: 1)
        let n: UIColor? = nil
        return [
            [n, n, W, g, g, W, n, n],
            [n, W, g, G, G, g, W, n],
            [W, g, G, G, W, G, g, W],
            [W, G, G, W, W, G, G, W],
            [W, G, W, W, W, W, G, W],
            [W, g, G, G, G, G, g, W],
            [n, W, g, G, G, g, W, n],
            [n, n, W, W, W, W, n, n],
        ]
    }
}
