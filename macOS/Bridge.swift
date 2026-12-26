import Foundation
import CoreImage

// The session delegate and the output clock share a serial queue. Only
// the newest pending JPEG is decoded, regardless of the camera's frame rate.
final class Bridge: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    enum Status: Equatable { case waiting, missing, busy, live, failed }
    private let worker = DispatchQueue(label: "SonyWebcam", qos: .userInitiated)
    private let renderer = Renderer()
    private var session: URLSession?
    private var timer: DispatchSourceTimer?
    private var stream: URLSessionDataTask?
    private var parser = LiveViewParser()
    private var pending: Data?
    private var last: CVPixelBuffer?
    private var lastFrame = 0.0
    private var lastPreview = 0.0
    private var camera: VirtualCamera?
    private var retryOutput = 0.0
    private var status = Status.waiting
    private let update: (Status, CGImage?) -> Void
    private let configuration: URLSessionConfiguration

    init(configuration: URLSessionConfiguration = .ephemeral, update: @escaping (Status, CGImage?) -> Void) {
        self.configuration = configuration
        self.update = update
    }

    func start() {
        worker.async {
            let delegates = OperationQueue()
            delegates.maxConcurrentOperationCount = 1
            delegates.underlyingQueue = self.worker
            let config = self.configuration
            config.timeoutIntervalForRequest = 5
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            self.session = URLSession(configuration: config, delegate: self, delegateQueue: delegates)
            self.connect()
            let clock = DispatchSource.makeTimerSource(queue: self.worker)
            clock.schedule(deadline: .now(), repeating: 1.0 / 30, leeway: .milliseconds(2))
            clock.setEventHandler { [weak self] in self?.tick() }
            clock.resume()
            self.timer = clock
        }
    }

    func stop() {
        worker.async {
            self.timer?.cancel()
            self.session?.invalidateAndCancel()
            self.session = nil
            self.stream = nil
            self.camera = nil
        }
    }

    private func connect() {
        guard let session else { return }
        // Movie mode enables continuous focus. The fixed live view URL also
        // works on firmware that does not implement this optional command.
        var request = URLRequest(url: URL(string: "http://10.0.0.1:10000/camera")!, timeoutInterval: 3)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(#"{"method":"setShootMode","params":["movie"],"id":1,"version":"1.0"}"#.utf8)
        session.dataTask(with: request) { [weak self] _, _, _ in
            guard let self, let session = self.session else { return }
            let url = URL(string: "http://10.0.0.1:60152/liveview.JPG?%211234%21http%2dget%3a%2a%3aimage%2fjpeg%3a%2a%21%21%21%21%21")!
            self.parser = LiveViewParser()
            self.stream = session.dataTask(with: url)
            self.stream?.resume()
        }.resume()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        // The camera endpoints are fixed. Don't follow captive portal redirects.
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard dataTask === stream else { return }
        do {
            if let jpeg = try parser.append(data) { pending = jpeg }
        } catch {
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard task === stream else { return }
        stream = nil
        worker.asyncAfter(deadline: .now() + 1) { [weak self] in self?.connect() }
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        var preview: CGImage?
        if let jpeg = pending {
            pending = nil
            if let frame = renderer.render(jpeg) {
                last = frame
                lastFrame = now
                if now - lastPreview >= 1.0 / 15 {
                    preview = renderer.preview(frame)
                    lastPreview = now
                }
            }
        }
        guard let frame = last, now - lastFrame < 2 else {
            if last != nil {
                last = nil
                camera = nil
                retryOutput = 0
                status = .waiting
                update(status, nil)
            }
            return
        }
        let previous = status
        if now >= retryOutput {
            do {
                if camera == nil { camera = try VirtualCamera() }
                try camera?.send(frame)
                status = .live
            } catch {
                camera = nil
                retryOutput = now + 3
                switch error {
                case VirtualCamera.Failure.missing: status = .missing
                case VirtualCamera.Failure.busy: status = .busy
                default: status = .failed
                }
            }
        }
        if preview != nil || previous != status { update(status, preview) }
    }
}
