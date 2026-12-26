import AppKit
import CoreMedia

// Intercept both Sony requests. End each short stream to force the app
// through the same reconnection path as a dropped camera Wi-Fi link.
final class SonyStub: URLProtocol {
    static var responseData = Data()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        precondition(url.host == "10.0.0.1")
        let reply = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: reply, cacheStoragePolicy: .notAllowed)
        if url.port == 10000 {
            precondition(url.path == "/camera" && request.httpMethod == "POST")
            client?.urlProtocol(self, didLoad: Data("{}".utf8))
        } else {
            precondition(url.port == 60152 && url.path == "/liveview.JPG" && request.httpMethod == "GET")
            client?.urlProtocol(self, didLoad: Self.responseData.prefix(7))
            client?.urlProtocol(self, didLoad: Self.responseData.dropFirst(7))
        }
        client?.urlProtocolDidFinishLoading(self)
    }
}

@main
struct Tests {
    static func packet(_ data: Data, padding: Int = 3) -> Data {
        var header = Data(repeating: 0, count: 136)
        header[0] = 0xff
        header[1] = 1
        header[12] = UInt8(data.count >> 16)
        header[13] = UInt8(truncatingIfNeeded: data.count >> 8)
        header[14] = UInt8(truncatingIfNeeded: data.count)
        header[15] = UInt8(padding)
        return header + data + Data(repeating: 0, count: padding)
    }

    static func main() throws {
        let pixels = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 640, pixelsHigh: 480,
            bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        // A red image with green bars that should be cropped out of 16:9.
        for y in 0..<480 {
            for x in 0..<640 {
                let p = pixels.bitmapData! + y * pixels.bytesPerRow + x * 3
                p[0] = (50..<430).contains(y) ? 255 : 0
                p[1] = 255 - p[0]
                p[2] = 0
            }
        }
        let jpeg = pixels.representation(using: .jpeg, properties: [:])!
        let bytes = packet(jpeg)
        var parser = LiveViewParser()
        var result: Data?
        for byte in bytes { result = try parser.append(Data([byte])) }
        precondition(result == jpeg)
        let combined = packet(Data([0xff, 0xd8, 0])) + packet(Data([1])) + packet(jpeg, padding: 0)
        let latest = try parser.append(combined)
        precondition(latest == jpeg)
        do {
            _ = try parser.append(Data(repeating: 0, count: 136))
            fatalError("Accepted an invalid packet")
        } catch URLError.cannotParseResponse {}

        let renderer = Renderer()
        precondition(renderer.render(Data([0, 1, 2])) == nil)
        let frame = renderer.render(jpeg)!
        let preview = renderer.preview(frame)!
        precondition(preview.width == 1280 && preview.height == 720)
        CVPixelBufferLockBaseAddress(frame, .readOnly)
        let bgra = CVPixelBufferGetBaseAddress(frame)!.assumingMemoryBound(to: UInt8.self)
        precondition(bgra[2] > 200 && bgra[1] < 40 && bgra[0] < 40)
        CVPixelBufferUnlockBaseAddress(frame, .readOnly)
        let sample = try VirtualCamera.sample(frame)
        precondition(sample.isValid && sample.presentationTimeStamp.isValid)
        precondition(CMSampleBufferGetImageBuffer(sample) != nil)
        print("Sony packet, JPEG, 720p crop, preview and Core Media checks passed")

        SonyStub.responseData = bytes
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SonyStub.self]
        let received = DispatchSemaphore(value: 0)
        let bridge = Bridge(configuration: config) { _, preview in
            if preview != nil { received.signal() }
        }
        bridge.start()
        for _ in 0..<2 {
            precondition(received.wait(timeout: .now() + 10) == .success, "Missing preview after reconnect")
        }
        bridge.stop()
        print("Simulated Wi-Fi stream and reconnection checks passed")
    }
}
