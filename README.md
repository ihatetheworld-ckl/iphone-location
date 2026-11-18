# iPhone 定位

<img src="Artwork/AppIcon.png" width="112" alt="iPhone 定位图标">

通过 USB 从 Mac 为 iPhone 模拟定位。在地图上选点、搜索地点，或输入经纬度。测试结束后可立即发出清除命令，并在 iPhone 上打开地图跟随当前位置。

[下载最新正式版](https://github.com/ihatetheworld-ckl/iphone-location/releases/latest)

## 使用

将应用 ZIP 解压到本机「下载」或「应用程序」所在的本地磁盘，再打开「iPhone 定位.app」。发布包在 Apple Silicon 上构建，采用本地临时签名，未经 Apple 公证。

1. 用数据线连接并解锁 iPhone，按提示信任这台 Mac。首次使用需要开启「设置 → 隐私与安全性 → 开发者模式」，重启后确认。App 会显示当前连接状态，并在需要设置时提供指引。如果手机没有这个开关，点 App 里的「开启开发者模式」或「查看连接指引」，从指引打开 **Device Hub**，在侧栏选中 iPhone 并按照提示配对。回到 iPhone 开启开关，重启并确认即可。
2. 点地图确定位置，或在搜索框里输入地点名称、十进制经纬度，例如 `31.2304, 121.4737`。蓝色图钉是选中的位置。
3. 点「模拟此位置」。命令成功时图钉变绿。可以在 iPhone 上打开 Apple 地图，通过蓝点核对。
4. 保持数据线连接，点「结束模拟」。也可以点「结束并打开地图」，工具会先确认清除成功，再打开 iPhone 上的 Apple 地图。iOS 18.4 及以上会请求地图跟随当前位置，较早版本需要在地图里点定位箭头。

「已结束模拟」表示 iPhone 接受了清除命令。地图上的蓝圈表示当前定位的误差范围，蓝圈缩小后精度才提高。iOS 可能先给出粗定位，再随着新定位变得更精确。在室外开阔处通常更容易取得高精度定位。

如果先拔线，模拟位置可能保留。工具会记住待清除的设备，重新接回同一台 iPhone 后点「结束模拟」。即使退出或重开工具，这条记录也会保留。急需脱离电脑恢复时可重启 iPhone。

本地记录只保存待清除设备的 ID 和名称。地图和地点搜索由 macOS 的 Apple 地图服务提供。设备准备可能需要 Xcode 联网获取支持文件。

## 构建

需要 macOS 26 或更高版本，以及提供 `devicectl device simulate location` 的完整 Xcode。此版本在 Apple Silicon Mac 和 Xcode 27.2 上验证。运行 `bash build.sh` 后，`build/` 内会生成带版本号的应用 ZIP 和 Logo PNG。

地图和地点搜索使用 Apple MapKit。有线识别使用本机的 usbmuxd，设定与清除定位使用 Xcode 自带的 `devicectl`。图标在构建时由 `Artwork/DrawAppIcon.swift` 生成。
