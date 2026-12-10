//
//  ContentView.swift
//  sb_26sp_app
//
//  Created by 大澤清乃 on 2026/06/11.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    /// キーボード拡張が App Group に書いた内容を拾うため、前面に戻るたびに開き直す
    @State private var container: ModelContainer = SharedModelContainer.shared
    @State private var lastSeenWriteAt: TimeInterval = 0

    var body: some View {
        FoldColumn {
            LogListView()
        }
        .modelContainer(container)
        .task {
            InputLogStore.shared.configure()
            lastSeenWriteAt = InputLogStore.lastWriteAt
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            reloadSharedStoreIfNeeded(force: true)
        }
    }

    private func reloadSharedStoreIfNeeded(force: Bool) {
        let written = InputLogStore.lastWriteAt
        guard force || written != lastSeenWriteAt else { return }
        lastSeenWriteAt = written
        do {
            container = try SharedModelContainer.makeContainer()
            print("[SentenceLog] 本体が共有ストアを再読み込みしました")
        } catch {
            print("[SentenceLog] 共有ストアの再読み込み失敗: \(error.localizedDescription)")
        }
    }
}

private struct LogListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SentenceInputLog.timestamp, order: .reverse) private var sentenceLogs: [SentenceInputLog]
    @Query(sort: \KeyInputLog.timestamp, order: .reverse) private var keyLogs: [KeyInputLog]

    @State private var showKeyLogs = false
    @State private var isAnalyzingPending = false
    @State private var analyzerReady = false
    @State private var analyzerMessage = "モデル確認中…"
    @AppStorage(LiveBackdropSetting.key, store: UserDefaults(suiteName: AppGroup.identifier))
    private var liveBackdropEnabled = true
    @AppStorage(CandidateSentimentSetting.key, store: UserDefaults(suiteName: AppGroup.identifier))
    private var candidateSentimentEnabled = true
    @AppStorage(NegativeHapticSetting.key, store: UserDefaults(suiteName: AppGroup.identifier))
    private var negativeHapticEnabled = true

    var body: some View {
        NavigationStack {
            Group {
                if sentenceLogs.isEmpty && keyLogs.isEmpty {
                    List {
                        displaySettings
                        ContentUnavailableView(
                            "ログがありません",
                            systemImage: "keyboard",
                            description: Text("キーボードで入力し「決定」を押すと一文が保存されます。フルアクセスが OFF だと保存できません。")
                        )
                    }
                } else {
                    List {
                        displaySettings
                        Section {
                            Label(
                                analyzerReady ? "端末内モデル: 利用可能" : analyzerMessage,
                                systemImage: analyzerReady ? "checkmark.circle.fill" : "exclamationmark.triangle"
                            )
                            .font(.caption)
                            .foregroundColor(analyzerReady ? .secondary : .orange)

                            Button {
                                Task { await analyzePendingSentences() }
                            } label: {
                                if isAnalyzingPending {
                                    ProgressView()
                                } else {
                                    Text("未分析の一文を端末内で分析")
                                }
                            }
                            .disabled(isAnalyzingPending || !analyzerReady)
                        } header: {
                            Text("感情分析（オンデバイス）")
                        } footer: {
                            Text("決定キーで一文が保存されます。入力中の推定は、上のスイッチに応じて背景色か候補欄に出ます。ログの本分析はアプリ起動時です。")
                        }

                        if !sentenceLogs.isEmpty {
                            Section("一文ログ（感情極性）") {
                                ForEach(sentenceLogs, id: \.id) { log in
                                    SentenceLogRowView(log: log)
                                }
                                .onDelete { offsets in
                                    deleteSentenceLogs(at: offsets)
                                }
                            }
                        }

                        if showKeyLogs, !keyLogs.isEmpty {
                            Section("キーごとのログ") {
                                ForEach(keyLogs, id: \.id) { log in
                                    KeyLogRowView(log: log)
                                }
                                .onDelete { offsets in
                                    deleteKeyLogs(at: offsets)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("入力ログ")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !keyLogs.isEmpty {
                        Button(showKeyLogs ? "キー詳細を隠す" : "キー詳細を表示") {
                            showKeyLogs.toggle()
                        }
                    }
                }
                if !sentenceLogs.isEmpty || !keyLogs.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("全削除", role: .destructive) {
                            deleteAllLogs()
                        }
                    }
                }
            }
            .task {
                InputLogStore.shared.configure()
                await refreshAnalyzerStatus()
                await analyzePendingSentences()
            }
        }
    }

    private var displaySettings: some View {
        Section {
            Toggle("入力中に背景色を変える", isOn: $liveBackdropEnabled)
            Toggle("候補欄に感情を表示する", isOn: $candidateSentimentEnabled)
            Toggle("ネガティブなあいだ振動を不快にする", isOn: $negativeHapticEnabled)
        } footer: {
            Text("背景色はキーボード全体の色です。候補欄のスイッチは、漢字候補の右端に今の感情を出します。この表示は背景色を変えません。ネガティブと判定されたあとは、中立かポジティブになるまで、一文字ごとと削除の振動が不快になります。それぞれ別に切り替えられます。")
        }
    }

    private func refreshAnalyzerStatus() async {
        let ready = await OnDeviceSentimentAnalyzer.shared.isReady
        analyzerReady = ready
        analyzerMessage = await OnDeviceSentimentAnalyzer.shared.diagnosticMessage
    }

    private func analyzePendingSentences() async {
        guard await OnDeviceSentimentAnalyzer.shared.isReady else {
            await refreshAnalyzerStatus()
            return
        }
        isAnalyzingPending = true
        defer { isAnalyzingPending = false }

        let pending = sentenceLogs.filter { $0.sentimentScore == nil || $0.sentimentIsLive == true }
        for log in pending {
            do {
                let result = try await OnDeviceSentimentAnalyzer.shared.analyze(text: log.text)
                log.sentimentScore = result.score
                log.sentimentLabel = result.label
                log.sentimentIsLive = false
                print(result.consoleDescription)
            } catch {
                print("[SentimentLog] 分析失敗: \(error.localizedDescription)")
            }
        }
        try? modelContext.save()
    }

    private func deleteSentenceLogs(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(sentenceLogs[index])
        }
    }

    private func deleteKeyLogs(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(keyLogs[index])
        }
    }

    private func deleteAllLogs() {
        for log in sentenceLogs {
            modelContext.delete(log)
        }
        for log in keyLogs {
            modelContext.delete(log)
        }
    }
}

private struct SentenceLogRowView: View {
    let log: SentenceInputLog

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(log.text)
                .font(.body)

            if let score = log.sentimentScore, let label = log.sentimentLabel {
                SentimentBarView(score: score, label: label)
                if log.sentimentIsLive == true {
                    Text("キーボード上の推定")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            } else {
                Text("感情極性: 未分析")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Text("開始: \(log.startedAt, style: .time)")
                Spacer()
                Text("確定: \(log.timestamp, style: .time)")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

private struct SentimentBarView: View {
    let score: Double
    let label: String

    private var normalized: CGFloat {
        CGFloat((score + 2) / 4)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("感情極性: \(String(format: "%+.2f", score)) (\(label))")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(scoreColor)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.secondary.opacity(0.15))
                        .frame(height: 8)

                    Rectangle()
                        .fill(Color.secondary.opacity(0.4))
                        .frame(width: 1, height: 14)
                        .offset(x: geo.size.width * 0.5 - 0.5)

                    Circle()
                        .fill(scoreColor)
                        .frame(width: 12, height: 12)
                        .offset(x: max(0, min(geo.size.width - 12, geo.size.width * normalized - 6)))
                }
            }
            .frame(height: 14)

            HStack {
                Text("-2")
                Spacer()
                Text("0")
                Spacer()
                Text("+2")
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
        }
    }

    private var scoreColor: Color {
        if score <= -0.5 { return .blue }
        if score >= 0.5 { return .orange }
        return .secondary
    }
}

private struct KeyLogRowView: View {
    let log: KeyInputLog

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(log.keyLabel)
                    .font(.headline)
                Text(directionLabel)
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.15))
                    .clipShape(Capsule())
                Spacer()
                Text(log.timestamp, style: .time)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 4) {
                Text("出力:")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(outputLabel)
                    .font(.subheadline.monospaced())
            }

            Text("操作: \(actionLabel)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var directionLabel: String {
        switch log.flickDirection {
        case "center": return "タップ"
        case "up": return "↑"
        case "down": return "↓"
        case "left": return "←"
        case "right": return "→"
        default: return log.flickDirection
        }
    }

    private var outputLabel: String {
        if log.outputText.isEmpty {
            switch log.actionType {
            case "delete": return "（削除）"
            case "nextKeyboard": return "（キーボード切替）"
            case "return": return "（改行）"
            default: return "（なし）"
            }
        }
        if log.outputText == " " { return "（空白）" }
        if log.outputText == "\n" { return "（改行）" }
        return log.outputText
    }

    private var actionLabel: String {
        switch log.actionType {
        case "character": return "文字入力"
        case "delete": return "削除"
        case "space": return "空白"
        case "return": return "決定"
        case "nextKeyboard": return "キーボード切替"
        case "voicing": return "濁点・破裂音・小文字"
        default: return log.actionType
        }
    }
}

/// iOS 27.1 の division（ヒンジ）が有効なとき、一覧を折り目の広い側に収める。
/// 折り目が無い端末では幅も高さも制限しない。
private struct FoldColumn<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @State private var placement = FoldPlacement()

    var body: some View {
        content()
            .frame(
                maxWidth: placement.limitsWidth ? placement.length : .infinity,
                maxHeight: placement.limitsHeight ? placement.length : .infinity,
                alignment: .top
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: placement.alignment)
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: FoldPreferenceKey.self, value: FoldPlacement(in: proxy))
                }
            }
            .onPreferenceChange(FoldPreferenceKey.self) { placement = $0 }
    }
}

private struct FoldPlacement: Equatable {
    enum Edge: Equatable {
        case none, leading, trailing, top, bottom
    }

    var edge: Edge = .none
    /// 折り目の広い側の幅、または高さ
    var length: CGFloat = 0

    var limitsWidth: Bool { edge == .leading || edge == .trailing }
    var limitsHeight: Bool { edge == .top || edge == .bottom }

    var alignment: Alignment {
        switch edge {
        case .none: return .center
        case .leading: return .leading
        case .trailing: return .trailing
        case .top: return .top
        case .bottom: return .bottom
        }
    }

    init() {}

    init(in proxy: GeometryProxy) {
        let size = proxy.size
        guard #available(iOS 27.1, *), size.width > 1, size.height > 1 else { return }
        let regions = proxy.reservedRegions(kind: .division).map(\.frame)
        if let fold = regions.first(where: { $0.width < $0.height }) {
            let left = max(0, fold.minX)
            let right = max(0, size.width - fold.maxX)
            if right > left {
                edge = .trailing
                length = right
            } else {
                edge = .leading
                length = left
            }
            return
        }
        if let fold = regions.first(where: { $0.height <= $0.width }) {
            let above = max(0, fold.minY)
            let below = max(0, size.height - fold.maxY)
            if below > above {
                edge = .bottom
                length = below
            } else {
                edge = .top
                length = above
            }
        }
    }
}

private struct FoldPreferenceKey: PreferenceKey {
    static var defaultValue: FoldPlacement { FoldPlacement() }
    static func reduce(value: inout FoldPlacement, nextValue: () -> FoldPlacement) {
        value = nextValue()
    }
}

#Preview {
    ContentView()
}
