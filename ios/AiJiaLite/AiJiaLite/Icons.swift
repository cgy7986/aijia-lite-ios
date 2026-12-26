import UIKit

/// 线性图标（对应安卓 IconView）。用 UIBezierPath 重绘，兼容 iOS 10，无 SF Symbols / Canvas 依赖。
/// type: 0 电源 / 1 童锁 / 2 插头 / 3 返回 / 4 右箭头 / 5 刷新 / 6 加号 / 7 时钟 / 8 删除 ×
final class LineIconView: UIView {

    private let iconType: Int
    private let iconColor: UIColor

    init(type: Int, color: UIColor) {
        self.iconType = type
        self.iconColor = color
        super.init(frame: .zero)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let s = min(rect.width, rect.height)
        guard s > 0 else { return }
        let ox = (rect.width - s) / 2
        let oy = (rect.height - s) / 2

        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            return CGPoint(x: ox + s * x, y: oy + s * y)
        }
        func rad(_ deg: CGFloat) -> CGFloat {
            return deg * CGFloat.pi / 180.0
        }
        func stroke(_ path: UIBezierPath) {
            path.lineWidth = s * 0.085
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            iconColor.setStroke()
            path.stroke()
        }

        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        switch iconType {
        case 0: // 电源
            let arc = UIBezierPath(arcCenter: P(0.5, 0.52), radius: s * 0.30,
                                   startAngle: rad(-55), endAngle: rad(235), clockwise: true)
            stroke(arc)
            let stem = UIBezierPath()
            stem.move(to: P(0.5, 0.14))
            stem.addLine(to: P(0.5, 0.48))
            stroke(stem)

        case 1: // 童锁
            let body = UIBezierPath(roundedRect: CGRect(x: ox + s * 0.24, y: oy + s * 0.46, width: s * 0.52, height: s * 0.40),
                                    cornerRadius: s * 0.08)
            stroke(body)
            let sh = UIBezierPath(arcCenter: P(0.5, 0.37), radius: s * 0.16,
                                  startAngle: rad(180), endAngle: rad(360), clockwise: true)
            stroke(sh)
            let legs = UIBezierPath()
            legs.move(to: P(0.34, 0.37))
            legs.addLine(to: P(0.34, 0.46))
            legs.move(to: P(0.66, 0.37))
            legs.addLine(to: P(0.66, 0.46))
            stroke(legs)

        case 2: // 插头
            let body = UIBezierPath(roundedRect: CGRect(x: ox + s * 0.26, y: oy + s * 0.30, width: s * 0.48, height: s * 0.42),
                                    cornerRadius: s * 0.12)
            stroke(body)
            let lines = UIBezierPath()
            lines.move(to: P(0.40, 0.30))
            lines.addLine(to: P(0.40, 0.12))
            lines.move(to: P(0.60, 0.30))
            lines.addLine(to: P(0.60, 0.12))
            lines.move(to: P(0.50, 0.72))
            lines.addLine(to: P(0.50, 0.90))
            stroke(lines)

        case 3: // 返回 <
            let p = UIBezierPath()
            p.move(to: P(0.62, 0.24))
            p.addLine(to: P(0.36, 0.50))
            p.addLine(to: P(0.62, 0.76))
            stroke(p)

        case 4: // 右箭头 >
            let p = UIBezierPath()
            p.move(to: P(0.38, 0.24))
            p.addLine(to: P(0.64, 0.50))
            p.addLine(to: P(0.38, 0.76))
            stroke(p)

        case 5: // 刷新
            let arc = UIBezierPath(arcCenter: P(0.5, 0.5), radius: s * 0.30,
                                   startAngle: rad(-70), endAngle: rad(230), clockwise: true)
            stroke(arc)
            let head = UIBezierPath()
            head.move(to: P(0.66, 0.16))
            head.addLine(to: P(0.74, 0.32))
            head.addLine(to: P(0.57, 0.34))
            stroke(head)

        case 6: // 加号
            let p = UIBezierPath()
            p.move(to: P(0.2, 0.5))
            p.addLine(to: P(0.8, 0.5))
            p.move(to: P(0.5, 0.2))
            p.addLine(to: P(0.5, 0.8))
            stroke(p)

        case 7: // 时钟
            let p = UIBezierPath(ovalIn: CGRect(x: ox + s * 0.18, y: oy + s * 0.18, width: s * 0.64, height: s * 0.64))
            p.move(to: P(0.5, 0.5))
            p.addLine(to: P(0.5, 0.32))
            p.move(to: P(0.5, 0.5))
            p.addLine(to: P(0.68, 0.6))
            stroke(p)

        case 8: // 删除 ×
            let p = UIBezierPath()
            p.move(to: P(0.28, 0.28))
            p.addLine(to: P(0.72, 0.72))
            p.move(to: P(0.72, 0.28))
            p.addLine(to: P(0.28, 0.72))
            stroke(p)

        default:
            break
        }
    }
}

/// 圆形底色 + 居中线性图标（对应安卓的圆形图标容器）
final class IconCircleView: UIView {
    private let iconView: LineIconView

    init(iconType: Int, iconColor: UIColor, bgColor: UIColor, diameter: CGFloat = 44, iconSize: CGFloat = 24) {
        self.iconView = LineIconView(type: iconType, color: iconColor)
        super.init(frame: .zero)
        backgroundColor = bgColor
        layer.cornerRadius = diameter / 2
        translatesAutoresizingMaskIntoConstraints = false
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: diameter),
            heightAnchor.constraint(equalToConstant: diameter),
            iconView.widthAnchor.constraint(equalToConstant: iconSize),
            iconView.heightAnchor.constraint(equalToConstant: iconSize),
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
