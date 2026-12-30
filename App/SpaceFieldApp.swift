import SwiftUI

@main
struct SpaceFieldApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        WindowGroup {
            Group {
                switch store.phase {
                case .loading:
                    ProgressView("正在读取本机住宅…").task { store.open() }
                case .ready:
                    LibraryView()
                case .failed(let message):
                    ContentUnavailableView {
                        Label("暂时无法打开住宅", systemImage: "externaldrive.badge.exclamationmark")
                    } description: {
                        Text(message)
                    } actions: {
                        Button("重新读取") { store.open() }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .environmentObject(store)
            .tint(.pine)
        }
    }
}
