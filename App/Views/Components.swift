import SwiftUI

extension Color {
    static let pine = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.44, green: 0.86, blue: 0.75, alpha: 1)
            : UIColor(red: 0.04, green: 0.37, blue: 0.33, alpha: 1)
    })
    static let paper = Color(uiColor: .systemGroupedBackground)
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
}

struct Page<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20, content: content)
                .frame(maxWidth: 620, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
        }
        .background(Color.paper)
    }
}

struct Panel<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct PrimaryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(Color(uiColor: .systemBackground))
            .background(Color.pine, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(configuration.isPressed ? 0.76 : 1)
    }
}

struct SectionTitle: View {
    let text: String
    let symbol: String

    init(_ text: String, _ symbol: String) {
        self.text = text
        self.symbol = symbol
    }

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.headline)
            .foregroundStyle(Color.pine)
            .accessibilityAddTraits(.isHeader)
    }
}

struct SampleNotice: View {
    var body: some View {
        Label("示例住宅 · 全部为虚构记录，修改后仍标为示例。", systemImage: "square.on.square")
            .font(.subheadline.weight(.medium))
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
    }
}

extension View {
    func saveAlert(_ message: Binding<String?>) -> some View {
        alert("未能保存", isPresented: Binding(
            get: { message.wrappedValue != nil },
            set: { if !$0 { message.wrappedValue = nil } }
        )) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}

/// A fixed north dial. Only the solid triangular needle rotates, and only with a user entry.
struct BearingDial: View {
    let degrees: Double?

    var body: some View {
        ZStack {
            Circle().fill(Color.pine.opacity(0.07))
            ForEach(0..<24, id: \.self) { i in
                Capsule()
                    .fill(Color.pine.opacity(i.isMultiple(of: 3) ? 0.85 : 0.3))
                    .frame(width: 1.5, height: i.isMultiple(of: 3) ? 6 : 3)
                    .offset(y: -37)
                    .rotationEffect(.degrees(Double(i) * 15))
            }
            if let degrees {
                Needle()
                    .fill(Color.pine)
                    .frame(width: 17, height: 57)
                    .rotationEffect(.degrees(degrees))
            } else {
                Image(systemName: "house").font(.title2).foregroundStyle(Color.pine)
            }
            Text("北").font(.caption2.bold()).foregroundStyle(Color.pine).offset(y: -51)
        }
        .frame(width: 86, height: 86)
        .padding(.top, 16)
        .accessibilityHidden(true)
    }

    private struct Needle: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY * 0.74))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }
}

struct NineGrid: View {
    let spots: [Spot]
    let selected: Int?
    var choosingPosition = false
    let choose: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Grid(horizontalSpacing: 5, verticalSpacing: 5) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<3, id: \.self) { column in
                        cell(row * 3 + column)
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func cell(_ index: Int) -> some View {
        let local = spots.filter { $0.sector == index }
        let active = selected == index
        let details = local.isEmpty ? "空" : local.map(\.name).joined(separator: "、")
        return Button {
            choose(index)
        } label: {
            VStack(spacing: 4) {
                Text(Sector.title(index)).font(.subheadline.bold())
                if active {
                    Image(systemName: "checkmark.circle.fill")
                } else if local.isEmpty {
                    Image(systemName: "plus").font(.caption)
                } else if typeSize.isAccessibilitySize || local.count > 2 {
                    Text("\(local.count)处").font(.caption)
                } else {
                    HStack(spacing: 5) {
                        ForEach(local) { spot in Image(systemName: spot.kind.symbol) }
                    }.font(.caption)
                }
            }
            .foregroundStyle(active ? Color(uiColor: .systemBackground) : Color.pine)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity)
            .background(active ? Color.pine : Color.pine.opacity(local.isEmpty ? 0.06 : 0.16),
                        in: RoundedRectangle(cornerRadius: 11))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choosingPosition ? Sector.title(index) : "\(Sector.title(index))，\(details)")
        .accessibilityHint(choosingPosition ? "点按选为位置" : "点按在这里添加点位")
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("sector-\(index)")
    }
}

/// The nil option is a deliberate answer, never an implicit "no".
struct AnswerChoices: View {
    let value: Bool?
    let change: (Bool?) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            choice("未查", nil, "unknown")
            choice("否", false, "no")
            choice("是", true, "yes")
        }
    }

    private func choice(_ text: String, _ answer: Bool?, _ code: String) -> some View {
        let selected = value == answer
        return Button {
            change(answer)
        } label: {
            HStack(spacing: 4) {
                if selected { Image(systemName: "checkmark").imageScale(.small) }
                Text(text)
            }
            .font(.body.weight(.medium))
            .frame(maxWidth: .infinity, minHeight: 46)
            .foregroundStyle(selected ? Color(uiColor: .systemBackground) : Color.pine)
            .background(selected ? Color.pine : Color.pine.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("answer-\(code)")
    }
}
