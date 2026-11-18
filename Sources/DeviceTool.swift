import Darwin
import Foundation

enum DeveloperModeStatus: String, Sendable {
    case enabled
    case disabled
    case unknown
}

struct Phone: Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let model: String
    let version: String
    let paired: Bool
    let developerMode: DeveloperModeStatus
    let wired: Bool

    var canSimulate: Bool { paired && developerMode == .enabled && wired }
}

struct PhoneDiscovery: Sendable {
    static let empty = PhoneDiscovery(phones: [], hasUSBAttachment: false)

    let phones: [Phone]
    let hasUSBAttachment: Bool
}

struct Point: Codable, Equatable, Sendable {
    let latitude: Double
    let longitude: Double

    var isValid: Bool {
        (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }

    var label: String {
        String(format: "%.6f, %.6f", latitude, longitude)
    }
}

struct DeviceError: LocalizedError {
    let message: String
    let detail: String

    init(_ message: String, detail: String = "") {
        self.message = message
        self.detail = detail
    }

    var errorDescription: String? { message }
}

protocol LocationDeviceTool: Sendable {
    func discover() throws -> PhoneDiscovery
    func setLocation(_ point: Point, for id: String) throws
    func clearLocation(for id: String) throws
    func openCurrentLocation(for id: String) throws
}

struct XcodeDeviceTool: LocationDeviceTool {
    func discover() throws -> PhoneDiscovery {
        let ids = try USBPhones.connectedIDs()
        guard !ids.isEmpty else { return .empty }

        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: file) }
        try run(["list", "devices", "--json-output", file.path], timeout: 5)
        let phones = try Self.parsePhones(Data(contentsOf: file), usbIDs: ids)
        return PhoneDiscovery(phones: phones, hasUSBAttachment: true)
    }

    static func parsePhones(_ data: Data, usbIDs: Set<String>) throws -> [Phone] {
        let reply = try JSONDecoder().decode(DeviceList.self, from: data)
        return reply.result.devices.compactMap { device in
            let hardware = device.properties?.hardware
            let legacy = device.hardwareProperties
            guard (hardware?.deviceType ?? legacy?.deviceType) == "iPhone",
                  (hardware?.reality ?? legacy?.reality) == "physical",
                  let id = (hardware?.udid ?? legacy?.udid)?.uppercased(),
                  usbIDs.contains(id)
            else { return nil }

            let connection = device.properties?.connection
            let previousConnection = device.connectionProperties
            let state = device.properties?.state
            let previousState = device.deviceProperties
            let developerMode = state?.developerModeStatus?.value
                ?? previousState?.developerModeStatus?.value ?? .unknown

            return Phone(
                id: id,
                name: state?.name ?? previousState?.name ?? hardware?.marketingName ?? "iPhone",
                model: hardware?.marketingName ?? legacy?.marketingName ?? "iPhone",
                version: device.properties?.software?.osVersionNumber?.stringValue
                    ?? previousState?.osVersionNumber ?? "",
                paired: (connection?.pairingState ?? previousConnection?.pairingState) == "paired",
                developerMode: developerMode,
                wired: (connection?.transportType ?? previousConnection?.transportType) == "wired"
            )
        }.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    func setLocation(_ point: Point, for id: String) throws {
        guard point.isValid else { throw DeviceError("坐标超出范围。") }
        try locationCommand([
            "coordinate", "--latitude=\(point.latitude)", "--longitude=\(point.longitude)"
        ], for: id)
    }

    func clearLocation(for id: String) throws {
        try locationCommand(["clear"], for: id)
    }

    func openCurrentLocation(for id: String) throws {
        let phone = try requireWiredPhone(id)
        let url = Self.currentLocationURL(iOSVersion: phone.version)
        try run(["device", "process", "openURL", "--device", id, url], timeout: 10)
    }

    static func currentLocationURL(iOSVersion: String) -> String {
        if iOSVersion.compare("18.4", options: .numeric) != .orderedAscending {
            return "https://maps.apple.com/frame?mode=follow"
        }
        return "maps://"
    }

    private func locationCommand(_ arguments: [String], for id: String) throws {
        _ = try requireWiredPhone(id)
        let prefix = ["device", "simulate", "location"]
        try run(prefix + arguments + ["--device", id], timeout: 15)
    }

    private func requireWiredPhone(_ id: String) throws -> Phone {
        guard let phone = try discover().phones.first(where: { $0.id == id }), phone.wired else {
            throw DeviceError("请重新用数据线连接这台 iPhone，再试一次。")
        }
        guard phone.paired else { throw DeviceError("请解锁 iPhone 并信任这台 Mac。") }
        guard phone.developerMode == .enabled else {
            throw DeviceError("请参照连接指引，在 iPhone 上开启开发者模式并重启确认。")
        }
        return phone
    }

    private func run(_ arguments: [String], timeout: Int) throws {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        process.arguments = ["devicectl"] + arguments + ["--quiet", "--timeout", String(timeout)]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let detail = String(decoding: data.suffix(1_500), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw DeviceError(
                "Xcode 命令未成功。请保持 iPhone 解锁，在 Device Hub 检查设备状态后重试。",
                detail: detail
            )
        }
    }
}

private struct DeviceList: Decodable {
    struct Result: Decodable {
        let devices: [Device]
    }

    struct Device: Decodable {
        let properties: Properties?
        let hardwareProperties: Hardware?
        let connectionProperties: Connection?
        let deviceProperties: LegacyState?
    }

    struct Properties: Decodable {
        let hardware: Hardware?
        let connection: Connection?
        let state: State?
        let software: Software?
    }

    struct Hardware: Decodable {
        let udid: String?
        let deviceType: String?
        let reality: String?
        let marketingName: String?
    }

    struct Connection: Decodable {
        let pairingState: String?
        let transportType: String?
    }

    struct Mode: Decodable {
        private enum Key: String, CodingKey {
            case enabled, disabled
        }

        let value: DeveloperModeStatus

        init(from decoder: Decoder) throws {
            if let name = try? decoder.singleValueContainer().decode(String.self) {
                value = DeveloperModeStatus(rawValue: name) ?? .unknown
            } else if let states = try? decoder.container(keyedBy: Key.self) {
                switch (states.contains(.enabled), states.contains(.disabled)) {
                case (true, false): value = .enabled
                case (false, true): value = .disabled
                default: value = .unknown
                }
            } else {
                value = .unknown
            }
        }
    }

    struct State: Decodable {
        let name: String?
        let developerModeStatus: Mode?
    }

    struct LegacyState: Decodable {
        let name: String?
        let developerModeStatus: Mode?
        let osVersionNumber: String?
    }

    struct Software: Decodable {
        struct Version: Decodable { let stringValue: String? }
        let osVersionNumber: Version?
    }

    let result: Result
}

// CoreDevice retains previously seen devices. The local usbmuxd socket confirms
// which UDIDs have an actual USB attachment at the time of the request.
enum USBPhones {
    static func connectedIDs() throws -> Set<String> {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw socketError() }
        defer { close(fd) }

        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        var noSignal: Int32 = 1
        guard setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout.size(ofValue: timeout))) == 0,
              setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout.size(ofValue: timeout))) == 0,
              setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout.size(ofValue: noSignal))) == 0
        else { throw socketError() }

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &address.sun_path) { destination in
            destination.copyBytes(from: "/var/run/usbmuxd".utf8CString.map(UInt8.init(bitPattern:)))
        }
        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else { throw socketError() }

        let request = try PropertyListSerialization.data(
            fromPropertyList: ["MessageType": "ListDevices", "ClientVersionString": "USB Location"],
            format: .xml, options: 0
        )
        let fields: [UInt32] = [UInt32(request.count + 16), 1, 8, 1]
        var packet = fields.map(\.littleEndian).withUnsafeBytes { Data($0) }
        packet.append(request)
        try packet.withUnsafeBytes { bytes in
            var sent = 0
            while sent < bytes.count {
                let count = send(fd, bytes.baseAddress!.advanced(by: sent), bytes.count - sent, 0)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { throw socketError() }
                sent += count
            }
        }

        let header = try read(16, from: fd)
        let length = header.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))) }
        guard (17...1_048_576).contains(length) else { throw DeviceError("USB 设备列表响应无效。") }
        let body = try read(length - 16, from: fd)
        let reply = try PropertyListDecoder().decode(USBReply.self, from: body)
        return Set(reply.DeviceList.lazy
            .filter { $0.Properties.ConnectionType == "USB" }
            .map { $0.Properties.SerialNumber.uppercased() })
    }

    private struct USBReply: Decodable {
        struct Entry: Decodable {
            struct USBProperties: Decodable {
                let ConnectionType: String
                let SerialNumber: String
            }
            let Properties: USBProperties
        }
        let DeviceList: [Entry]
    }

    private static func read(_ length: Int, from fd: Int32) throws -> Data {
        var data = Data(count: length)
        try data.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
            var read = 0
            while read < length {
                let count = recv(fd, bytes.baseAddress!.advanced(by: read), length - read, 0)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { throw socketError() }
                read += count
            }
        }
        return data
    }

    private static func socketError() -> DeviceError {
        DeviceError("无法读取 Mac 的 USB 设备列表。", detail: String(cString: strerror(errno)))
    }
}
