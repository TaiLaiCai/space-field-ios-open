import SwiftUI

struct ResearchView: View {
    var body: some View {
        Page {
            Panel {
                SectionTitle("室内归卦 · 未启用", "book.closed")
                Text("这里汇总人工查阅线索。资料的版本、版权和真伪尚未独立核验。本应用未获倪海夏或相关机构授权背书。")
                Text("《天纪》中「人间道」「地脉道」是篇目名称。不能与《人纪》《地纪》互换，也不能把针灸资料当成住宅算法。")
                    .font(.subheadline).foregroundStyle(.secondary)
                Text("致敬倪海厦")
            }
            Panel {
                SectionTitle("为什么只画方位？", "square.grid.3x3")
                Text("《天纪 地脉道》Scribd 65 页本第 10 页，以及 Google Play 风车文化 58 页试读本第 8 页，都把阳宅读卦问题指向录像。两版可能互相转录。")
                Text("第三方《阳宅风水定位》第一讲约 03:00 画方向框，约 04:00 画南上东左的九宫图。这些片段不足以确认完整方法。")
                Text("本应用为方便定位采用北上东右，不采用图中数序。《天纪 人间道》目录中的卦名也无法补全对应规则。")
            }
            Panel {
                SectionTitle("两条线如何相交？", "pencil.and.ruler")
                Text("Scribd 本第 58 页谈的是户外地形，涉及龙脉立向、水口、环抱中心和案山高度。")
                Text("你可以手填四点，查看两条无限直线的候选交点。演示没有案山高度修正，不判断结穴，不写入住宅。")
                    .foregroundStyle(.secondary)
                NavigationLink(value: Route.demo) {
                    Label("打开两线演示", systemImage: "arrow.right")
                }
                .buttonStyle(PrimaryStyle())
                .accessibilityIdentifier("demo")
            }
            Panel {
                SectionTitle("生活建议从哪里来？", "checklist")
                Text("清单只根据你手动确认的遮挡、照明、杂物和水渍生成。它不能代替照度、湿度或空气质量检测，也不提供健康和财运判断。")
            }
        }
        .navigationTitle("研究与边界")
        .navigationBarTitleDisplayMode(.inline)
    }
}
