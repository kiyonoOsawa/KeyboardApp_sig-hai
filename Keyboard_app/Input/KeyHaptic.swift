//
//  KeyHaptic.swift
//  sb_26sp_app
//

import UIKit

enum KeyHaptic {
    /// 軽い衝撃のやや強め。連続打鍵でも重い振動にはしない
    private static let lightIntensity: CGFloat = 0.75
    private static weak var attachedView: UIView?
    private static var lightGenerator: UIImpactFeedbackGenerator?
    private static var unpleasantGenerator: UINotificationFeedbackGenerator?
    /// 直近の判定。ネガティブのあいだだけ不快な振動にする
    private static var polarity: SentimentPolarity = .neutral

    static func noteSentiment(_ result: SentimentResult?) {
        polarity = result?.polarity ?? .neutral
    }

    /// 指が触れた時点で準備し、離した瞬間に遅れず鳴らす
    static func prepare(in view: UIView) {
        let pair = generators(for: view)
        pair.light.prepare()
        pair.unpleasant.prepare()
    }

    /// 一文字が入ったときだけ鳴らす。キーボード拡張では、表示中の view に結んだものでないと鳴らない
    static func playForCharacter(in view: UIView) {
        let pair = generators(for: view)
        if NegativeHapticSetting.isEnabled, polarity == .negative {
            playUnpleasant(pair.unpleasant)
        } else {
            pair.light.impactOccurred(intensity: lightIntensity)
            pair.light.prepare()
        }
    }

    /// ネガティブ判定のあいだ、削除でも一文字と同じ不快な振動を鳴らす
    static func playForDelete(in view: UIView) {
        guard NegativeHapticSetting.isEnabled, polarity == .negative else { return }
        playUnpleasant(generators(for: view).unpleasant)
    }

    private static func playUnpleasant(_ generator: UINotificationFeedbackGenerator) {
        generator.notificationOccurred(.error)
        generator.prepare()
    }

    private static func generators(for view: UIView) -> (light: UIImpactFeedbackGenerator, unpleasant: UINotificationFeedbackGenerator) {
        if let lightGenerator, let unpleasantGenerator, attachedView === view {
            return (lightGenerator, unpleasantGenerator)
        }
        let light = UIImpactFeedbackGenerator(style: .light, view: view)
        let unpleasant = UINotificationFeedbackGenerator(view: view)
        lightGenerator = light
        unpleasantGenerator = unpleasant
        attachedView = view
        return (light, unpleasant)
    }
}
