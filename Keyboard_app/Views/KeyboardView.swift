//
//  KeyboardView.swift
//  sb_26sp_app
//
//  Created by 大澤清乃 on 2026/06/11.
//

import UIKit

protocol KeyboardViewDelegate: AnyObject {
    func keyboardView(_ view: KeyboardView, didPress event: KeyPressEvent)
    func keyboardView(_ view: KeyboardView, didSelect candidate: ConversionCandidate)
}

final class KeyboardView: UIView {

    static let candidateBarHeight: CGFloat = 44

    weak var delegate: KeyboardViewDelegate?

    private var theme: Theme
    private let candidateBar: CandidateBarView
    private let rowStack = UIStackView()
    private let sentimentBackdrop = CAGradientLayer()
    private var keyRows: [KeyRowLayout] = []
    private var candidateTop: NSLayoutConstraint?
    private var rowStackBottom: NSLayoutConstraint?
    private var appliedDivision = DivisionLayout(vertical: nil, horizontal: nil, size: .zero)
    private var lastLaidOutSize: CGSize = .zero
    private weak var returnKeyView: FlickKeyView?
    private var returnKeyLabel = "決定"
    private var backdropPolarity: SentimentPolarity?
    private var scoredPolarity: SentimentPolarity = .neutral
    private var backdropEnabled = true

    init(theme: Theme = .default) {
        self.theme = theme
        self.candidateBar = CandidateBarView(theme: theme)
        super.init(frame: .zero)
        setupUI()
        buildKeys()
    }

    required init?(coder: NSCoder) {
        self.theme = .default
        self.candidateBar = CandidateBarView(theme: .default)
        super.init(coder: coder)
        setupUI()
        buildKeys()
    }

    func updateTheme(_ theme: Theme) {
        self.theme = theme
        applySentimentBackdrop(animated: false)
        candidateBar.applyTheme(theme)
        for row in keyRows {
            for keyView in row.keys {
                keyView.applyTheme(theme)
            }
        }
    }

    func updateReturnKeyLabel(_ label: String) {
        returnKeyLabel = label
        returnKeyView?.updateCenterLabel(label)
    }

    func setCandidates(_ candidates: [ConversionCandidate]) {
        candidateBar.setCandidates(candidates)
    }

    func setLiveSentiment(_ result: SentimentResult?) {
        backdropEnabled = LiveBackdropSetting.isEnabled
        scoredPolarity = result?.polarity ?? .neutral
        candidateBar.setLiveSentiment(result, showsBadge: CandidateSentimentSetting.isEnabled)
        applySentimentBackdrop(animated: true)
    }

    func reloadBackdropSetting() {
        backdropEnabled = LiveBackdropSetting.isEnabled
        applySentimentBackdrop(animated: false)
        candidateBar.setBadgeEnabled(CandidateSentimentSetting.isEnabled)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        sentimentBackdrop.frame = bounds
        // 折りたたみで幅が変わったときは、予約領域の読み直しを updateConstraints に戻す
        if bounds.size != lastLaidOutSize {
            lastLaidOutSize = bounds.size
            setNeedsUpdateConstraints()
        }
    }

    /// iOS 27.1 以降、独自レイアウトはヒンジの division をまたがない。
    /// 領域の読み取りは updateConstraints で行い、変化したらシステムが再実行する。
    override func updateConstraints() {
        let division = DivisionLayout(
            vertical: reservedDivision(vertical: true),
            horizontal: reservedDivision(vertical: false),
            size: bounds.size
        )
        if division != appliedDivision {
            appliedDivision = division
            applyDivision(division)
        }
        super.updateConstraints()
    }

    /// 縦の折り目は幅が狭く、横の折り目は高さが狭い。キーボードに重なるものだけ返す。
    private func reservedDivision(vertical: Bool) -> CGRect? {
        guard #available(iOS 27.1, *) else { return nil }
        guard bounds.width > 1, bounds.height > 1 else { return nil }
        return reservedRegions(kind: .division).map(\.frame).first { frame in
            let isVertical = frame.width < frame.height
            return isVertical == vertical && frame.intersects(bounds)
        }
    }

    private func applySentimentBackdrop(animated: Bool) {
        let polarity = backdropEnabled ? scoredPolarity : .neutral
        candidateBar.applyPolarityTint(polarity)
        let colors = Self.backdropColors(for: polarity)
        let cgColors = colors.map(\.cgColor)
        let changed = backdropPolarity != polarity
        sentimentBackdrop.removeAnimation(forKey: "colors")
        if animated, changed {
            let animation = CABasicAnimation(keyPath: "colors")
            animation.fromValue = sentimentBackdrop.presentation()?.colors ?? sentimentBackdrop.colors
            animation.toValue = cgColors
            animation.duration = 0.25
            sentimentBackdrop.add(animation, forKey: "colors")
        }
        backdropPolarity = polarity
        sentimentBackdrop.colors = cgColors
        backgroundColor = polarity == .neutral ? colors[0] : .clear
    }

    private static func backdropColors(for polarity: SentimentPolarity) -> [UIColor] {
        switch polarity {
        case .positive:
            return [
                UIColor(red: 0.93, green: 0.18, blue: 0.16, alpha: 1),
                UIColor(red: 1.00, green: 0.55, blue: 0.12, alpha: 1),
            ]
        case .negative:
            return [
                UIColor(red: 0.16, green: 0.38, blue: 0.86, alpha: 1),
                UIColor(red: 0.05, green: 0.05, blue: 0.08, alpha: 1),
            ]
        case .neutral:
            return [
                UIColor(white: 0.90, alpha: 1),
                UIColor(white: 0.90, alpha: 1),
            ]
        }
    }

    private func setupUI() {
        sentimentBackdrop.startPoint = CGPoint(x: 0.5, y: 0)
        sentimentBackdrop.endPoint = CGPoint(x: 0.5, y: 1)
        layer.insertSublayer(sentimentBackdrop, at: 0)
        applySentimentBackdrop(animated: false)

        candidateBar.translatesAutoresizingMaskIntoConstraints = false
        candidateBar.onSelect = { [weak self] candidate in
            guard let self else { return }
            self.delegate?.keyboardView(self, didSelect: candidate)
        }
        addSubview(candidateBar)

        rowStack.axis = .vertical
        rowStack.spacing = 6
        rowStack.distribution = .fillEqually
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rowStack)

        let candidateTop = candidateBar.topAnchor.constraint(equalTo: topAnchor)
        let rowStackBottom = rowStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)
        self.candidateTop = candidateTop
        self.rowStackBottom = rowStackBottom

        NSLayoutConstraint.activate([
            candidateTop,
            candidateBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            candidateBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            candidateBar.heightAnchor.constraint(equalToConstant: Self.candidateBarHeight),

            rowStack.topAnchor.constraint(equalTo: candidateBar.bottomAnchor, constant: 4),
            rowStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            rowStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            rowStackBottom,
        ])
    }

    private func buildKeys() {
        for (rowIndex, row) in kanaKeyLayout.enumerated() {
            let isBottom = rowIndex == kanaKeyLayout.count - 1
            var keys: [FlickKeyView] = []
            for key in row {
                let keyView = FlickKeyView(key: key, theme: theme)
                if key.type == .return {
                    returnKeyView = keyView
                }
                keyView.onKeyPress = { [weak self] key, direction, char in
                    guard let self else { return }
                    self.delegate?.keyboardView(self, didPress: KeyPressEvent(
                        keyLabel: key.center,
                        flickDirection: direction.logLabel,
                        outputText: char,
                        actionType: .character,
                        documentContextBefore: nil
                    ))
                }
                keyView.onSpecialKeyPress = { [weak self] key, direction in
                    guard let self else { return }
                    let actionType: KeyInputActionType
                    let output: String
                    switch key.type {
                    case .delete:
                        actionType = .delete
                        output = ""
                    case .space:
                        actionType = .space
                        output = " "
                    case .return:
                        actionType = .return
                        output = "\n"
                    case .nextKeyboard:
                        actionType = .nextKeyboard
                        output = ""
                    default:
                        return
                    }
                    self.delegate?.keyboardView(self, didPress: KeyPressEvent(
                        keyLabel: self.keyLabel(for: key),
                        flickDirection: direction.logLabel,
                        outputText: output,
                        actionType: actionType,
                        documentContextBefore: nil
                    ))
                }
                keyView.heightAnchor.constraint(greaterThanOrEqualToConstant: 46).isActive = true
                keys.append(keyView)
            }

            var bottomWidths: [NSLayoutConstraint] = []
            if isBottom, keys.count == 4 {
                let nextKey = keys[0]
                let spaceKey = keys[1]
                let returnKey = keys[2]
                let deleteKey = keys[3]
                bottomWidths = [
                    nextKey.widthAnchor.constraint(equalTo: deleteKey.widthAnchor),
                    returnKey.widthAnchor.constraint(equalTo: deleteKey.widthAnchor),
                    spaceKey.widthAnchor.constraint(equalTo: nextKey.widthAnchor, multiplier: 2.0),
                ]
                NSLayoutConstraint.activate(bottomWidths)
            }

            let layout = KeyRowLayout(keys: keys, isBottomRow: isBottom, bottomWidthConstraints: bottomWidths)
            keyRows.append(layout)
            rowStack.addArrangedSubview(layout.container)
        }
    }

    private func applyDivision(_ division: DivisionLayout) {
        applyHorizontalDivision(division.horizontal, height: division.size.height)
        let rowWidth = max(0, division.size.width - 8)
        for row in keyRows {
            applyVerticalDivision(division.vertical, to: row, rowWidth: rowWidth, rowMinX: 4)
        }
        let verticalInBar = division.vertical.flatMap { frame -> CGRect? in
            let bar = CGRect(x: 0, y: 0, width: division.size.width, height: Self.candidateBarHeight)
            return frame.intersects(bar) ? frame : nil
        }
        candidateBar.applyVerticalDivision(verticalInBar)
    }

    /// ノートパソコンのように横へ折れているときは、キー列を折り目の広い側へ寄せる
    private func applyHorizontalDivision(_ fold: CGRect?, height: CGFloat) {
        guard let candidateTop, let rowStackBottom else { return }
        guard let fold, height > 1 else {
            candidateTop.constant = 0
            rowStackBottom.constant = -4
            return
        }
        let above = fold.minY
        let below = height - fold.maxY
        let minimum = Self.candidateBarHeight + 54
        if below >= above && below >= minimum {
            candidateTop.constant = max(0, fold.maxY)
            rowStackBottom.constant = -4
        } else if above >= minimum {
            candidateTop.constant = 0
            rowStackBottom.constant = -(height - fold.minY + 4)
        } else if below >= above {
            candidateTop.constant = max(0, fold.maxY)
            rowStackBottom.constant = -4
        } else {
            candidateTop.constant = 0
            rowStackBottom.constant = -(height - fold.minY + 4)
        }
    }

    /// 本のように縦へ折れているときは、各行を折り目の左右に分け、折り目の幅だけ空ける
    private func applyVerticalDivision(_ fold: CGRect?, to row: KeyRowLayout, rowWidth: CGFloat, rowMinX: CGFloat) {
        guard let fold, rowWidth > 1 else {
            row.placeAllKeysOnTheLeft()
            return
        }
        let localMin = fold.minX - rowMinX
        let localMax = fold.maxX - rowMinX
        let leftWidth = min(max(localMin, 0), rowWidth)
        let rightStart = min(max(localMax, 0), rowWidth)
        let gapWidth = max(0, rightStart - leftWidth)
        guard gapWidth > 0.5, leftWidth > 1, rowWidth - rightStart > 1 else {
            row.placeAllKeysOnTheLeft()
            return
        }

        let gap = CGRect(x: leftWidth, y: 0, width: gapWidth, height: 1)
        let slot = rowWidth / CGFloat(row.keys.count)
        var leftKeys: [FlickKeyView] = []
        var rightKeys: [FlickKeyView] = []
        for (index, key) in row.keys.enumerated() {
            let frame = CGRect(x: CGFloat(index) * slot, y: 0, width: slot, height: 1)
            if frame.midX <= gap.midX {
                leftKeys.append(key)
            } else {
                rightKeys.append(key)
            }
        }
        row.place(leftKeys: leftKeys, rightKeys: rightKeys, leftWidth: leftWidth, gapWidth: gapWidth)
    }

    private func keyLabel(for key: FlickKey) -> String {
        switch key.type {
        case .space: return "空白"
        case .delete: return "⌫"
        case .nextKeyboard: return "🌐"
        case .return: return returnKeyLabel
        default: return key.center
        }
    }
}

/// キーボードに重なっているヒンジ領域。縦は左右分割、横は上下のどちらかへ避ける。
private struct DivisionLayout: Equatable {
    var vertical: CGRect?
    var horizontal: CGRect?
    var size: CGSize
}

/// 1行を左右のキー群と、そのあいだの折り目ギャップに分ける
private final class KeyRowLayout {
    let container = UIView()
    let left = UIStackView()
    let right = UIStackView()
    let gap = UIView()
    let keys: [FlickKeyView]
    let isBottomRow: Bool
    let bottomWidthConstraints: [NSLayoutConstraint]
    private let gapWidth: NSLayoutConstraint
    private let leftWidth: NSLayoutConstraint
    private let rightWidth: NSLayoutConstraint

    init(keys: [FlickKeyView], isBottomRow: Bool, bottomWidthConstraints: [NSLayoutConstraint]) {
        self.keys = keys
        self.isBottomRow = isBottomRow
        self.bottomWidthConstraints = bottomWidthConstraints

        container.translatesAutoresizingMaskIntoConstraints = false
        left.axis = .horizontal
        left.spacing = 6
        left.distribution = isBottomRow ? .fill : .fillEqually
        left.translatesAutoresizingMaskIntoConstraints = false
        right.axis = .horizontal
        right.spacing = 6
        right.distribution = .fillEqually
        right.translatesAutoresizingMaskIntoConstraints = false
        gap.translatesAutoresizingMaskIntoConstraints = false
        gap.isUserInteractionEnabled = false
        gap.isAccessibilityElement = false

        container.addSubview(left)
        container.addSubview(gap)
        container.addSubview(right)

        gapWidth = gap.widthAnchor.constraint(equalToConstant: 0)
        leftWidth = left.widthAnchor.constraint(equalToConstant: 0)
        rightWidth = right.widthAnchor.constraint(equalToConstant: 0)
        leftWidth.isActive = false

        NSLayoutConstraint.activate([
            left.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            left.topAnchor.constraint(equalTo: container.topAnchor),
            left.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            gap.leadingAnchor.constraint(equalTo: left.trailingAnchor),
            gap.topAnchor.constraint(equalTo: container.topAnchor),
            gap.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            gapWidth,

            right.leadingAnchor.constraint(equalTo: gap.trailingAnchor),
            right.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            right.topAnchor.constraint(equalTo: container.topAnchor),
            right.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            rightWidth,
        ])

        setArranged(left, keys)
    }

    func placeAllKeysOnTheLeft() {
        setArranged(left, keys)
        setArranged(right, [])
        gapWidth.constant = 0
        leftWidth.isActive = false
        rightWidth.isActive = true
        left.distribution = isBottomRow ? .fill : .fillEqually
        for constraint in bottomWidthConstraints {
            constraint.isActive = true
        }
    }

    func place(leftKeys: [FlickKeyView], rightKeys: [FlickKeyView], leftWidth: CGFloat, gapWidth: CGFloat) {
        setArranged(left, leftKeys)
        setArranged(right, rightKeys)
        self.leftWidth.constant = leftWidth
        self.leftWidth.isActive = true
        self.gapWidth.constant = gapWidth
        rightWidth.isActive = false
        left.distribution = .fillEqually
        right.distribution = .fillEqually
        for constraint in bottomWidthConstraints {
            constraint.isActive = false
        }
    }

    private func setArranged(_ stack: UIStackView, _ keys: [FlickKeyView]) {
        let current = stack.arrangedSubviews.compactMap { $0 as? FlickKeyView }
        guard current != keys else { return }
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for key in keys {
            stack.addArrangedSubview(key)
        }
    }
}
