import SwiftUI

struct ReportView: View {
    let id: UUID
    @EnvironmentObject private var store: Store
    @State private var editing: Spot?
    @State private var failure: String?

    var body: some View {
        Group {
            if let report = store.snapshot.report(for: id) {
                Page {
                    if report.home.isSample { SampleNotice() }
                    summary(report)
                    checklist(report)
                    geometry(report)
                    observations(report)
                    tradition
                }
            } else {
                ContentUnavailableView("住宅已移除", systemImage: "house")
            }
        }
        .navigationTitle(store.snapshot.homes.first(where: { $0.id == id })?.isSample == true ? "示例 · 走查报告" : "走查报告")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { spot in SpotEditor(spot: spot) }
        .saveAlert($failure)
    }

    private func summary(_ report: Report) -> some View {
        Panel {
            Text(report.home.name).font(.title2.bold())
            Text("\(report.spots.count) 处  ·  \(report.progressText)")
                .font(.headline.monospacedDigit())
            if report.spots.isEmpty {
                Text("还没有点位。请返回住宅，先添加门、窗或房间。")
            } else if report.firstUnanswered != nil {
                Text("还有 \(report.questions.count - report.answered) 项未查。没有回答的项目不会视为正常。")
                    .accessibilityIdentifier("missing-answers")
            }
            Text("报告随本机记录更新，只展示当前内容。")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func checklist(_ report: Report) -> some View {
        Panel {
            SectionTitle("生活建议 · 改善清单", "checklist")
            if report.actions.isEmpty {
                Text("暂无可生成的改善项。只有明确回答「是」的观察才会生成建议。")
                    .accessibilityIdentifier("no-actions")
            } else {
                Text("待办 \(report.pending) 项 · 已完成 \(report.completed.count) 项")
                    .font(.subheadline.bold())
                    .accessibilityIdentifier("action-count")
                Text("点按勾选或撤销。完成后可在下方复查，更新原观察。")
                    .font(.footnote).foregroundStyle(.secondary)
                ForEach(report.actions) { action in
                    Divider()
                    actionButton(action, done: report.completed.contains(action.id))
                }
            }
        }
    }

    private func actionButton(_ action: Question, done: Bool) -> some View {
        Button {
            do { try store.toggle(action.id) }
            catch { failure = error.localizedDescription }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundStyle(Color.pine)
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(action.spot.label) · \(action.issue.title)").font(.headline)
                    Text("依据 · \(action.issue.observation)")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text(action.issue.advice).fixedSize(horizontal: false, vertical: true)
                    Text(done ? "已完成" : "待办")
                        .font(.footnote.bold()).foregroundStyle(Color.pine)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(done ? "点按撤销完成" : "点按标为完成")
        .accessibilityIdentifier("action-\(action.issue.rawValue)")
    }

    private func geometry(_ report: Report) -> some View {
        Panel {
            SectionTitle("可计算几何", "location.north")
            if let heading = report.home.heading {
                Text("手填 \(Heading.text(heading))° → \(Compass.direction(heading) ?? "无法划分")")
                    .font(.title3.bold())
                    .accessibilityIdentifier("report-bearing")
                Text("正北为 0°，顺时针每 45° 一向。边界归顺时针下一向，例如 22.5° 归东北。")
            } else {
                Text("未填写朝向，无法划分八向。")
            }
            Text("九宫图固定北上，\(report.spots.count - report.unplaced) 处已手动定位，\(report.unplaced) 处未定位。")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func observations(_ report: Report) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(report.home.isSample ? "示例观察 · 虚构" : "用户观察 · 手动填写", "pencil")
            Panel {
                Text("户型 · \(report.home.layout.isEmpty ? "未填" : report.home.layout)")
                Text("正面朝向 · \(report.home.heading == nil ? "未填" : Heading.text(report.home.heading) + "°")")
            }
            ForEach(report.spots) { spot in
                Panel {
                    Label("\(spot.kind.title) · \(spot.label)", systemImage: spot.kind.symbol)
                        .font(.headline)
                    if !spot.note.isEmpty { Text(spot.note).foregroundStyle(.secondary) }
                    ForEach(Issue.allCases, id: \.self) { issue in
                        let question = Question(spot: spot, issue: issue)
                        Divider()
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(issue.title) · \(question.answerText)").font(.subheadline.bold())
                            Text(issue.question).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Button {
                        editing = spot
                    } label: {
                        Label("复查与修改", systemImage: "pencil")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("review-spot")
                }
            }
        }
    }

    private var tradition: some View {
        Panel {
            SectionTitle("传统解释 · 未启用", "book.closed")
            Text("现有资料不足以核实室内归卦。朝向和九宫仅用于几何定位，不推断吉凶，也不检测物理能量。")
            NavigationLink(value: Route.research) {
                Label("查阅依据与局限", systemImage: "books.vertical")
                    .frame(minHeight: 44)
            }
        }
    }
}
