import SwiftUI

enum Route: Hashable {
    case home(UUID)
    case walk(UUID)
    case report(UUID)
    case research
    case demo
}

struct LibraryView: View {
    @EnvironmentObject private var store: Store
    @State private var path: [Route] = []
    @State private var creating = false
    @State private var newID: UUID?
    @State private var failure: String?

    var body: some View {
        NavigationStack(path: $path) {
            Page {
                if store.snapshot.homes.isEmpty {
                    introduction
                } else {
                    ForEach(store.snapshot.homes) { home in
                        NavigationLink(value: Route.home(home.id)) {
                            homeCard(Report(home: home, snapshot: store.snapshot))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(home.isSample ? "sample-card" : "home-card")
                    }
                }
                Button {
                    creating = true
                } label: {
                    Label("新建住宅", systemImage: "plus")
                }
                .buttonStyle(PrimaryStyle())
                .accessibilityIdentifier("new-home")
                if !store.snapshot.homes.contains(where: { $0.isSample }) {
                    Button {
                        do { path.append(.home(try store.addSample())) }
                        catch { failure = error.localizedDescription }
                    } label: {
                        Label("添加虚构示例，可随时删除", systemImage: "square.on.square")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .accessibilityIdentifier("add-sample")
                }
                Divider()
                NavigationLink(value: Route.research) {
                    HStack {
                        Label("研究线索与几何演示", systemImage: "books.vertical")
                        Spacer()
                        Image(systemName: "chevron.right").imageScale(.small)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("research")
                Label("资料仅保存在本机，无需登录。删除住宅会一并移除点位与清单。", systemImage: "lock")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .navigationTitle("空间走查")
            .navigationDestination(for: Route.self) { route in
                destination(route)
            }
            .sheet(isPresented: $creating, onDismiss: {
                if let newID {
                    path.append(.home(newID))
                    self.newID = nil
                }
            }) {
                HomeEditor(home: nil) { newID = $0 }
            }
            .saveAlert($failure)
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .home(let id):
            HomeView(id: id)
        case .walk(let id):
            WalkView(id: id) {
                guard path.last == .walk(id) else { return }
                path[path.count - 1] = .report(id)
            }
        case .report(let id):
            ReportView(id: id)
        case .research:
            ResearchView()
        case .demo:
            IntersectionView()
        }
    }

    private var introduction: some View {
        Panel {
            BearingDial(degrees: nil)
            Text("从家门口开始")
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text("标出门、窗和房间，逐处看看光线、通风、通道和水渍。走一圈，留下能复查的改善清单。")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("不确定的地方可以留空。")
                .font(.subheadline.bold())
                .foregroundStyle(Color.pine)
        }
    }

    private func homeCard(_ report: Report) -> some View {
        Panel {
            HStack(alignment: .firstTextBaseline) {
                Label(report.home.isSample ? "示例 · 虚构记录" : "本机住宅", systemImage: "house")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.pine)
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            Text(report.home.name).font(.title2.bold())
            Text("\(report.home.layout.isEmpty ? "户型未填" : report.home.layout) · \(Heading.summary(report.home.heading))")
                .foregroundStyle(.secondary)
            Divider()
            Text("\(report.spots.count) 处  ·  \(report.progressText)  ·  待改善 \(report.pending) 项")
                .font(.subheadline.monospacedDigit())
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
