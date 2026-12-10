#!/usr/bin/env python3
"""WRIME / Core ML / Keyboard_app / 本体アプリのアーキテクチャ図を SVG にする。

使い方:
    python3 docs/render_architecture.py
    python3 docs/render_architecture.py -o docs/architecture.svg

標準ライブラリだけを使う。生成物は docs/architecture.svg。
図の文言は、このリポジトリの実装（export_coreml.py、
OnDeviceSentimentAnalyzer、LiveSentimentScorer、InputLogStore、
SentimentResourceInstaller）に合わせてある。
"""

from __future__ import annotations

import argparse
from pathlib import Path
from xml.sax.saxutils import escape

OUT_DEFAULT = Path(__file__).resolve().parent / "architecture.svg"

INK = "#1c1917"
MUTED = "#57534e"
LINE = "#44403c"
PAPER = "#f6f4ef"
CARD = "#fffcf7"

WRIME = ("#9a3412", "#fff7ed", "#fdba74")
COREML = ("#1e3a8a", "#eff6ff", "#93c5fd")
BUNDLE = ("#3f3f46", "#fafafa", "#d4d4d8")
KEYBOARD = ("#115e59", "#f0fdfa", "#5eead4")
APP = ("#5b21b6", "#f5f3ff", "#c4b5fd")
GROUP = ("#44403c", "#f5f5f4", "#d6d3d1")


def text(
    x: float,
    y: float,
    value: str,
    size: float = 13,
    weight: int = 400,
    fill: str = INK,
    anchor: str = "start",
) -> str:
    return (
        f'<text x="{x:.1f}" y="{y:.1f}" font-size="{size}" font-weight="{weight}" '
        f'fill="{fill}" text-anchor="{anchor}">{escape(value)}</text>'
    )


def lines(
    x: float,
    y: float,
    values: list[str],
    size: float = 13,
    gap: float = 18,
    fill: str = INK,
    weight: int = 400,
) -> str:
    return "\n".join(
        text(x, y + index * gap, value, size=size, weight=weight, fill=fill)
        for index, value in enumerate(values)
    )


def rect(x: float, y: float, w: float, h: float, fill: str, stroke: str, radius: float = 12) -> str:
    return (
        f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{radius}" '
        f'fill="{fill}" stroke="{stroke}" stroke-width="1.25"/>'
    )


def arrow(points: list[tuple[float, float]], color: str = LINE) -> str:
    start, *rest = points
    path = f"M {start[0]:.1f} {start[1]:.1f} " + " ".join(
        f"L {x:.1f} {y:.1f}" for x, y in rest
    )
    return (
        f'<path d="{path}" fill="none" stroke="{color}" stroke-width="1.5" '
        f'marker-end="url(#arrow)"/>'
    )


def label_width(value: str, size: float) -> float:
    width = 0.0
    for char in value:
        width += size if ord(char) > 255 else size * 0.56
    return width


def pill(x: float, y: float, label: str, fill: str = "#fff") -> str:
    width = label_width(label, 11) + 18
    return "\n".join(
        [
            rect(x - width / 2, y - 11, width, 22, fill, "#e7e5e4", radius=11),
            text(x, y + 4, label, size=11, weight=500, fill=MUTED, anchor="middle"),
        ]
    )


def cell(
    x: float,
    y: float,
    w: float,
    h: float,
    kicker: str,
    title: str,
    body: list[str],
    colors: tuple[str, str, str],
) -> str:
    ink, fill, stroke = colors
    return "\n".join(
        [
            rect(x, y, w, h, fill, stroke, radius=10),
            text(x + 16, y + 22, kicker, size=11, weight=500, fill=ink),
            text(x + 16, y + 44, title, size=14, weight=500),
            lines(x + 16, y + 66, body, size=12, gap=16, fill=MUTED),
        ]
    )


def card(
    x: float,
    y: float,
    w: float,
    h: float,
    kicker: str,
    title: str,
    body: list[str],
    colors: tuple[str, str, str],
) -> str:
    ink, fill, stroke = colors
    return "\n".join(
        [
            rect(x, y, w, h, fill, stroke),
            rect(x + 1, y + 14, 5, h - 28, ink, ink, radius=2),
            text(x + 20, y + 24, kicker, size=11, weight=500, fill=ink),
            text(x + 20, y + 46, title, size=16, weight=500, fill=INK),
            lines(x + 20, y + 72, body, fill=MUTED),
        ]
    )


def panel(
    x: float,
    y: float,
    w: float,
    h: float,
    kicker: str,
    title: str,
    subtitle: str,
    sections: list[tuple[str, list[str]]],
    colors: tuple[str, str, str],
) -> str:
    ink, fill, stroke = colors
    parts = [
        rect(x, y, w, h, CARD, stroke),
        rect(x, y, w, 64, fill, stroke, radius=12),
        rect(x, y + 40, w, 24, fill, fill, radius=0),
        text(x + 20, y + 26, kicker, size=11, weight=500, fill=ink),
        text(x + 20, y + 48, title, size=16, weight=500),
        text(x + w - 20, y + 48, subtitle, size=12, fill=MUTED, anchor="end"),
    ]
    cursor = y + 88
    for heading, body in sections:
        parts.append(text(x + 20, cursor, heading, size=13, weight=500, fill=ink))
        cursor += 20
        parts.append(lines(x + 20, cursor, body, fill=INK))
        cursor += 18 * len(body) + 16
    return "\n".join(parts)


def render() -> str:
    width, height = 1280, 980
    parts = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}" role="img">',
        "<title>WRIME、Core ML、Keyboard_app、本体アプリのアーキテクチャ</title>",
        f'<rect width="{width}" height="{height}" fill="{PAPER}"/>',
        "<defs>",
        '<marker id="arrow" viewBox="0 0 10 10" refX="8.5" refY="5" markerWidth="7" markerHeight="7" orient="auto">',
        f'<path d="M 0 1.2 L 9 5 L 0 8.8 Z" fill="{LINE}"/>',
        "</marker>",
        '<style>text { font-family: "Hiragino Sans", "Hiragino Kaku Gothic ProN", sans-serif; }</style>',
        "</defs>",
        text(40, 42, "WRIME と Core ML の配置", size=22, weight=500),
        text(
            40,
            68,
            "キーボード拡張は語彙で色を変え、本体アプリが同じ文を Core ML で確定する。",
            size=13,
            fill=MUTED,
        ),
        text(40, 108, "1    開発機で1回だけ変換する", size=13, weight=500),
        card(
            40,
            124,
            370,
            168,
            "WRIME",
            "学習済みモデル",
            [
                "neuralnaut/deberta-wrime-sentiment",
                "DeBERTa の系列分類",
                "出力は極性の logit 1個",
                "学習ラベルは -2 〜 +2",
            ],
            WRIME,
        ),
        arrow([(410, 208), (448, 208)]),
        card(
            448,
            124,
            384,
            168,
            "CORE ML",
            "export_coreml.py",
            [
                "DeBERTa を Core ML 向けにパッチ",
                "TorchScript を coremltools で変換",
                "mlprogram / iOS 16 / FLOAT32",
                "入力は input_ids と attention_mask",
                "形状は 1×128 の int32",
            ],
            COREML,
        ),
        arrow([(832, 208), (870, 208)]),
        card(
            870,
            124,
            370,
            168,
            "バンドル資源",
            "Shared/Sentiment/Resources",
            [
                "WRIMESentiment.mlpackage",
                "tokenizer/ と wrime_meta.json",
                "本体アプリのバンドルにだけ入れる",
                "拡張ターゲットからは除外する",
            ],
            BUNDLE,
        ),
        rect(40, 316, 1200, 40, "#fff", "#e7e5e4", radius=8),
        text(
            56,
            341,
            "Shared/ の Swift は本体と Keyboard_app の両方に入る。モデルと tokenizer だけ拡張から外す（約 647MB）。",
            size=13,
            fill=MUTED,
        ),
        text(40, 388, "2    端末上では役割を分ける", size=13, weight=500),
        panel(
            40,
            404,
            580,
            300,
            "KEYBOARD_APP",
            "キーボード拡張",
            "com.kiyono.sb-26sp-app.Keyboard-app",
            [
                (
                    "入力",
                    ["KeyboardViewController がフリックとかなを確定する。"],
                ),
                (
                    "即時推定（WRIME ではない）",
                    [
                        "LiveSentimentScorer が語彙で -2〜+2 を出す。",
                        "±0.1 を境に、キーボードの背面色を変える。",
                    ],
                ),
                (
                    "決定キー",
                    [
                        "InputLogStore が文を先に保存する。",
                        "スコアは sentimentIsLive = true の暫定値。",
                        "ここで Core ML は呼ばない。",
                    ],
                ),
            ],
            KEYBOARD,
        ),
        panel(
            660,
            404,
            580,
            300,
            "APP",
            "本体アプリ",
            "com.kiyono.sb-26sp-app",
            [
                (
                    "配置",
                    [
                        "起動時に SentimentResourceInstaller が動く。",
                        "mlpackage と tokenizer を App Group へコピーする。",
                    ],
                ),
                (
                    "再読込",
                    [
                        "ContentView は前面に戻ると SwiftData を開き直す。",
                    ],
                ),
                (
                    "本分析（Core ML）",
                    [
                        "OnDeviceSentimentAnalyzer が WRIME を推論する。",
                        "CPU + Neural Engine。使えないときは CPU。",
                        "logit × 2 を -2〜+2 にし、暫定スコアを上書きする。",
                    ],
                ),
            ],
            APP,
        ),
        arrow([(260, 704), (260, 764)]),
        pill(260, 732, "暫定保存", PAPER),
        arrow([(1030, 704), (1030, 764)]),
        pill(1030, 732, "モデルをコピー", PAPER),
        text(40, 748, "3    App Group で受け渡す", size=13, weight=500),
        rect(40, 764, 1200, 184, CARD, GROUP[2]),
        text(60, 790, "group.com.kiyono.sb-26sp-app", size=15, weight=500),
        text(
            60,
            810,
            "拡張と本体が同じコンテナを読む。フルアクセスがオフだと拡張は書けない。",
            size=12,
            fill=MUTED,
        ),
        cell(
            60,
            828,
            400,
            100,
            "ログ",
            "InputLogs.store",
            ["SentenceInputLog と KeyInputLog", "拡張が書き、本体が WRIME で上書きする"],
            KEYBOARD,
        ),
        cell(
            476,
            828,
            348,
            100,
            "設定",
            "UserDefaults",
            ["liveSentimentBackdropEnabled", "inputLogLastWriteAt"],
            APP,
        ),
        cell(
            840,
            828,
            380,
            100,
            "モデル",
            "SentimentResources/",
            ["WRIMESentiment.mlpackage と tokenizer", "本体がコピーし、本体が推論する"],
            WRIME,
        ),
        "</svg>",
    ]
    return "\n".join(parts) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(description="アーキテクチャ図の SVG を書く")
    parser.add_argument("-o", "--output", type=Path, default=OUT_DEFAULT)
    args = parser.parse_args()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(render(), encoding="utf-8")
    print(args.output)


if __name__ == "__main__":
    main()
