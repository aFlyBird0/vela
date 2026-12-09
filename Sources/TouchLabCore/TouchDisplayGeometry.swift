import CoreGraphics

package enum TouchDisplayGeometry {
    package static func receiverFrame(on screen: CGRect, visible: CGRect) -> CGRect {
        let size = CGSize(width: 680, height: 500)
        return CGRect(x: visible.midX - screen.minX - size.width / 2,
                      y: visible.midY - screen.minY - size.height / 2, width: size.width, height: size.height)
    }

    // AppKit has bottom-left points. Digitizer reports use a top-left origin.
    package static func normalized(_ point: CGPoint, on screen: CGRect) -> CGPoint {
        CGPoint(x: (point.x - screen.minX) / screen.width, y: (screen.maxY - point.y) / screen.height)
    }
}
