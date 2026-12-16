import AppKit
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section("外观") {
                Picker("风格", selection: $model.style) {
                    ForEach(MonitorStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                Toggle("圆环流光", isOn: $model.flowGlowEnabled)
                Text("沿圆角边框流动的四色彗星光带。只在圆环风格且面板打开时绘制；关闭后不占刷新。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text("面板透明度 \(Int(model.transparency * 100))")
                    Slider(value: $model.transparency, in: 0.15...0.85)
                    Text("数值越大，壁纸透得越多。切换风格不会改变透明度。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("采样") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("面板刷新间隔 \(Int(model.refreshSeconds)) 秒")
                    Slider(value: $model.refreshSeconds, in: 1...15, step: 1)
                    Text("面板关闭后改为至少 10 秒一次，只保留菜单栏读数。垃圾和占内存最多的应用只在面板打开时读取。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("启动与更新") {
                Toggle("登录时打开", isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }
                ))
                if !model.launchNote.isEmpty {
                    Text(model.launchNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Toggle("每天检查更新", isOn: $model.autoUpdate)
                HStack {
                    Button(model.checkingUpdate ? "正在检查…" : "立即检查更新") {
                        model.checkForUpdates()
                    }
                    .disabled(model.checkingUpdate)
                    Text(model.updateMessage)
                        .foregroundStyle(.secondary)
                }
                if let url = model.updateURL {
                    Button("查看发布说明") {
                        NSWorkspace.shared.open(url)
                    }
                }
                Text("版本 \(model.versionText)。检查的是这个 GitHub 仓库的 Releases，不会在后台下载或安装。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("传感器") {
                Text("CPU 温度和风扇通过用户态 SMC 读取，不安装特权辅助程序。释放内存会在本机申请并立刻交还一块缓存，不需要管理员密码。清理只把用户缓存和日志移到废纸篓。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .padding(12)
    }
}
