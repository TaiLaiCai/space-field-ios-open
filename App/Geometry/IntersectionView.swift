import SwiftUI

struct IntersectionView: View {
    @State private var demo = LineDemo()
    @FocusState private var focus: Int?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Form {
            Section {
                Label("独立演示 · 不计入住宅报告", systemImage: "pencil.and.ruler")
                    .font(.headline)
                    .foregroundStyle(Color.pine)
                Text("在同一平面任选原点，向东为 X 正向，向北为 Y 正向。用四个点定义两条无限延伸的直线。离开后清空。")
            } footer: {
                Text("统一用米，坐标限 ±10,000。负数用减号，小数用点。")
            }

            Section("直线 AB · 米") {
                coordinateRow("A", from: 0)
                coordinateRow("B", from: 2)
            }
            Section("直线 CD · 米") {
                coordinateRow("C", from: 4)
                coordinateRow("D", from: 6)
            }
            Section {
                TextField("可留空", text: $demo.radius)
                    .keyboardType(.numbersAndPunctuation)
                    .focused($focus, equals: 8)
                    .accessibilityLabel("每个点的最大位置误差，米，可留空")
            } header: {
                Text("每个点的最大位置误差 · 米")
            } footer: {
                Text("四点共用同一误差半径。留空时只计算所填坐标的交点，无法判断实际误差。")
            }

            Section("几何结果") {
                result
            }

            Section("来源与边界") {
                Text("线索来自人工查阅的《天纪 地脉道》Scribd 阅读器第 58 页。第三方版本真伪与版权未核。原文涉及户外地形，此处仅求平面交点，未做案山高度修正。")
                Text("不用于室内归卦、吉凶判断或物理测量。")
            }
        }
        .navigationTitle("两线交点")
        .navigationBarTitleDisplayMode(.inline)
        .autocorrectionDisabled()
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { focus = nil }
            }
        }
    }

    private func coordinateRow(_ name: String, from index: Int) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout())
        return layout {
            Text(name).bold()
            ForEach(0..<2, id: \.self) { component in
                let axis = component == 0 ? "X" : "Y"
                HStack {
                    Text(axis).foregroundStyle(.secondary)
                    TextField("米", text: $demo.coordinates[index + component])
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numbersAndPunctuation)
                        .focused($focus, equals: index + component)
                        .accessibilityLabel("\(name) 点，\(axis) 坐标，米")
                }
                .frame(minHeight: 44)
            }
        }
    }

    @ViewBuilder private var result: some View {
        switch demo.outcome {
        case .incomplete:
            Text("请补齐 A、B、C、D 的 X 和 Y 坐标。").foregroundStyle(.secondary)
        case .invalidCoordinate:
            Text("请检查坐标。只填 −10000 至 10000 之间的十进制数，无需写单位。")
        case .invalidError:
            Text("误差半径需在 0.000001 至 10000 米之间。未知可留空。")
        case .tooShort:
            Text("同一条线上的两点重合或太近，请选相距至少 0.01 米的两点。")
        case .parallel:
            Text("两线在计算容差内平行，没有可用交点。")
        case .coincident:
            Text("两线在计算容差内重合，无法确定唯一交点。")
        case .nearParallel:
            Text("两线近乎平行，夹角正弦绝对值不超过 0.01。微小偏差就可能改变结果，暂不显示交点。")
        case .uncertain:
            Text("考虑误差后，点位不足以稳定确定方向或交点。请复核精度，或选用相距更远的点。")
        case let .candidate(point, maxShift):
            Text("候选交点 · 米").font(.headline)
            Text("X ≈ \(number(point.x))\nY ≈ \(number(point.y))")
                .monospacedDigit()
                .textSelection(.enabled)
            if let maxShift {
                let roundedUp = (maxShift * 1_000_000).rounded(.up) / 1_000_000
                Text("按所填误差半径，交点偏移的保守上界约为 \(number(roundedUp)) 米。")
            } else {
                Text("未输入位置误差，交点的不确定范围未知。").foregroundStyle(.secondary)
            }
            LineDrawing(points: demo.points, crossing: point)
                .frame(height: 172)
                .accessibilityHidden(true)
            Text("实线 AB · 虚线 CD · 圆环为交点。交点可能在端点连线之外。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func number(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...6)))
    }
}

private struct LineDrawing: View {
    let points: [LineDemo.Point]
    let crossing: LineDemo.Point

    var body: some View {
        Canvas { context, size in
            guard points.count == 4, size.width > 24 else { return }
            let all = points + [crossing]
            let x = all.map(\.x)
            let y = all.map(\.y)
            guard let left = x.min(), let right = x.max(),
                  let bottom = y.min(), let top = y.max() else { return }
            let scale = min(Double(size.width - 24) / max(0.001, right - left),
                            Double(size.height - 24) / max(0.001, top - bottom))
            func map(_ p: LineDemo.Point) -> CGPoint {
                CGPoint(x: size.width / 2 + CGFloat((p.x - (left + right) / 2) * scale),
                        y: size.height / 2 - CGFloat((p.y - (top + bottom) / 2) * scale))
            }
            let center = map(crossing)
            for start in [0, 2] {
                let a = map(points[start]), b = map(points[start + 1])
                let angle = atan2(b.y - a.y, b.x - a.x)
                let length = hypot(size.width, size.height)
                let dx = length * cos(angle), dy = length * sin(angle)
                let path = Path { path in
                    path.move(to: CGPoint(x: center.x - dx, y: center.y - dy))
                    path.addLine(to: CGPoint(x: center.x + dx, y: center.y + dy))
                }
                let ink = start == 0 ? Color.pine : Color.primary
                let style = StrokeStyle(lineWidth: 2, dash: start == 0 ? [] : [6, 4])
                context.stroke(path, with: .color(ink), style: style)
                for p in [a, b] {
                    let dot = CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)
                    context.fill(Path(ellipseIn: dot), with: .color(ink))
                }
            }
            let ring = CGRect(x: center.x - 8, y: center.y - 8, width: 16, height: 16)
            context.stroke(Path(ellipseIn: ring), with: .color(.primary), lineWidth: 2)
        }
        .clipped()
    }
}
