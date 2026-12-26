import AppKit
import CoreMedia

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
    }
}
