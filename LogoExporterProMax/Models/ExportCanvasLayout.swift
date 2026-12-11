import Foundation

struct ExportCanvasLayout: Equatable, Sendable {
    var logoSize: CGSize
    var canvasSize: CGSize
    var clearSpace: CGFloat

    /// Lays a logo out on a canvas whose longest side is `targetResolution`.
    ///
    /// Every value is a whole number, so the logo is rendered at exactly the size it is drawn
    /// at and sits on whole pixels. Fractional sizes would make the renderer resample the
    /// logo, which softens its edges and shifts the clear space by part of a pixel.
    /// The clear space is `clearSpaceRatio` × logo height on all four sides.
    static func make(
        svgDimensions: CGSize,
        targetResolution: Double,
        clearSpaceRatio: Double,
        snapToWholePixels: Bool = true
    ) -> ExportCanvasLayout {
        guard svgDimensions.width > 0, svgDimensions.height > 0, targetResolution >= 1 else {
            return ExportCanvasLayout(
                logoSize: CGSize(width: 1, height: 1),
                canvasSize: CGSize(width: 1, height: 1),
                clearSpace: 0
            )
        }

        let target = targetResolution.rounded()
        let ratio = max(clearSpaceRatio, 0)
        let aspectRatio = svgDimensions.width / svgDimensions.height

        // Canvas sides measured in logo heights.
        let canvasWidthInLogoHeights = aspectRatio + (2 * ratio)
        let canvasHeightInLogoHeights = 1 + (2 * ratio)
        let isWide = canvasWidthInLogoHeights >= canvasHeightInLogoHeights
        let exactLogoHeight = target / max(canvasWidthInLogoHeights, canvasHeightInLogoHeights)

        // Vector output has no pixels, so it keeps the exact proportions.
        guard snapToWholePixels else {
            let exactClearSpace = exactLogoHeight * ratio
            let exactLogoSize = CGSize(width: exactLogoHeight * aspectRatio, height: exactLogoHeight)
            return ExportCanvasLayout(
                logoSize: exactLogoSize,
                canvasSize: CGSize(
                    width: exactLogoSize.width + (2 * exactClearSpace),
                    height: exactLogoSize.height + (2 * exactClearSpace)
                ),
                clearSpace: exactClearSpace
            )
        }

        let clearSpace = (exactLogoHeight * ratio).rounded()

        let logoWidth: Double
        let logoHeight: Double
        if isWide {
            logoWidth = max(target - (2 * clearSpace), 1)
            logoHeight = max((logoWidth / aspectRatio).rounded(), 1)
        } else {
            logoHeight = max(target - (2 * clearSpace), 1)
            logoWidth = max((logoHeight * aspectRatio).rounded(), 1)
        }

        return ExportCanvasLayout(
            logoSize: CGSize(width: logoWidth, height: logoHeight),
            canvasSize: CGSize(
                width: logoWidth + (2 * clearSpace),
                height: logoHeight + (2 * clearSpace)
            ),
            clearSpace: clearSpace
        )
    }
}
