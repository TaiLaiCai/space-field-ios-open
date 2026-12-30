import SwiftUI

struct HomeView: View {
    let id: UUID
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var editingHome = false
    @State private var editingSpot: Spot?
    @State private var deleting = false
    @State private var failure: String?

    var body: some View {
        Group {
            if let report = store.snapshot.report(for: id) {
                Page {
                    overview(report)
                    map(report)
                    spots(report)
                    Button(role: .destructive) { deleting = true } label: {
                        Text("删除住宅").frame(maxWidth: .infinity, minHeight: 48)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("delete-home")
                }
                .navigationTitle(report.home.isSample ? "示例 · " + report.home.name : report.home.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("编辑") { editingHome = true }
                            .accessibilityIdentifier("edit-home")
                    }
                }
                .sheet(isPresented: $editingHome) {
                    HomeEditor(home: report.home) { _ in }
                }
                .sheet(item: $editingSpot) { spot in SpotEditor(spot: spot) }
            } else {
                ContentUnavailableView("住宅已移除", systemImage: "house")
            }
        }
        .confirmationDialog("删除住宅、全部点位和改善清单？此操作无法撤销。",
                            isPresented: $deleting, titleVisibility: .visible) {
            Button("确认删除", role: .destructive) {
                do { try store.remove(homeID: id); dismiss() }
                catch { failure = error.localizedDescription }
            }
            Button("取消", role: .cancel) {}
        }
        .saveAlert($failure)
    }

    private func overview(_ report: Report) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 18))
        return Panel {
            layout {
                BearingDial(degrees: report.home.heading)
                VStack(alignment: .leading, spacing: 8) {
                    Text(Heading.summary(report.home.heading))
                        .font(.title2.bold()).accessibilityIdentifier("home-bearing")
                    Text(report.home.layout.isEmpty ? "户型未填" : report.home.layout)
                    Text(report.progressText).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if !report.spots.isEmpty {
                ProgressView(value: Double(report.answered), total: Double(report.questions.count))
                    .accessibilityLabel("走查进度")
                NavigationLink(value: Route.walk(id)) {
                    Label(report.firstUnanswered == nil ? "逐项复查" : "逐项走查",
                          systemImage: "figure.walk")
                }
                .buttonStyle(PrimaryStyle())
                .accessibilityIdentifier("start-walk")
            }
            NavigationLink(value: Route.report(id)) {
                HStack {
                    Label("查看报告与清单", systemImage: "checklist")
                    Spacer()
                    Image(systemName: "chevron.right").imageScale(.small)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("report")
        }
    }

    private func map(_ report: Report) -> some View {
        Panel {
            SectionTitle("九宫方位图", "square.grid.3x3")
            Text("固定北上东右，按住宅整体分格。点任意一格，在该处添加点位。")
                .font(.subheadline).foregroundStyle(.secondary)
            NineGrid(spots: report.spots, selected: nil) { sector in
                editingSpot = Spot(homeID: id, sector: sector)
            }
            if report.unplaced > 0 {
                Text("另有 \(report.unplaced) 处未定位，可在下方编辑。")
                    .font(.footnote)
            }
            Text("仅辅助定位，住宅朝向不会旋转此图。")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func spots(_ report: Report) -> some View {
        Panel {
            SectionTitle("点位 · \(report.spots.count)", "mappin.and.ellipse")
            Button {
                editingSpot = Spot(homeID: id)
            } label: {
                Label("添加门、窗或房间", systemImage: "plus")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("add-spot")
            if report.spots.isEmpty {
                Text("可以先记下名称，稍后再选位置和逐项走查。")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(report.spots) { spot in
                Divider()
                Button {
                    editingSpot = spot
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: spot.kind.symbol).foregroundStyle(Color.pine)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(spot.name).font(.headline)
                            Text("\(spot.kind.title) · \(Sector.title(spot.sector)) · 已查 \(spot.answered) / \(Issue.allCases.count)")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "pencil").foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("编辑点位或删除")
                .accessibilityIdentifier("edit-spot")
            }
        }
    }
}

struct WalkView: View {
    let id: UUID
    let showReport: () -> Void
    @EnvironmentObject private var store: Store
    @State private var current: Int?
    @State private var failure: String?
    @AccessibilityFocusState private var questionFocused: Bool

    var body: some View {
        Group {
            if let report = store.snapshot.report(for: id), !report.questions.isEmpty {
                let index = min(current ?? report.firstUnanswered ?? 0, report.questions.count - 1)
                let item = report.questions[index]
                ScrollViewReader { proxy in
                    Page {
                        if report.home.isSample { SampleNotice() }
                        Panel {
                            Text("\(report.home.name) · 第 \(index + 1) / \(report.questions.count) 项")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                            SectionTitle(item.spot.label, item.spot.kind.symbol)
                            Divider()
                            Label(item.issue.title, systemImage: item.issue.symbol)
                                .font(.headline).foregroundStyle(Color.pine)
                            Text(item.issue.question)
                                .font(.title2.bold())
                                .accessibilityFocused($questionFocused)
                                .accessibilityIdentifier("question")
                            AnswerChoices(value: item.answer) { answer in
                                do {
                                    // Pin before saving: firstUnanswered may change on this tap.
                                    current = index
                                    try store.answer(item.id, with: answer)
                                } catch { failure = error.localizedDescription }
                            }
                            Text("点选即保存。不确定或不适用可留为未查。选否或未查会移除对应的改善项。")
                                .font(.footnote).foregroundStyle(.secondary)
                            if !item.spot.note.isEmpty {
                                Text("备注 · \(item.spot.note)").font(.subheadline)
                            }
                        }
                        .id("walkTop")
                        Button {
                            if index + 1 == report.questions.count { showReport() }
                            else { current = index + 1 }
                        } label: {
                            Text(index + 1 == report.questions.count ? "完成本轮，查看报告" : "下一项")
                        }
                        .buttonStyle(PrimaryStyle())
                        .accessibilityIdentifier("next")
                        HStack {
                            Button { current = max(0, index - 1) } label: {
                                Text("上一项").frame(minHeight: 48).contentShape(Rectangle())
                            }
                            .disabled(index == 0)
                            .accessibilityIdentifier("previous")
                            Spacer()
                            Button(action: showReport) {
                                Text("先看报告").frame(minHeight: 48).contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("early-report")
                        }
                        .frame(minHeight: 48)
                        Text("\(report.progressText) · 仍有 \(report.questions.count - report.answered) 项未查")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .onChange(of: index) { _, _ in
                        proxy.scrollTo("walkTop", anchor: .top)
                        questionFocused = true
                    }
                }
            } else {
                ContentUnavailableView("请先添加点位", systemImage: "mappin")
            }
        }
        .navigationTitle(store.snapshot.homes.first(where: { $0.id == id })?.isSample == true ? "示例 · 逐项走查" : "逐项走查")
        .navigationBarTitleDisplayMode(.inline)
        .saveAlert($failure)
    }
}
