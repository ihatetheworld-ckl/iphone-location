import AppKit
import MapKit
import SwiftUI

@main
struct USBLocationApp: App {
    @StateObject private var device = DeviceController()

    var body: some Scene {
        Window("iPhone 定位", id: "main") {
            ContentView(device: device)
                .frame(minWidth: 820, minHeight: 560)
                .task { await device.watch() }
        }
        .defaultSize(width: 1120, height: 700)
    }
}

private struct ContentView: View {
    @ObservedObject var device: DeviceController
    @State private var showingSetupGuide = false
    @State private var point: Point?
    @State private var query = ""
    @State private var matches: [MKMapItem] = []
    @State private var searchMessage: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 31.23, longitude: 121.47),
        span: MKCoordinateSpan(latitudeDelta: 0.32, longitudeDelta: 0.32)
    )
    @State private var camera = MapCameraPosition.region(
        MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 31.23, longitude: 121.47),
                           span: MKCoordinateSpan(latitudeDelta: 0.32, longitudeDelta: 0.32))
    )

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 302)
                .background(.background)
            Divider()
            map
        }
        .sheet(isPresented: $showingSetupGuide) {
            DeviceSetupGuide(device: device)
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 20) {
            connection
            Divider()
            search
            Divider()
            selection
            Spacer(minLength: 0)
            controls
        }
        .padding(20)
    }

    private var connection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("iPhone", systemImage: "iphone")
                    .font(.headline)
                Spacer()
                Button {
                    showingSetupGuide = true
                } label: {
                    Image(systemName: "questionmark.circle")
                        .accessibilityLabel("连接与开发者模式指引")
                }
                .buttonStyle(.borderless)
                .help("连接与开发者模式指引")
            }

            if device.phones.count > 1 && device.pending == nil {
                Picker("设备", selection: $device.selectedID) {
                    ForEach(device.phones) { phone in Text(phone.name).tag(phone.id) }
                }
                .labelsHidden()
                .disabled(device.isBusy)
            } else if let phone = device.phone {
                Text(phone.name)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                    .help(phone.name)
                Text([phone.model, phone.version.isEmpty ? "" : "iOS \(phone.version)"]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            } else if let pending = device.pending {
                Text(pending.name).font(.title3.weight(.semibold))
            }

            let status = device.connectionStatus
            Label(status.message, systemImage: status == .ready
                  ? "checkmark.circle.fill" : "cable.connector")
                .font(.callout)
                .foregroundStyle(status == .ready ? Color.green : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if status != .ready && status != .checking {
                Button {
                    showingSetupGuide = true
                } label: {
                    Label(status == .developerModeOff || status == .checkingDeveloperMode
                          ? "开启开发者模式" : "查看连接指引", systemImage: "arrow.right.circle")
                }
            }

            if let error = device.discoveryError {
                DisclosureGroup("连接详情") {
                    Text(error.detail).font(.caption).textSelection(.enabled)
                }
                .font(.caption)
            }
        }
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("搜索地点", systemImage: "magnifyingglass").font(.headline)
            HStack(spacing: 7) {
                TextField("地点名称或经纬度", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(searchMap)
                Button(action: searchMap) {
                    Image(systemName: "arrow.right").accessibilityLabel("搜索")
                }
                .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let searchMessage {
                Text(searchMessage).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Array(matches.enumerated()), id: \.offset) { _, item in
                Button {
                    let coordinate = item.location.coordinate
                    point = Point(latitude: coordinate.latitude, longitude: coordinate.longitude)
                    camera = .region(MKCoordinateRegion(center: coordinate,
                        span: MKCoordinateSpan(latitudeDelta: 0.035, longitudeDelta: 0.035)))
                    matches = []
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name ?? "地图地点").lineLimit(1)
                        if let address = item.address?.shortAddress {
                            Text(address).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var selection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("选定坐标", systemImage: "mappin").font(.headline)
            if let point {
                Text(point.label)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
            } else {
                Text("点击地图选择位置").font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let busy = device.busyMessage {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(busy).font(.callout)
                }
            } else if device.pending != nil && device.phone?.canSimulate != true {
                status("模拟可能仍在 iPhone 上。请接回原设备并结束模拟。",
                       icon: "exclamationmark.triangle.fill", color: .orange)
            } else if let error = device.commandError {
                status(error.message, icon: "exclamationmark.circle.fill", color: .orange)
                if !error.detail.isEmpty {
                    DisclosureGroup("命令详情") {
                        ScrollView {
                            Text(error.detail).font(.caption.monospaced()).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }.frame(maxHeight: 65)
                    }.font(.caption)
                }
            } else if let feedback = device.feedback {
                status(feedback, icon: "checkmark.circle", color: .secondary)
            } else if device.pending != nil {
                status("上次模拟待清除。拔线前请先结束模拟。",
                       icon: "exclamationmark.triangle.fill", color: .orange)
            }

            Button {
                guard let point else { return }
                Task { await device.simulate(point) }
            } label: {
                Label("模拟此位置", systemImage: "location.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(point == nil || !device.canSimulate)

            HStack(spacing: 8) {
                Button {
                    Task { await device.clear() }
                } label: {
                    Label("结束模拟", systemImage: "stop.circle")
                        .frame(maxWidth: .infinity)
                }

                Button {
                    Task { await device.clear(openMaps: true) }
                } label: {
                    Label("结束并打开地图", systemImage: "location.circle")
                        .frame(maxWidth: .infinity)
                }
                .help("清除模拟后，在 iPhone 上打开地图查看当前位置。")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(!device.canClear)
        }
    }

    private func status(_ message: String, icon: String, color: Color) -> some View {
        Label(message, systemImage: icon)
            .font(.callout)
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera, interactionModes: [.pan, .zoom]) {
                if let applied = device.appliedPoint, applied != point {
                    Marker("正在模拟", coordinate: applied.coordinate).tint(.green)
                }
                if let point {
                    Marker(point == device.appliedPoint ? "正在模拟" : "选定位置",
                           coordinate: point.coordinate)
                        .tint(point == device.appliedPoint ? .green : .blue)
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .mapControls {
                MapZoomStepper()
                MapScaleView()
            }
            .onMapCameraChange { region = $0.region }
            .onTapGesture { location in
                guard let coordinate = proxy.convert(location, from: .local) else { return }
                point = Point(latitude: coordinate.latitude, longitude: coordinate.longitude)
            }
        }
    }

    private func searchMap() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        searchTask?.cancel()
        matches = []
        searchMessage = nil

        let parts = text.replacingOccurrences(of: "，", with: ",").split(separator: ",")
        if parts.count == 2,
           let latitude = Double(parts[0].trimmingCharacters(in: .whitespaces)),
           let longitude = Double(parts[1].trimmingCharacters(in: .whitespaces)) {
            let coordinate = Point(latitude: latitude, longitude: longitude)
            guard coordinate.isValid else {
                searchMessage = "经纬度超出范围。"
                return
            }
            point = coordinate
            camera = .region(MKCoordinateRegion(center: coordinate.coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.035, longitudeDelta: 0.035)))
            return
        }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.region = region
        let search = MKLocalSearch(request: request)
        searchMessage = "正在搜索…"
        searchTask = Task {
            do {
                let response = try await search.start()
                guard !Task.isCancelled else { return }
                matches = Array(response.mapItems.prefix(3))
                searchMessage = matches.isEmpty ? "没有找到匹配的地点。" : nil
            } catch {
                guard !Task.isCancelled else { return }
                searchMessage = "无法完成搜索。可以直接在地图选点或输入经纬度。"
            }
        }
    }
}

private extension Point {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
