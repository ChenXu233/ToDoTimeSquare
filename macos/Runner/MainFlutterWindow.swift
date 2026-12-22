import Cocoa
import FlutterMacOS
import desktop_multi_window

class MainFlutterWindow: NSWindow {
  private var windowNativeChannels: [FlutterMethodChannel] = []

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    FlutterMultiWindowPlugin.setOnWindowCreatedCallback { [weak self] controller in
      RegisterGeneratedPlugins(registry: controller)

      // 为每个子 Flutter 引擎提供它自己的 NSWindow 指针，使隐藏状态下也能
      // 精确配置托盘菜单窗口，而不依赖当前主窗口或按窗口特征猜测。
      let channel = FlutterMethodChannel(
        name: "todotimesquare/window_native",
        binaryMessenger: controller.engine.binaryMessenger
      )
      channel.setMethodCallHandler { [weak controller] call, result in
        guard call.method == "getWindowHandle" else {
          result(FlutterMethodNotImplemented)
          return
        }
        guard let window = controller?.view.window else {
          result(nil)
          return
        }
        result(Int(bitPattern: Unmanaged.passUnretained(window).toOpaque()))
      }
      self?.windowNativeChannels.append(channel)
    }

    super.awakeFromNib()
  }
}
