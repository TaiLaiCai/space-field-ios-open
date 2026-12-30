import SwiftUI

struct HomeEditor: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Home
    @State private var headingText: String
    @State private var failure: String?
    private let isNew: Bool
    private let saved: (UUID) -> Void

    init(home: Home?, saved: @escaping (UUID) -> Void) {
        _draft = State(initialValue: home ?? Home())
        _headingText = State(initialValue: Heading.text(home?.heading))
        isNew = home == nil
        self.saved = saved
    }

    private var validHeading: Bool {
        do { _ = try Heading.parse(headingText); return true }
        catch { return false }
    }

    var body: some View {
        NavigationStack {
            Form {
                if draft.isSample { SampleNotice() }
                Section("住宅资料") {
                    TextField("名称（必填）", text: $draft.name)
                        .accessibilityIdentifier("home-name")
                    TextField("户型，例如两室一厅（选填）", text: $draft.layout, axis: .vertical)
                        .accessibilityIdentifier("layout")
                }
                Section {
                    HStack {
                        TextField("朝向度数（选填）", text: $headingText)
                            .keyboardType(.decimalPad)
                            .accessibilityIdentifier("heading")
                        Text("°").foregroundStyle(.secondary)
                    }
                    if validHeading {
                        let degrees = try? Heading.parse(headingText)
                        HStack {
                            BearingDial(degrees: degrees)
                            Text(Heading.summary(degrees)).font(.headline)
                                .accessibilityIdentifier("heading-preview")
                        }
                    } else {
                        Label("请输入 0 到 360 之间的度数，最多六位小数，或清空。", systemImage: "exclamationmark.circle")
                            .foregroundStyle(.red)
                    }
                } header: {
                    Text("手动朝向")
                } footer: {
                    Text("以你选定的住宅正面朝外为准。正北 0°，顺时针向东 90°、南 180°、西 270°。360° 也表示北。这里不会调用手机罗盘。")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(isNew ? "新建住宅" : "编辑住宅")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save)
                        .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !validHeading)
                        .accessibilityIdentifier("save-home")
                }
            }
            .saveAlert($failure)
        }
        .interactiveDismissDisabled()
    }

    private func save() {
        do {
            draft.heading = try Heading.parse(headingText)
            try store.save(draft)
            saved(draft.id)
            dismiss()
        } catch { failure = error.localizedDescription }
    }
}

struct SpotEditor: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Spot
    @State private var failure: String?
    @State private var deleting = false

    init(spot: Spot) {
        _draft = State(initialValue: spot)
    }

    private var isNew: Bool { !store.snapshot.spots.contains { $0.id == draft.id } }

    var body: some View {
        NavigationStack {
            Form {
                if store.snapshot.homes.first(where: { $0.id == draft.homeID })?.isSample == true {
                    SampleNotice()
                }
                Section("点位资料") {
                    Picker("类型", selection: $draft.kind) {
                        ForEach(SpotKind.allCases, id: \.self) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("kind")
                    TextField("名称，如客厅南窗（必填）", text: $draft.name)
                        .accessibilityIdentifier("spot-name")
                }
                Section {
                    NineGrid(spots: [], selected: draft.sector, choosingPosition: true) { draft.sector = $0 }
                        .padding(.vertical, 6)
                    Button("清空位置") { draft.sector = nil }
                        .disabled(draft.sector == nil)
                } header: {
                    Text("点位位置 · \(Sector.title(draft.sector))")
                } footer: {
                    Text("上北下南，左西右东。把整个住宅平面分成九格，点选该处中心所在格。拿不准可以留空。")
                }
                Section {
                    TextField("写下时间、天气或具体情况（选填）", text: $draft.note, axis: .vertical)
                        .lineLimit(2...6)
                        .accessibilityIdentifier("note")
                } header: {
                    Text("现场备注")
                }
                Section {
                    ForEach(Issue.allCases, id: \.self) { issue in
                        VStack(alignment: .leading, spacing: 10) {
                            Label(issue.title, systemImage: issue.symbol).font(.headline)
                            Text(issue.question)
                            AnswerChoices(value: draft[issue]) { draft[issue] = $0 }
                        }
                        .padding(.vertical, 6)
                    }
                } header: {
                    Text("观察 · 也可保存后逐项走查")
                } footer: {
                    Text("没有把握或不适用请保留未查。改为否或未查会移除对应的改善项和勾选记录。")
                }
                if !isNew {
                    Section {
                        Button("删除点位", role: .destructive) { deleting = true }
                            .accessibilityIdentifier("delete-spot")
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(isNew ? "添加点位" : "编辑点位")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { commit(delete: false) }
                        .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("save-spot")
                }
            }
            .confirmationDialog("删除这个点位及其观察和清单？", isPresented: $deleting, titleVisibility: .visible) {
                Button("确认删除", role: .destructive) { commit(delete: true) }
                Button("取消", role: .cancel) {}
            }
            .saveAlert($failure)
        }
        .interactiveDismissDisabled()
    }

    private func commit(delete: Bool) {
        do {
            if delete { try store.remove(spotID: draft.id) }
            else { try store.save(draft) }
            dismiss()
        } catch { failure = error.localizedDescription }
    }
}
