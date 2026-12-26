import SwiftUI

@main
struct SonyWebcam: App {
    var body: some Scene {
        Window("Sony RX100 II Webcam", id: "webcam") {
            CameraView()
        }
        .windowResizability(.contentSize)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

struct CameraView: View {
    @State private var bridge: Bridge?
    @State private var status = Bridge.Status.waiting
    @State private var preview: CGImage?
    @State private var showSetup = false
    @State private var generation = 0

    private var message: String {
        guard bridge != nil else { return "Webcam stopped" }
        switch status {
        case .waiting: return "Waiting for the camera"
        case .missing: return "Preview only · Set up OBS Virtual Camera"
        case .busy: return "Preview only · Stop Virtual Camera in OBS and quit OBS"
        case .failed: return "Preview only · Couldn’t send video. Retrying…"
        case .live: return "Live · Select OBS Virtual Camera in your video app"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color(white: 0.075)
                if let preview {
                    Image(decorative: preview, scale: 1).resizable().scaledToFit()
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: bridge == nil ? "video.slash" : "camera")
                            .font(.system(size: 38, weight: .light))
                        Text(bridge == nil ? "Webcam stopped" : "Connect your RX100 II")
                            .font(.title2.bold())
                        if bridge != nil {
                            Text("Start Ctrl with Smartphone on the camera.\nJoin its Wi-Fi network and allow Local Network access.")
                                .multilineTextAlignment(.center).lineSpacing(3)
                            Button("Open Wi-Fi Settings") {
                                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension")!)
                            }
                            .padding(.top, 4)
                        }
                    }
                    .environment(\.colorScheme, .dark)
                    .foregroundStyle(.white)
                }
            }
            .frame(width: 608, height: 342)
            HStack(spacing: 9) {
                Circle().fill(bridge == nil ? Color.gray : status == .live ? .green : .orange)
                    .frame(width: 9, height: 9)
                Text(message).font(.callout)
                Spacer()
                Button("Set Up…") { showSetup = true }
                Button(bridge == nil ? "Start" : "Stop") {
                    if bridge == nil { start() } else { stop() }
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(16)
        }
        .frame(width: 608)
        .onAppear {
            start()
            if NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.obsproject.obs-studio") == nil {
                showSetup = true
            }
        }
        .onDisappear { stop() }
        .sheet(isPresented: $showSetup) { SetupView() }
    }

    private func start() {
        guard bridge == nil else { return }
        let current = generation
        bridge = Bridge { state, image in
            DispatchQueue.main.async {
                guard generation == current else { return }
                status = state
                if state == .waiting || image != nil { preview = image }
            }
        }
        bridge?.start()
    }

    private func stop() {
        generation += 1
        bridge?.stop()
        bridge = nil
        preview = nil
        status = .waiting
    }
}

struct SetupView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Set up your webcam").font(.title.bold())
            Text("1. Install OBS Studio while you have internet. Open OBS from Applications and allow its camera extension in System Settings.")
            HStack {
                Link("Download OBS", destination: URL(string: "https://obsproject.com/download")!)
                Spacer()
                Link("Camera extension help", destination: URL(string: "https://obsproject.com/kb/virtual-camera-troubleshooting")!)
            }
            Text("2. In OBS, click Start Virtual Camera, then Stop Virtual Camera. Quit OBS. You only need to do this once.")
            Text("3. Start Ctrl with Smartphone on your Sony and join its Wi-Fi. Allow Local Network access. For online calls, use another internet connection such as Ethernet.")
            Text("4. Once you see Live, choose OBS Virtual Camera in your video app. Keep this window open or minimized.")
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 420)
        .padding(28)
    }
}
