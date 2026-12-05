//
//  INDSStyledButtonView.swift
//  eDuo
//
//  Ported and adapted from the private `StyledControllerButtonView` nested in
//  iGBA's CustomControllerView.swift. Renders a single
//  on-screen button from an `INDSButtonStyle` (vector text, or an imported
//  image). No macro-slot gesture handling here (eDuo has no macros) — this
//  view is purely visual; `NDSControllerView` owns all touch/hit-testing.
//

import UIKit

final class INDSStyledButtonView: UIView {

    let buttonID: INDSControllerButtonID
    let style: INDSButtonStyle

    private let imageView = UIImageView()
    private let label = UILabel()

    init(buttonID: INDSControllerButtonID, style: INDSButtonStyle) {
        self.buttonID = buttonID
        self.style = style
        super.init(frame: .zero)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        clipsToBounds = false

        switch style.kind {
        case .image:
            // A persisted `.image` style with missing/undecodable data used to
            // render a fully invisible (but still tappable) button in iGBA —
            // fall back to the text style instead of leaving nothing at all.
            if let custom = style.customImage() {
                imageView.image = custom
                imageView.contentMode = .scaleAspectFit
                imageView.clipsToBounds = false
                addSubview(imageView)
            } else {
                configureTextStyle()
            }
        case .text:
            configureTextStyle()
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    /// Set by `NDSControllerView`. VoiceOver's double-tap has to land here
    /// because this view has `isUserInteractionEnabled = false` and never sees
    /// a touch — the parent owns multi-touch resolution for the whole overlay.
    var onAccessibilityActivate: (() -> Void)?

    override func accessibilityActivate() -> Bool {
        guard let onAccessibilityActivate else { return false }
        onAccessibilityActivate()
        return true
    }

    private func configureTextStyle() {
        backgroundColor = style.backgroundColor()
        layer.borderColor = style.borderColor().cgColor
        layer.borderWidth = CGFloat(style.borderWidth)
        layer.cornerCurve = .continuous
        clipsToBounds = true
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.5
        label.numberOfLines = 1
        label.textColor = style.textColor()
        label.text = (style.label?.isEmpty == false) ? style.label : buttonID.defaultStyleLabel
        addSubview(label)
    }

    /// «Toggle» buttons that are latched down: a bright ring (the controller view also lifts its opacity).
    private let badge = UILabel()

    /// Small corner tag for what is switched on for this button: T (turbo), H (hold). Empty hides it.
    func setModeBadge(_ text: String) {
        if badge.superview == nil {
            badge.font = .systemFont(ofSize: 9, weight: .heavy)
            badge.textColor = .black
            badge.textAlignment = .center
            badge.backgroundColor = UIColor.systemYellow
            badge.layer.cornerRadius = 4
            badge.clipsToBounds = true
            badge.isUserInteractionEnabled = false
            addSubview(badge)
        }
        guard badge.text != text else { return }
        badge.text = text
        badge.isHidden = text.isEmpty
        let w = max(14, CGFloat(text.count) * 8 + 6)
        badge.frame = CGRect(x: bounds.maxX - w - 2, y: 2, width: w, height: 13)
    }

    private(set) var isLatched = false
    private var restingBorder: (color: CGColor?, width: CGFloat)?

    func setLatched(_ on: Bool) {
        guard on != isLatched else { return }
        isLatched = on
        if on {
            restingBorder = (layer.borderColor, layer.borderWidth)
            layer.borderColor = UIColor.systemYellow.cgColor
            layer.borderWidth = max(3, layer.borderWidth + 1.5)
        } else {
            if let resting = restingBorder {
                layer.borderColor = resting.color
                layer.borderWidth = resting.width
            }
            restingBorder = nil
        }
    }

    /// Called by `NDSControllerView.updateButtonFrames` whenever the frame
    /// changes so size-dependent properties (font size, corner radius) stay
    /// in sync without rebuilding the whole layout.
    func updateForSize(_ size: CGSize) {
        switch style.kind {
        case .image where imageView.superview != nil:
            imageView.frame = bounds
        default:
            layer.cornerRadius = style.cornerRadius(for: size)
            label.frame = bounds.insetBy(dx: max(2, CGFloat(style.borderWidth)),
                                         dy: max(2, CGFloat(style.borderWidth)))
            label.font = style.uiFont(forSize: size)
        }
        if let text = badge.text, !text.isEmpty {
            let w = max(14, CGFloat(text.count) * 8 + 6)
            badge.frame = CGRect(x: bounds.maxX - w - 2, y: 2, width: w, height: 13)
        }
    }
}
