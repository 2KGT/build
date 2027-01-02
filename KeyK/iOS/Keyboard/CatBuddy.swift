// Chuyển từ cat-keyboard-ios (© maobao_ai), Apache License 2.0, đã sửa đổi.
// https://www.apache.org/licenses/LICENSE-2.0
import CoreGraphics
import Foundation
import QuartzCore
import UIKit

extension UIColor {
    convenience init(catHex v: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255, alpha: alpha)
    }
}

public enum KeyFeedbackType {
    case letter
    case delete
    case space
    case action
    case other
}

public enum CatExpression {
    case normal
    case blink
    case angryDelete
    case passwordShy
}

public enum CatPosture {
    case idleSit
    case activeHang
}

enum PawPhase {
    case rest
    case extending
    case holding
    case retracting
}

final class PawState {
    let isRight: Bool
    var phase: PawPhase = .rest
    var elapsedMs: CGFloat = 0

    var targetX: CGFloat = 0
    var targetY: CGFloat = 0

    var tipX: CGFloat = 0
    var tipY: CGFloat = 0

    var whipSign: CGFloat = 1

    init(isRight: Bool) {
        self.isRight = isRight
    }

    var isBusy: Bool {
        phase == .extending || phase == .holding
    }

    var isAnimating: Bool {
        phase != .rest
    }

    func strike(tx: CGFloat, ty: CGFloat, anchorX: CGFloat) {
        targetX = tx
        targetY = ty
        phase = .extending
        elapsedMs = 0
        whipSign = tx < anchorX ? -1 : 1
    }

    func reset() {
        phase = .rest
        elapsedMs = 0
    }
}

final class PawPrintParticle {
    var active: Bool = false
    var x: CGFloat = 0
    var y: CGFloat = 0
    var vx: CGFloat = 0
    var vy: CGFloat = 0
    var gravity: CGFloat = 0
    var ageMs: CGFloat = 0
    var lifeMs: CGFloat = 620
    var baseScale: CGFloat = 1
    var rotationDeg: CGFloat = 0
    var angularVel: CGFloat = 0
    var alpha: CGFloat = 1
}

final class SweatDrop {
    var active: Bool = false
    var side: CGFloat = -1
    var offsetX: CGFloat = 0
    var offsetY: CGFloat = 0
    var vx: CGFloat = 0
    var vy: CGFloat = 0
    var ageMs: CGFloat = 0
    var lifeMs: CGFloat = 520
    var scale: CGFloat = 1
}

final class ComboPopup {
    var active: Bool = false
    var text: String = ""
    var echoText: String = ""
    var ageMs: CGFloat = 0
    var lifeMs: CGFloat = 900
}


public enum CatSkin: String, CaseIterable, Identifiable {
    case black
    case orange
    case calico
    case siamese

    public var id: String { rawValue }

    public var bodyColor: UIColor {
        switch self {
        case .black: return UIColor(catHex: 0x141518)
        case .orange: return UIColor(catHex: 0xF59D45)
        case .calico: return UIColor(catHex: 0xFFFDF9)
        case .siamese: return UIColor(catHex: 0xEFE3D2)
        }
    }

    public var outlineColor: UIColor {
        switch self {
        case .black: return UIColor(catHex: 0x3D424F)
        case .orange: return UIColor(catHex: 0xC26A1B)
        case .calico: return UIColor(catHex: 0x2A2D34)
        case .siamese: return UIColor(catHex: 0x543A2C)
        }
    }

    public var needsLightOutline: Bool {
        self != .black
    }

    public var leftPawColor: UIColor {
        switch self {
        case .black: return UIColor(catHex: 0x141518)
        case .orange: return UIColor(catHex: 0xF59D45)
        case .calico: return UIColor(catHex: 0xF08C3A)
        case .siamese: return UIColor(catHex: 0x473025)
        }
    }

    public var rightPawColor: UIColor {
        switch self {
        case .black: return UIColor(catHex: 0x141518)
        case .orange: return UIColor(catHex: 0xF59D45)
        case .calico: return UIColor(catHex: 0x23252B)
        case .siamese: return UIColor(catHex: 0x473025)
        }
    }

    public var pawPrintColorPrimary: UIColor {
        switch self {
        case .black: return UIColor(catHex: 0x191A1F)
        case .orange: return UIColor(catHex: 0xE37D22)
        case .calico: return UIColor(catHex: 0xEC8232)
        case .siamese: return UIColor(catHex: 0x543A2C)
        }
    }

    public var pawPrintColorSecondary: UIColor {
        switch self {
        case .black: return UIColor(catHex: 0x191A1F)
        case .orange: return UIColor(catHex: 0xF59D45)
        case .calico: return UIColor(catHex: 0x2A2D34)
        case .siamese: return UIColor(catHex: 0x7A5946)
        }
    }

    public var eyeWhiteColor: UIColor {
        switch self {
        case .siamese: return UIColor(catHex: 0xE6F6FF)
        default: return .white
        }
    }

    public var pupilColor: UIColor {
        switch self {
        case .black: return UIColor(catHex: 0x141518)
        case .orange: return UIColor(catHex: 0x2A1A0E)
        case .calico: return UIColor(catHex: 0x1E2026)
        case .siamese: return UIColor(catHex: 0x1E6EC7)
        }
    }

    public var whiskerColor: UIColor {
        switch self {
        case .black: return UIColor(catHex: 0xB5B9C2)
        case .orange: return UIColor(catHex: 0x8A4E1A)
        case .calico: return UIColor(catHex: 0x656B78)
        case .siamese: return UIColor(catHex: 0xB59E88)
        }
    }

    public var blinkLidColor: UIColor {
        switch self {
        case .black: return UIColor(catHex: 0xD8DCE3)
        case .orange: return UIColor(catHex: 0x7A4212)
        case .calico: return UIColor(catHex: 0x383C46)
        case .siamese: return UIColor(catHex: 0xD8C7B4)
        }
    }

    public static func fromId(_ id: String?) -> CatSkin {
        guard let id, let match = CatSkin(rawValue: id) else { return .black }
        return match
    }
}

public final class CatVectorDrawer {
    public init() {}

    public func drawCatBodyAndFace(
        in ctx: CGContext,
        skin: CatSkin,
        cx: CGFloat,
        cy: CGFloat,
        scale: CGFloat,
        sitScale: CGFloat,
        expression: CatExpression,
        gazeX: CGFloat,
        gazeY: CGFloat,
        isDarkMode: Bool,
        isHappyTap: Bool = false
    ) {
        let s = scale
        let bottomY = cy + (12.2 + 4.0 * sitScale) * s
        let flareX = (15.2 + 2.4 * sitScale) * s

        // 1. Unified bell-shaped cape silhouette
        let bodyPath = CGMutablePath()
        bodyPath.move(to: CGPoint(x: cx, y: cy - 12.8 * s))
        bodyPath.addQuadCurve(
            to: CGPoint(x: cx + 11.6 * s, y: cy - 21.6 * s),
            control: CGPoint(x: cx + 5.2 * s, y: cy - 13.2 * s)
        )
        bodyPath.addQuadCurve(
            to: CGPoint(x: cx + 14.0 * s, y: cy - 20.8 * s),
            control: CGPoint(x: cx + 13.2 * s, y: cy - 23.0 * s)
        )
        bodyPath.addCurve(
            to: CGPoint(x: cx + 18.2 * s, y: cy + 2.8 * s),
            control1: CGPoint(x: cx + 15.2 * s, y: cy - 14.0 * s),
            control2: CGPoint(x: cx + 18.6 * s, y: cy - 5.5 * s)
        )
        bodyPath.addQuadCurve(
            to: CGPoint(x: cx + 14.6 * s, y: cy + 11.4 * s),
            control: CGPoint(x: cx + 17.8 * s, y: cy + 8.8 * s)
        )
        bodyPath.addLine(to: CGPoint(x: cx + flareX, y: bottomY))
        bodyPath.addLine(to: CGPoint(x: cx - flareX, y: bottomY))
        bodyPath.addLine(to: CGPoint(x: cx - 14.6 * s, y: cy + 11.4 * s))
        bodyPath.addQuadCurve(
            to: CGPoint(x: cx - 18.2 * s, y: cy + 2.8 * s),
            control: CGPoint(x: cx - 17.8 * s, y: cy + 8.8 * s)
        )
        bodyPath.addCurve(
            to: CGPoint(x: cx - 14.0 * s, y: cy - 20.8 * s),
            control1: CGPoint(x: cx - 18.6 * s, y: cy - 5.5 * s),
            control2: CGPoint(x: cx - 15.2 * s, y: cy - 14.0 * s)
        )
        bodyPath.addQuadCurve(
            to: CGPoint(x: cx - 11.6 * s, y: cy - 21.6 * s),
            control: CGPoint(x: cx - 13.2 * s, y: cy - 23.0 * s)
        )
        bodyPath.addQuadCurve(
            to: CGPoint(x: cx, y: cy - 12.8 * s),
            control: CGPoint(x: cx - 5.2 * s, y: cy - 13.2 * s)
        )
        bodyPath.closeSubpath()

        // 2. Idle bean-feet underneath flat cape edge
        if sitScale > 0.05 {
            drawIdleBeanFeet(in: ctx, skin: skin, cx: cx, bottomY: bottomY, s: s, sitScale: sitScale, isDarkMode: isDarkMode)
        }

        // 3. Base body fill
        ctx.addPath(bodyPath)
        ctx.setFillColor(skin.bodyColor.cgColor)
        ctx.fillPath()

        // 4. Breed markings clipped inside bodyPath
        if skin != .black {
            ctx.saveGState()
            ctx.addPath(bodyPath)
            ctx.clip()
            drawBreedMarkings(in: ctx, skin: skin, cx: cx, cy: cy, s: s)
            ctx.restoreGState()
        }

        // 5. Crisp outline when needed
        if skin.needsLightOutline || isDarkMode {
            let strokeCol = (skin == .black && isDarkMode) ? UIColor(catHex: 0x3D424F) : skin.outlineColor
            ctx.addPath(bodyPath)
            ctx.setStrokeColor(strokeCol.cgColor)
            ctx.setLineWidth(1.15 * s)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.strokePath()
        }

        // 6. Eyes & expression
        drawEyes(
            in: ctx,
            skin: skin,
            cx: cx,
            cy: cy,
            s: s,
            sitScale: sitScale,
            expression: expression,
            gazeX: gazeX,
            gazeY: gazeY,
            isHappyTap: isHappyTap
        )

        // 7. 3 delicate whiskers on each cheek
        ctx.setStrokeColor(skin.whiskerColor.cgColor)
        ctx.setLineWidth(1.05 * s)
        ctx.setLineCap(.round)
        drawLine(ctx, CGPoint(x: cx - 10.8 * s, y: cy + 6.8 * s), CGPoint(x: cx - 19.2 * s, y: cy + 7.2 * s))
        drawLine(ctx, CGPoint(x: cx - 10.8 * s, y: cy + 8.7 * s), CGPoint(x: cx - 19.8 * s, y: cy + 10.1 * s))
        drawLine(ctx, CGPoint(x: cx - 10.6 * s, y: cy + 10.5 * s), CGPoint(x: cx - 18.6 * s, y: cy + 13.0 * s))
        drawLine(ctx, CGPoint(x: cx + 10.8 * s, y: cy + 6.8 * s), CGPoint(x: cx + 19.2 * s, y: cy + 7.2 * s))
        drawLine(ctx, CGPoint(x: cx + 10.8 * s, y: cy + 8.7 * s), CGPoint(x: cx + 19.8 * s, y: cy + 10.1 * s))
        drawLine(ctx, CGPoint(x: cx + 10.6 * s, y: cy + 10.5 * s), CGPoint(x: cx + 18.6 * s, y: cy + 13.0 * s))

        // 8. Password Shy Mode: both paws raised over eyes
        if expression == .passwordShy {
            let pw = 7.4 * s
            ctx.setLineCap(.round)
            if skin.needsLightOutline {
                ctx.setStrokeColor(skin.outlineColor.cgColor)
                ctx.setLineWidth(pw + 2.0 * s)
                drawLine(ctx, CGPoint(x: cx - 11 * s, y: cy + 13 * s), CGPoint(x: cx - 6.8 * s, y: cy - 0.5 * s))
                drawLine(ctx, CGPoint(x: cx + 11 * s, y: cy + 13 * s), CGPoint(x: cx + 6.8 * s, y: cy - 0.5 * s))
            }
            ctx.setLineWidth(pw)
            ctx.setStrokeColor(skin.leftPawColor.cgColor)
            drawLine(ctx, CGPoint(x: cx - 11 * s, y: cy + 13 * s), CGPoint(x: cx - 6.8 * s, y: cy - 0.5 * s))
            ctx.setStrokeColor(skin.rightPawColor.cgColor)
            drawLine(ctx, CGPoint(x: cx + 11 * s, y: cy + 13 * s), CGPoint(x: cx + 6.8 * s, y: cy - 0.5 * s))
        }
    }

    private func drawIdleBeanFeet(
        in ctx: CGContext,
        skin: CatSkin,
        cx: CGFloat,
        bottomY: CGFloat,
        s: CGFloat,
        sitScale: CGFloat,
        isDarkMode: Bool
    ) {
        let ankleW = 3.0 * sitScale * s
        let footRx = 4.0 * sitScale * s
        let footRy = 4.6 * sitScale * s
        let footCenterY = bottomY + 4.2 * sitScale * s

        func drawOneFoot(fx: CGFloat, pawColor: UIColor) {
            if skin.needsLightOutline || isDarkMode {
                let outline = skin == .black ? UIColor(catHex: 0x3D424F) : skin.outlineColor
                let pad = 1.0 * s
                ctx.setFillColor(outline.cgColor)
                ctx.fillEllipse(in: CGRect(
                    x: fx - footRx - pad,
                    y: footCenterY - footRy - pad,
                    width: (footRx + pad) * 2,
                    height: (footRy + pad) * 2
                ))
            }
            ctx.setFillColor(pawColor.cgColor)
            ctx.fill(CGRect(
                x: fx - ankleW * 0.7,
                y: bottomY - 1.2 * s,
                width: ankleW * 1.4,
                height: (footCenterY - (bottomY - 1.2 * s))
            ))
            ctx.fillEllipse(in: CGRect(
                x: fx - footRx,
                y: footCenterY - footRy,
                width: footRx * 2,
                height: footRy * 2
            ))
        }

        drawOneFoot(fx: cx - 8.6 * s, pawColor: skin.leftPawColor)
        drawOneFoot(fx: cx + 8.6 * s, pawColor: skin.rightPawColor)
    }

    private func drawBreedMarkings(in ctx: CGContext, skin: CatSkin, cx: CGFloat, cy: CGFloat, s: CGFloat) {
        switch skin {
        case .orange:
            ctx.setFillColor(UIColor(catHex: 0xFFD2C2).cgColor)
            let leftEar = CGMutablePath()
            leftEar.move(to: CGPoint(x: cx - 12.2 * s, y: cy - 19.2 * s))
            leftEar.addLine(to: CGPoint(x: cx - 14.0 * s, y: cy - 12.2 * s))
            leftEar.addLine(to: CGPoint(x: cx - 7.6 * s, y: cy - 13.5 * s))
            leftEar.closeSubpath()
            ctx.addPath(leftEar)
            ctx.fillPath()

            let rightEar = CGMutablePath()
            rightEar.move(to: CGPoint(x: cx + 12.2 * s, y: cy - 19.2 * s))
            rightEar.addLine(to: CGPoint(x: cx + 14.0 * s, y: cy - 12.2 * s))
            rightEar.addLine(to: CGPoint(x: cx + 7.6 * s, y: cy - 13.5 * s))
            rightEar.closeSubpath()
            ctx.addPath(rightEar)
            ctx.fillPath()

            ctx.setStrokeColor(UIColor(catHex: 0xC96A18).cgColor)
            ctx.setLineWidth(2.0 * s)
            ctx.setLineCap(.round)
            drawLine(ctx, CGPoint(x: cx, y: cy - 13.5 * s), CGPoint(x: cx, y: cy - 8.2 * s))
            drawLine(ctx, CGPoint(x: cx - 3.6 * s, y: cy - 13.2 * s), CGPoint(x: cx - 2.8 * s, y: cy - 8.8 * s))
            drawLine(ctx, CGPoint(x: cx + 3.6 * s, y: cy - 13.2 * s), CGPoint(x: cx + 2.8 * s, y: cy - 8.8 * s))

            ctx.setFillColor(UIColor(catHex: 0xFFF0D8).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx - 9.5 * s, y: cy + 6.0 * s, width: 19.0 * s, height: 11.5 * s))

        case .calico:
            ctx.setFillColor(UIColor(catHex: 0xF08C3A).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx - 23 * s, y: cy - 25 * s, width: 25.5 * s, height: 21.0 * s))

            ctx.setFillColor(UIColor(catHex: 0x26282E).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx + 3.0 * s, y: cy - 25 * s, width: 21.0 * s, height: 28.5 * s))

            ctx.setFillColor(UIColor(catHex: 0xF08C3A).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx + 7.0 * s, y: cy + 6.0 * s, width: 13.0 * s, height: 13.0 * s))

            ctx.setFillColor(UIColor(catHex: 0xF68DA7, alpha: 0.45).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx - 13.5 * s, y: cy + 4.6 * s, width: 5.5 * s, height: 2.8 * s))
            ctx.fillEllipse(in: CGRect(x: cx + 8.0 * s, y: cy + 4.6 * s, width: 5.5 * s, height: 2.8 * s))

        case .siamese:
            ctx.setFillColor(UIColor(catHex: 0x473025).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx - 22 * s, y: cy - 26 * s, width: 19.0 * s, height: 16.5 * s))
            ctx.fillEllipse(in: CGRect(x: cx + 3.0 * s, y: cy - 26 * s, width: 19.0 * s, height: 16.5 * s))

            ctx.setFillColor(UIColor(catHex: 0x4A3226).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx - 14.0 * s, y: cy - 8.0 * s, width: 28.0 * s, height: 18.5 * s))

        case .black:
            break
        }
    }

    private func drawEyes(
        in ctx: CGContext,
        skin: CatSkin,
        cx: CGFloat,
        cy: CGFloat,
        s: CGFloat,
        sitScale: CGFloat,
        expression: CatExpression,
        gazeX: CGFloat,
        gazeY: CGFloat,
        isHappyTap: Bool
    ) {
        let eyeOffsetX = 6.8 * s
        let eyeY = cy - 1.0 * s
        let eyeRx = 5.15 * s
        let eyeRy = 5.65 * s
        let pupilRx = 2.05 * s
        let pupilRy = 3.45 * s
        let leftEx = cx - eyeOffsetX
        let rightEx = cx + eyeOffsetX
        let needEyeOutline = (skin == .calico || skin == .orange)

        if isHappyTap {
            ctx.setStrokeColor(skin.blinkLidColor.cgColor)
            ctx.setLineWidth(1.45 * s)
            ctx.setLineCap(.round)
            drawLine(ctx, CGPoint(x: leftEx - 4.2 * s, y: eyeY + 1.5 * s), CGPoint(x: leftEx, y: eyeY - 2.8 * s))
            drawLine(ctx, CGPoint(x: leftEx, y: eyeY - 2.8 * s), CGPoint(x: leftEx + 4.2 * s, y: eyeY + 1.5 * s))
            drawLine(ctx, CGPoint(x: rightEx - 4.2 * s, y: eyeY + 1.5 * s), CGPoint(x: rightEx, y: eyeY - 2.8 * s))
            drawLine(ctx, CGPoint(x: rightEx, y: eyeY - 2.8 * s), CGPoint(x: rightEx + 4.2 * s, y: eyeY + 1.5 * s))

            ctx.setFillColor(UIColor(catHex: 0xF68DA7, alpha: 0.70).cgColor)
            ctx.fillEllipse(in: CGRect(x: leftEx - 7.0 * s, y: eyeY + 4.2 * s, width: 6.5 * s, height: 3.4 * s))
            ctx.fillEllipse(in: CGRect(x: rightEx + 0.5 * s, y: eyeY + 4.2 * s, width: 6.5 * s, height: 3.4 * s))
            return
        }

        switch expression {
        case .blink:
            ctx.setStrokeColor(skin.blinkLidColor.cgColor)
            ctx.setLineWidth(1.45 * s)
            ctx.setLineCap(.round)
            drawLine(ctx, CGPoint(x: leftEx - 4.5 * s, y: eyeY - 1.4 * s), CGPoint(x: leftEx + 4.0 * s, y: eyeY + 1.0 * s))
            drawLine(ctx, CGPoint(x: rightEx + 4.5 * s, y: eyeY - 1.4 * s), CGPoint(x: rightEx - 4.0 * s, y: eyeY + 1.0 * s))

        case .angryDelete:
            let leftRect = CGRect(x: leftEx - eyeRx, y: eyeY - eyeRy, width: eyeRx * 2, height: eyeRy * 2)
            let rightRect = CGRect(x: rightEx - eyeRx, y: eyeY - eyeRy, width: eyeRx * 2, height: eyeRy * 2)
            ctx.setFillColor(skin.eyeWhiteColor.cgColor)
            ctx.fillEllipse(in: leftRect)
            ctx.fillEllipse(in: rightRect)
            if needEyeOutline {
                ctx.setStrokeColor(skin.outlineColor.cgColor)
                ctx.setLineWidth(0.9 * s)
                ctx.strokeEllipse(in: leftRect)
                ctx.strokeEllipse(in: rightRect)
            }

            ctx.setFillColor(skin.pupilColor.cgColor)
            ctx.fillEllipse(in: CGRect(
                x: leftEx + 0.4 * s - pupilRx,
                y: eyeY + 0.9 * s - pupilRy * 0.85,
                width: pupilRx * 2,
                height: pupilRy * 1.7
            ))
            ctx.fillEllipse(in: CGRect(
                x: rightEx - 0.4 * s - pupilRx,
                y: eyeY + 0.9 * s - pupilRy * 0.85,
                width: pupilRx * 2,
                height: pupilRy * 1.7
            ))

            let lidColor = (skin == .siamese) ? UIColor(catHex: 0x4A3226) : skin.bodyColor
            ctx.setFillColor(lidColor.cgColor)
            let lidPath = CGMutablePath()
            lidPath.move(to: CGPoint(x: leftEx - eyeRx - 1.5 * s, y: eyeY - eyeRy - 1.5 * s))
            lidPath.addLine(to: CGPoint(x: cx, y: eyeY - eyeRy - 1.5 * s))
            lidPath.addLine(to: CGPoint(x: cx, y: eyeY + 1.2 * s))
            lidPath.addLine(to: CGPoint(x: leftEx - eyeRx - 1.5 * s, y: eyeY - 2.4 * s))
            lidPath.closeSubpath()

            lidPath.move(to: CGPoint(x: rightEx + eyeRx + 1.5 * s, y: eyeY - eyeRy - 1.5 * s))
            lidPath.addLine(to: CGPoint(x: cx, y: eyeY - eyeRy - 1.5 * s))
            lidPath.addLine(to: CGPoint(x: cx, y: eyeY + 1.2 * s))
            lidPath.addLine(to: CGPoint(x: rightEx + eyeRx + 1.5 * s, y: eyeY - 2.4 * s))
            lidPath.closeSubpath()
            ctx.addPath(lidPath)
            ctx.fillPath()

            if needEyeOutline {
                ctx.setStrokeColor(skin.outlineColor.cgColor)
                ctx.setLineWidth(1.3 * s)
                ctx.setLineCap(.round)
                drawLine(ctx, CGPoint(x: leftEx - eyeRx, y: eyeY - 2.1 * s), CGPoint(x: cx - 0.5 * s, y: eyeY + 1.1 * s))
                drawLine(ctx, CGPoint(x: rightEx + eyeRx, y: eyeY - 2.1 * s), CGPoint(x: cx + 0.5 * s, y: eyeY + 1.1 * s))
            }

        case .normal, .passwordShy:
            ctx.saveGState()
            ctx.translateBy(x: leftEx, y: eyeY)
            ctx.rotate(by: -6.0 * .pi / 180.0)
            let localEyeRect = CGRect(x: -eyeRx, y: -eyeRy, width: eyeRx * 2, height: eyeRy * 2)
            ctx.setFillColor(skin.eyeWhiteColor.cgColor)
            ctx.fillEllipse(in: localEyeRect)
            if needEyeOutline {
                ctx.setStrokeColor(skin.outlineColor.cgColor)
                ctx.setLineWidth(0.9 * s)
                ctx.strokeEllipse(in: localEyeRect)
            }
            ctx.restoreGState()

            ctx.saveGState()
            ctx.translateBy(x: rightEx, y: eyeY)
            ctx.rotate(by: 6.0 * .pi / 180.0)
            ctx.setFillColor(skin.eyeWhiteColor.cgColor)
            ctx.fillEllipse(in: localEyeRect)
            if needEyeOutline {
                ctx.setStrokeColor(skin.outlineColor.cgColor)
                ctx.setLineWidth(0.9 * s)
                ctx.strokeEllipse(in: localEyeRect)
            }
            ctx.restoreGState()

            let gx = gazeX * 2.0 * s
            let gy = gazeY * 1.6 * s
            let idleInward = sitScale > 0.5 ? 0.55 * s : 0

            let lpx = leftEx + idleInward + gx
            let lpy = eyeY + 0.4 * s + gy
            let rpx = rightEx - idleInward + gx
            let rpy = eyeY + 0.4 * s + gy

            ctx.setFillColor(skin.pupilColor.cgColor)
            ctx.fillEllipse(in: CGRect(x: lpx - pupilRx, y: lpy - pupilRy, width: pupilRx * 2, height: pupilRy * 2))
            ctx.fillEllipse(in: CGRect(x: rpx - pupilRx, y: rpy - pupilRy, width: pupilRx * 2, height: pupilRy * 2))

            if skin == .siamese {
                ctx.setFillColor(UIColor.white.cgColor)
                let sp = 0.75 * s
                ctx.fillEllipse(in: CGRect(x: lpx - 0.6 * s - sp, y: lpy - 1.1 * s - sp, width: sp * 2, height: sp * 2))
                ctx.fillEllipse(in: CGRect(x: rpx - 0.6 * s - sp, y: rpy - 1.1 * s - sp, width: sp * 2, height: sp * 2))
            }
        }
    }

    private func drawLine(_ ctx: CGContext, _ p0: CGPoint, _ p1: CGPoint) {
        ctx.move(to: p0)
        ctx.addLine(to: p1)
        ctx.strokePath()
    }
}


private final class WeakDisplayLinkProxy: NSObject {
    weak var target: CatOverlayView?
    init(_ target: CatOverlayView) {
        self.target = target
    }

    @objc func tick(_ link: CADisplayLink) {
        target?.handleDisplayLink(link)
    }
}

/// High-framerate procedural Cat overlay rendered on top of the iOS keyboard.
/// Zero network, zero retain cycles, auto-pauses CADisplayLink at idle (0% CPU).
public final class CatOverlayView: UIView {
    private var catCenterX: CGFloat = 0
    private var catCenterY: CGFloat = 0
    private var headerHeightPt: CGFloat = 52
    private var catScale: CGFloat = 0.94

    private let headRadiusX: CGFloat = 18.5
    private let pawStrokeWidth: CGFloat = 6.8
    private let shoulderOffsetX: CGFloat = 8.8
    private let shoulderOffsetY: CGFloat = 11.5
    private let hangPawLength: CGFloat = 26.5

    public private(set) var skin: CatSkin = .black
    private var posture: CatPosture = .idleSit
    private var postureBlend: CGFloat = 0
    private var expression: CatExpression = .normal
    private var isPasswordMode: Bool = false
    private var isDarkMode: Bool = false

    private let catDrawer = CatVectorDrawer()

    private var lastKeyDownTimeMs: Double = 0
    private var lastDeleteTimeMs: Double = 0
    private var blinkEndTimeMs: Double = 0

    private var recentTapTimes: [Double] = []
    private var comboCount: Int = 0
    private var lastComboTapMs: Double = 0
    private var lastSweatSpawnMs: Double = 0
    private var sweatSideToggle: CGFloat = -1

    private var gazeTargetX: CGFloat = 0
    private var gazeTargetY: CGFloat = 0
    private var gazeCurrentX: CGFloat = 0
    private var gazeCurrentY: CGFloat = 0

    private let leftPaw = PawState(isRight: false)
    private let rightPaw = PawState(isRight: true)

    private let pawParticles: [PawPrintParticle] = (0..<40).map { _ in PawPrintParticle() }
    private let sweatDrops: [SweatDrop] = (0..<6).map { _ in SweatDrop() }
    private let comboPopup = ComboPopup()

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var blinkWorkItem: DispatchWorkItem?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        isUserInteractionEnabled = false
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
    }

    deinit {
        stopLoop()
        blinkWorkItem?.cancel()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            scheduleNextIdleBlink()
        } else {
            stopLoop()
            blinkWorkItem?.cancel()
            leftPaw.reset()
            rightPaw.reset()
            posture = .idleSit
            postureBlend = 0
            if !isPasswordMode { expression = .normal }
        }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        catCenterX = bounds.width * 0.812
        catCenterY = headerHeightPt * 0.48
        resetPawRestPositions()
    }

    public func setHeaderHeight(_ pt: CGFloat) {
        guard abs(headerHeightPt - pt) > 0.5 else { return }
        headerHeightPt = pt
        catCenterY = headerHeightPt * 0.48
        resetPawRestPositions()
        setNeedsDisplay()
    }

    public func setCatScale(_ scale: CGFloat) {
        guard abs(catScale - scale) > 0.01 else { return }
        catScale = scale
        setNeedsDisplay()
    }

    public func setSkin(_ newSkin: CatSkin) {
        guard skin != newSkin else { return }
        skin = newSkin
        setNeedsDisplay()
    }

    public func setDarkMode(_ dark: Bool) {
        guard isDarkMode != dark else { return }
        isDarkMode = dark
        setNeedsDisplay()
    }

    public func setPasswordMode(_ enabled: Bool) {
        guard isPasswordMode != enabled else { return }
        isPasswordMode = enabled
        if enabled {
            expression = .passwordShy
            leftPaw.reset()
            rightPaw.reset()
            for p in pawParticles { p.active = false }
            for s in sweatDrops { s.active = false }
            comboPopup.active = false
            comboCount = 0
            stopLoop()
        } else {
            expression = .normal
        }
        setNeedsDisplay()
    }

    public func onKeyStrike(keyX: CGFloat, keyY: CGFloat, type: KeyFeedbackType) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        if isPasswordMode { return }

        let now = CACurrentMediaTime() * 1000.0
        lastKeyDownTimeMs = now
        posture = .activeHang

        recentTapTimes.append(now)
        recentTapTimes.removeAll { now - $0 > 1400.0 }

        if now - lastComboTapMs > 2400.0 {
            comboCount = 1
        } else {
            comboCount += 1
        }
        lastComboTapMs = now

        if comboCount == 30 || comboCount == 50 || comboCount == 100 || (comboCount > 100 && comboCount % 50 == 0) {
            triggerComboPopup(comboCount)
        }

        if type == .delete {
            lastDeleteTimeMs = now
            expression = .angryDelete
        } else if now - lastDeleteTimeMs > 220.0 {
            expression = .normal
        }

        let dx = keyX - catCenterX
        let dy = keyY - catCenterY
        let dist = max(1.0, hypot(dx, dy))
        gazeTargetX = min(1.0, max(-1.0, dx / dist))
        gazeTargetY = min(1.0, max(-0.4, dy / dist))

        let preferRight = (type == .delete || type == .action || keyX > catCenterX - 12.0)
        let chosenPaw: PawState
        if preferRight && !rightPaw.isBusy {
            chosenPaw = rightPaw
        } else if !preferRight && !leftPaw.isBusy {
            chosenPaw = leftPaw
        } else if preferRight && !leftPaw.isBusy {
            chosenPaw = leftPaw
        } else if !preferRight && !rightPaw.isBusy {
            chosenPaw = rightPaw
        } else {
            chosenPaw = preferRight ? rightPaw : leftPaw
        }

        let anchorX = catCenterX + (chosenPaw.isRight ? shoulderOffsetX : -shoulderOffsetX)
        chosenPaw.strike(tx: keyX, ty: keyY, anchorX: anchorX)

        if type == .letter || type == .space {
            spawnPawPrints(cx: keyX, cy: keyY)
        }

        if type != .delete && recentTapTimes.count >= 5 && now - lastSweatSpawnMs > 220.0 {
            spawnSweatDrop()
            lastSweatSpawnMs = now
        }

        startLoopIfNeeded()
    }

    private func triggerComboPopup(_ count: Int) {
        comboPopup.active = true
        comboPopup.text = "×\(count)"
        comboPopup.echoText = count == 30 ? "×100" : "×\(count)"
        comboPopup.ageMs = 0
    }

    private func spawnPawPrints(cx: CGFloat, cy: CGFloat) {
        let count = Float.random(in: 0..<1) < 0.55 ? 2 : 1
        var spawned = 0
        for p in pawParticles where !p.active {
            p.active = true
            p.x = cx + CGFloat.random(in: -12...12)
            p.y = cy - CGFloat.random(in: 4...14)
            p.vx = CGFloat.random(in: -55...55)
            p.vy = -CGFloat.random(in: 55...137)
            p.gravity = 330
            p.ageMs = 0
            p.lifeMs = CGFloat.random(in: 560...740)
            p.baseScale = CGFloat.random(in: 0.56...0.86)
            p.rotationDeg = CGFloat.random(in: -22...22)
            p.angularVel = CGFloat.random(in: -35...35)
            p.alpha = 1
            spawned += 1
            if spawned >= count { break }
        }
    }

    private func spawnSweatDrop() {
        for s in sweatDrops where !s.active {
            sweatSideToggle = -sweatSideToggle
            s.active = true
            s.side = sweatSideToggle
            s.offsetX = sweatSideToggle * (headRadiusX + 4.0)
            s.offsetY = -6.0 + CGFloat.random(in: 0...6)
            s.vx = sweatSideToggle * CGFloat.random(in: 16...26)
            s.vy = -14.0
            s.ageMs = 0
            s.lifeMs = CGFloat.random(in: 480...620)
            s.scale = CGFloat.random(in: 0.85...1.15)
            break
        }
    }

    private func resetPawRestPositions() {
        leftPaw.tipX = catCenterX - shoulderOffsetX
        leftPaw.tipY = catCenterY + shoulderOffsetY + hangPawLength
        rightPaw.tipX = catCenterX + shoulderOffsetX
        rightPaw.tipY = catCenterY + shoulderOffsetY + hangPawLength
    }

    private func startLoopIfNeeded() {
        guard displayLink == nil, window != nil else { return }
        lastTimestamp = 0
        let link = CADisplayLink(target: WeakDisplayLinkProxy(self), selector: #selector(WeakDisplayLinkProxy.tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func stopLoop() {
        displayLink?.invalidate()
        displayLink = nil
        lastTimestamp = 0
    }

    private func scheduleNextIdleBlink() {
        blinkWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.window != nil else { return }
            if !self.isPasswordMode && self.posture == .idleSit && self.expression == .normal {
                let now = CACurrentMediaTime() * 1000.0
                self.blinkEndTimeMs = now + 135.0
                self.expression = .blink
                self.startLoopIfNeeded()
            }
            self.scheduleNextIdleBlink()
        }
        blinkWorkItem = item
        let delay = Double.random(in: 2.4...4.6)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    fileprivate func handleDisplayLink(_ link: CADisplayLink) {
        let dtMs: CGFloat
        if lastTimestamp == 0 {
            dtMs = 16.6
        } else {
            dtMs = min(40.0, max(1.0, CGFloat((link.timestamp - lastTimestamp) * 1000.0)))
        }
        lastTimestamp = link.timestamp

        let keepRunning = stepSimulation(dtMs: dtMs)
        setNeedsDisplay()
        if !keepRunning {
            stopLoop()
        }
    }

    private func stepSimulation(dtMs: CGFloat) -> Bool {
        let now = CACurrentMediaTime() * 1000.0
        let dtSec = dtMs / 1000.0
        var keepRunning = false

        if posture == .activeHang && now - lastKeyDownTimeMs > 580.0 && !leftPaw.isAnimating && !rightPaw.isAnimating {
            posture = .idleSit
            gazeTargetX = 0
            gazeTargetY = 0
        }

        let targetBlend: CGFloat = posture == .activeHang ? 1.0 : 0.0
        if abs(postureBlend - targetBlend) > 0.005 {
            let step = dtMs / 140.0
            postureBlend = postureBlend < targetBlend ? min(1.0, postureBlend + step) : max(0.0, postureBlend - step)
            keepRunning = true
        } else {
            postureBlend = targetBlend
        }

        if !isPasswordMode {
            switch expression {
            case .blink:
                if now >= blinkEndTimeMs {
                    expression = .normal
                } else {
                    keepRunning = true
                }
            case .angryDelete:
                if now - lastDeleteTimeMs > 230.0 {
                    expression = .normal
                } else {
                    keepRunning = true
                }
            default:
                break
            }
        }

        let gazeLerp = min(1.0, max(0.0, dtMs / 55.0))
        gazeCurrentX += (gazeTargetX - gazeCurrentX) * gazeLerp
        gazeCurrentY += (gazeTargetY - gazeCurrentY) * gazeLerp
        if abs(gazeTargetX - gazeCurrentX) > 0.01 || abs(gazeTargetY - gazeCurrentY) > 0.01 {
            keepRunning = true
        }

        if updatePaw(leftPaw, dtMs: dtMs) { keepRunning = true }
        if updatePaw(rightPaw, dtMs: dtMs) { keepRunning = true }

        for p in pawParticles where p.active {
            p.ageMs += dtMs
            if p.ageMs >= p.lifeMs {
                p.active = false
                continue
            }
            p.vy += p.gravity * dtSec
            p.x += p.vx * dtSec
            p.y += p.vy * dtSec
            p.rotationDeg += p.angularVel * dtSec
            let t = p.ageMs / p.lifeMs
            p.alpha = min(1.0, max(0.0, 1.0 - t * t))
            keepRunning = true
        }

        for s in sweatDrops where s.active {
            s.ageMs += dtMs
            if s.ageMs >= s.lifeMs {
                s.active = false
                continue
            }
            s.vy += 145.0 * dtSec
            s.offsetX += s.vx * dtSec
            s.offsetY += s.vy * dtSec
            keepRunning = true
        }

        if comboPopup.active {
            comboPopup.ageMs += dtMs
            if comboPopup.ageMs >= comboPopup.lifeMs {
                comboPopup.active = false
            } else {
                keepRunning = true
            }
        }

        if posture == .activeHang {
            keepRunning = true
        }

        return keepRunning
    }

    private func updatePaw(_ paw: PawState, dtMs: CGFloat) -> Bool {
        let anchorX = catCenterX + (paw.isRight ? shoulderOffsetX : -shoulderOffsetX)
        let anchorY = catCenterY + shoulderOffsetY
        let restX = anchorX
        let restY = anchorY + hangPawLength

        if paw.phase == .rest {
            paw.tipX = restX
            paw.tipY = restY
            return false
        }

        paw.elapsedMs += dtMs
        switch paw.phase {
        case .extending:
            let t = min(1.0, max(0.0, paw.elapsedMs / 38.0))
            let eased = 1.0 - (1.0 - t) * (1.0 - t)
            paw.tipX = restX + (paw.targetX - restX) * eased
            paw.tipY = restY + (paw.targetY - restY) * eased
            if t >= 1.0 {
                paw.phase = .holding
                paw.elapsedMs = 0
            }
        case .holding:
            paw.tipX = paw.targetX
            paw.tipY = paw.targetY
            if paw.elapsedMs >= 26.0 {
                paw.phase = .retracting
                paw.elapsedMs = 0
            }
        case .retracting:
            let t = min(1.0, max(0.0, paw.elapsedMs / 120.0))
            let eased = t * t * (3.0 - 2.0 * t)
            paw.tipX = paw.targetX + (restX - paw.targetX) * eased
            paw.tipY = paw.targetY + (restY - paw.targetY) * eased
            if t >= 1.0 {
                paw.phase = .rest
                paw.elapsedMs = 0
                paw.tipX = restX
                paw.tipY = restY
            }
        case .rest:
            break
        }
        return paw.isAnimating
    }

    public override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), bounds.width > 0, bounds.height > 0 else { return }

        drawPawPrintParticles(in: ctx)
        drawComboPopup(in: ctx)
        drawCatCharacter(in: ctx)
        drawSweatDrops(in: ctx)
    }

    private func drawCatCharacter(in ctx: CGContext) {
        if !isPasswordMode {
            if postureBlend > 0.05 || leftPaw.isAnimating || rightPaw.isAnimating {
                drawElasticPaw(in: ctx, paw: leftPaw)
                drawElasticPaw(in: ctx, paw: rightPaw)
            }
        }

        let sitScale: CGFloat = isPasswordMode ? 1.0 : (1.0 - postureBlend)
        catDrawer.drawCatBodyAndFace(
            in: ctx,
            skin: skin,
            cx: catCenterX,
            cy: catCenterY,
            scale: catScale,
            sitScale: sitScale,
            expression: expression,
            gazeX: gazeCurrentX,
            gazeY: gazeCurrentY,
            isDarkMode: isDarkMode
        )
    }

    private func drawElasticPaw(in ctx: CGContext, paw: PawState) {
        let anchorX = catCenterX + (paw.isRight ? shoulderOffsetX : -shoulderOffsetX)
        let anchorY = catCenterY + shoulderOffsetY
        let tipX = paw.tipX
        let tipY = (paw.phase == .rest) ? (anchorY + hangPawLength * postureBlend) : paw.tipY

        let path = CGMutablePath()
        path.move(to: CGPoint(x: anchorX, y: anchorY))

        if paw.phase == .retracting {
            let t = min(1.0, max(0.0, paw.elapsedMs / 120.0))
            let bendEnvelope = sin(t * .pi)
            let dx = tipX - anchorX
            let dy = tipY - anchorY
            let len = max(1.0, hypot(dx, dy))
            let nx = -dy / len
            let ny = dx / len
            let bendPt = min(26.0, len * 0.22) * bendEnvelope * paw.whipSign
            let ctrl = CGPoint(x: (anchorX + tipX) * 0.5 + nx * bendPt, y: (anchorY + tipY) * 0.5 + ny * bendPt)
            path.addQuadCurve(to: CGPoint(x: tipX, y: tipY), control: ctrl)
        } else if paw.phase == .rest {
            let curveDir: CGFloat = paw.isRight ? 1.0 : 0.7
            let ctrl = CGPoint(x: anchorX + curveDir * 1.8, y: (anchorY + tipY) * 0.52)
            let end = CGPoint(x: tipX + (paw.isRight ? 0.6 : 1.2), y: tipY)
            path.addQuadCurve(to: end, control: ctrl)
        } else {
            path.addLine(to: CGPoint(x: tipX, y: tipY))
        }

        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        if skin.needsLightOutline || isDarkMode {
            let outline = skin == .black ? UIColor(catHex: 0x3D424F) : skin.outlineColor
            ctx.addPath(path)
            ctx.setStrokeColor(outline.cgColor)
            ctx.setLineWidth(pawStrokeWidth + 2.0)
            ctx.strokePath()
        }

        let pawColor = paw.isRight ? skin.rightPawColor : skin.leftPawColor
        ctx.addPath(path)
        ctx.setStrokeColor(pawColor.cgColor)
        ctx.setLineWidth(pawStrokeWidth)
        ctx.strokePath()
    }

    private func drawPawPrintParticles(in ctx: CGContext) {
        for (index, p) in pawParticles.enumerated() where p.active && p.alpha > 0.01 {
            let baseColor: UIColor
            if isDarkMode && skin == .black {
                baseColor = UIColor(catHex: 0xE8ECF4)
            } else if index % 2 == 0 {
                baseColor = skin.pawPrintColorPrimary
            } else {
                baseColor = skin.pawPrintColorSecondary
            }

            ctx.saveGState()
            ctx.translateBy(x: p.x, y: p.y)
            ctx.rotate(by: p.rotationDeg * .pi / 180.0)
            let s = p.baseScale * (0.85 + 0.15 * p.alpha)
            ctx.scaleBy(x: s, y: s)
            ctx.setFillColor(baseColor.withAlphaComponent(p.alpha * 0.88).cgColor)

            ctx.fillEllipse(in: CGRect(x: -4.6, y: -1.2, width: 9.2, height: 6.6))
            ctx.fillEllipse(in: CGRect(x: -5.8 - 1.85, y: -2.2 - 1.85, width: 3.7, height: 3.7))
            ctx.fillEllipse(in: CGRect(x: -2.2 - 1.95, y: -5.2 - 1.95, width: 3.9, height: 3.9))
            ctx.fillEllipse(in: CGRect(x: 2.2 - 1.95, y: -5.2 - 1.95, width: 3.9, height: 3.9))
            ctx.fillEllipse(in: CGRect(x: 5.8 - 1.85, y: -2.2 - 1.85, width: 3.7, height: 3.7))

            ctx.restoreGState()
        }
    }

    private func drawSweatDrops(in ctx: CGContext) {
        for s in sweatDrops where s.active {
            let t = min(1.0, max(0.0, s.ageMs / s.lifeMs))
            let alpha = sin(t * .pi) * 0.92

            let sx = catCenterX + s.offsetX
            let sy = catCenterY + s.offsetY
            let angleRad = (atan2(s.vy, s.vx) - .pi / 2.0) * 0.25

            ctx.saveGState()
            ctx.translateBy(x: sx, y: sy)
            ctx.rotate(by: angleRad)
            ctx.scaleBy(x: s.scale, y: s.scale)

            let drop = CGMutablePath()
            drop.move(to: CGPoint(x: 0, y: -4.2))
            drop.addQuadCurve(to: CGPoint(x: 0, y: 3.0), control: CGPoint(x: 3.0, y: 0.6))
            drop.addQuadCurve(to: CGPoint(x: 0, y: -4.2), control: CGPoint(x: -3.0, y: 0.6))
            drop.closeSubpath()

            ctx.addPath(drop)
            ctx.setFillColor(UIColor(catHex: 0x7BC8FF, alpha: alpha).cgColor)
            ctx.fillPath()
            ctx.restoreGState()
        }
    }

    private func drawComboPopup(in ctx: CGContext) {
        guard comboPopup.active else { return }
        let t = min(1.0, max(0.0, comboPopup.ageMs / comboPopup.lifeMs))
        let baseX = catCenterX - headRadiusX - 8.0
        let baseY = catCenterY - 14.0 - 12.0 * t

        let popScale: CGFloat = t < 0.18
            ? 0.65 + 0.50 * sin((t / 0.18) * .pi * 0.65)
            : 1.0
        let mainAlpha: CGFloat = t > 0.55 ? max(0, 1.0 - (t - 0.55) / 0.45) : 1.0

        if t < 0.35 {
            let echoT = t / 0.35
            let echoAlpha = (1.0 - echoT) * 0.72
            let echoStr = NSAttributedString(
                string: comboPopup.echoText,
                attributes: [
                    .font: UIFont.systemFont(ofSize: 17.5, weight: .bold),
                    .foregroundColor: UIColor(catHex: 0xFFAE52, alpha: echoAlpha)
                ]
            )
            let size = echoStr.size()
            ctx.saveGState()
            ctx.translateBy(x: baseX + 4.0, y: baseY - 2.0 - 6.0 * echoT)
            let es = 1.0 + 0.25 * echoT
            ctx.scaleBy(x: es, y: es)
            echoStr.draw(at: CGPoint(x: -size.width, y: -size.height * 0.5))
            ctx.restoreGState()
        }

        let mainStr = NSAttributedString(
            string: comboPopup.text,
            attributes: [
                .font: UIFont.systemFont(ofSize: 14.5, weight: .bold),
                .foregroundColor: UIColor(catHex: 0xFF9B38, alpha: mainAlpha)
            ]
        )
        let size = mainStr.size()
        ctx.saveGState()
        ctx.translateBy(x: baseX, y: baseY)
        ctx.scaleBy(x: popScale, y: popScale)
        mainStr.draw(at: CGPoint(x: -size.width, y: -size.height * 0.5))
        ctx.restoreGState()
    }
}
