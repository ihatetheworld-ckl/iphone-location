import Combine
import Foundation

enum ConnectionStatus: Equatable {
    case checking, disconnected, waitingForXcode, needsTrust, developerModeOff
    case checkingDeveloperMode, reconnect, unavailable, ready

    var message: String {
        switch self {
        case .checking: "正在查找 iPhone…"
        case .disconnected: "请用数据线连接并解锁 iPhone"
        case .waitingForXcode: "等待 Xcode 识别有线 iPhone"
        case .needsTrust: "请解锁 iPhone 并信任这台 Mac"
        case .developerModeOff: "iPhone 尚未开启开发者模式"
        case .checkingDeveloperMode: "需要确认 iPhone 的开发者模式"
        case .reconnect: "请接回原来的 iPhone，以结束模拟"
        case .unavailable: "无法读取 USB 设备状态"
        case .ready: "USB 已连接 · 开发者模式已开启"
        }
    }
}

@MainActor
final class DeviceController: ObservableObject {
    struct Pending: Codable, Equatable {
        let id: String
        let name: String
    }

    @Published private var discovery = PhoneDiscovery.empty
    @Published var selectedID = ""
    @Published private(set) var pending: Pending?
    @Published private(set) var appliedPoint: Point?
    @Published private(set) var busyMessage: String?
    @Published private(set) var feedback: String?
    @Published private(set) var commandError: DeviceError?
    @Published private(set) var discoveryError: DeviceError?
    @Published private(set) var didScan = false

    private let tool: any LocationDeviceTool
    private let receipt: URL
    private var revision = 0

    init(tool: any LocationDeviceTool = XcodeDeviceTool(), receipt: URL? = nil) {
        self.tool = tool
        self.receipt = receipt ?? URL.applicationSupportDirectory
            .appendingPathComponent("USB Location", isDirectory: true)
            .appendingPathComponent("pending.json")
        do {
            pending = try JSONDecoder().decode(Pending.self, from: Data(contentsOf: self.receipt))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            pending = nil
        } catch {
            commandError = DeviceError("无法读取上次模拟记录。", detail: error.localizedDescription)
        }
    }

    var phone: Phone? {
        let id = pending?.id ?? selectedID
        return phones.first { $0.id == id }
    }

    var phones: [Phone] { discovery.phones }

    var connectionStatus: ConnectionStatus {
        if discoveryError != nil { return .unavailable }
        if let phone {
            if !phone.paired { return .needsTrust }
            if phone.developerMode == .disabled { return .developerModeOff }
            if !phone.wired { return .waitingForXcode }
            return phone.developerMode == .enabled ? .ready : .checkingDeveloperMode
        }
        if pending != nil { return .reconnect }
        if !didScan { return .checking }
        return discovery.hasUSBAttachment ? .waitingForXcode : .disconnected
    }

    var isBusy: Bool { busyMessage != nil }
    var canSimulate: Bool { !isBusy && phone?.canSimulate == true }
    var canClear: Bool { canSimulate }

    func watch() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(1.25))
        }
    }

    func refresh() async {
        guard !isBusy else { return }
        let currentRevision = revision
        let result = await Task.detached(priority: .utility) { [tool] in
            Result { try tool.discover() }
        }.value
        guard !Task.isCancelled, currentRevision == revision else { return }
        didScan = true
        switch result {
        case .success(let snapshot):
            discoveryError = nil
            discovery = snapshot
            let found = snapshot.phones
            if let pending {
                selectedID = pending.id
                if !found.contains(where: { $0.id == pending.id && $0.wired }) {
                    appliedPoint = nil
                }
            } else if !found.contains(where: { $0.id == selectedID }) {
                selectedID = found.first?.id ?? ""
            }
        case .failure(let error):
            discovery = .empty
            discoveryError = Self.describe(error)
        }
    }

    func simulate(_ point: Point) async {
        guard canSimulate, let phone, point.isValid else { return }
        begin("正在设置模拟定位…")

        do {
            let record = Pending(id: phone.id, name: phone.name)
            try FileManager.default.createDirectory(at: receipt.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try JSONEncoder().encode(record).write(to: receipt, options: [.atomic])
            pending = record
            appliedPoint = nil

            try await Task.detached(priority: .userInitiated) { [tool] in
                try tool.setLocation(point, for: phone.id)
            }.value
            appliedPoint = point
            feedback = "已设置模拟定位。拔线前请先结束模拟。"
        } catch {
            commandError = Self.describe(error)
        }
        busyMessage = nil
        await refresh()
    }

    func clear(openMaps: Bool = false) async {
        guard canClear, let phone else { return }
        begin("正在结束模拟…")

        do {
            try await Task.detached(priority: .userInitiated) { [tool] in
                try tool.clearLocation(for: phone.id)
            }.value
            appliedPoint = nil
            do {
                try FileManager.default.removeItem(at: receipt)
            } catch let error as CocoaError where error.code == .fileNoSuchFile {
                // A manual clear is also available when no local receipt exists.
            }
            pending = nil
            feedback = "已结束模拟。定位精度由 iPhone 重新取得。"
            if openMaps {
                busyMessage = "模拟已清除，正在打开 iPhone 地图…"
                do {
                    try await Task.detached(priority: .userInitiated) { [tool] in
                        try tool.openCurrentLocation(for: phone.id)
                    }.value
                    feedback = "已结束模拟并打开地图。等待定位蓝圈缩小。"
                } catch {
                    let error = Self.describe(error)
                    commandError = DeviceError(
                        "模拟已清除。请解锁 iPhone，手动打开地图并点定位箭头。",
                        detail: error.detail.isEmpty ? error.message : error.detail
                    )
                }
            }
        } catch {
            commandError = Self.describe(error)
        }
        busyMessage = nil
        await refresh()
    }

    private func begin(_ message: String) {
        revision += 1
        busyMessage = message
        feedback = nil
        commandError = nil
    }

    private static func describe(_ error: Error) -> DeviceError {
        error as? DeviceError ?? DeviceError("操作遇到问题。", detail: error.localizedDescription)
    }
}
