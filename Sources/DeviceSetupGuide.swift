import AppKit
import SwiftUI

struct DeviceSetupGuide: View {
    @ObservedObject var device: DeviceController
    @Environment(\.dismiss) private var dismiss
    @State private var launchError: String?
    @State private var isOpening = false

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            VStack(alignment: .leading, spacing: 7) {
                Text("连接与开发者模式").font(.title2.bold())
                Label(device.connectionStatus.message,
                      systemImage: device.connectionStatus == .ready ? "checkmark.circle.fill" : "cable.connector")
                    .foregroundStyle(device.connectionStatus == .ready ? Color.green : Color.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 5) {
                Label("连接并信任 Mac", systemImage: "cable.connector")
                    .font(.headline)
                Text("用数据线连接并解锁 iPhone。在 Finder 的「位置」下选中 iPhone 并点「信任」，再到手机确认。")
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 7) {
                Label("设置里找不到「开发者模式」", systemImage: "macwindow")
                    .font(.headline)
                Text("先打开 Device Hub，在侧栏选中这台 iPhone，按屏幕提示完成配对。之后回到 iPhone 设置查看开关。")
                    .foregroundStyle(.secondary)

                if let tool = SetupTool.installed {
                    Button {
                        Task { await open(tool) }
                    } label: {
                        Label(tool.isDeviceHub ? "打开 Device Hub" : "打开 Xcode", systemImage: "arrow.up.forward.app")
                    }
                    .disabled(isOpening)
                    if !tool.isDeviceHub {
                        Text("在 Xcode 菜单中选择「Window → Devices and Simulators」。")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                } else {
                    Text("请先在 Mac 安装完整版 Xcode。")
                        .font(.callout).foregroundStyle(.secondary)
                }

                if let launchError {
                    Text(launchError).font(.callout).foregroundStyle(.orange)
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Label("在 iPhone 上开启", systemImage: "iphone")
                    .font(.headline)
                Text("前往「设置 → 隐私与安全性 → 开发者模式」，打开开关并重启。重启后解锁，点「开启」并输入密码。")
                    .foregroundStyle(.secondary)
                Text("保持数据线连接。App 会自动检测手机重新连线和设置是否完成。")
                    .foregroundStyle(.secondary)
            }

            HStack {
                Link("Apple 官方指引", destination: URL(
                    string: "https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device"
                )!)
                Spacer()
                Button("完成") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 3)
        }
        .padding(23)
        .frame(width: 470)
    }

    @MainActor
    private func open(_ tool: SetupTool) async {
        isOpening = true
        launchError = nil
        defer { isOpening = false }

        do {
            _ = try await NSWorkspace.shared.openApplication(
                at: tool.url, configuration: NSWorkspace.OpenConfiguration()
            )
        } catch {
            launchError = "无法打开开发工具。请在 Xcode 的「Open Developer Tool」菜单中打开 Device Hub。"
        }
    }
}

private struct SetupTool {
    let url: URL
    let isDeviceHub: Bool

    @MainActor
    static var installed: SetupTool? {
        let workspace = NSWorkspace.shared
        let standardXcode = URL(fileURLWithPath: "/Applications/Xcode.app", isDirectory: true)
        let xcode = workspace.urlForApplication(withBundleIdentifier: "com.apple.dt.Xcode")
            ?? (Bundle(url: standardXcode)?.bundleIdentifier == "com.apple.dt.Xcode" ? standardXcode : nil)

        if let bundledHub = xcode?.appendingPathComponent("Contents/Applications/DeviceHub.app"),
           Bundle(url: bundledHub)?.bundleIdentifier == "com.apple.dt.Devices" {
            return SetupTool(url: bundledHub, isDeviceHub: true)
        }
        if let hub = workspace.urlForApplication(withBundleIdentifier: "com.apple.dt.Devices") {
            return SetupTool(url: hub, isDeviceHub: true)
        }
        return xcode.map { SetupTool(url: $0, isDeviceHub: false) }
    }
}
