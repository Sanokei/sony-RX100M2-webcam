import CoreImage
import CoreMediaIO
import ImageIO

// A Sony live view packet has an 8-byte common header, a 128-byte payload
// header, then the JPEG and optional padding. HTTP chunks can split any field.
struct LiveViewParser {
    private var buffer = Data()

    mutating func append(_ chunk: Data) throws -> Data? {
        buffer.append(chunk)
        var newest: Data?
        while buffer.count >= 136 {
            let i = buffer.startIndex
            let size = Int(buffer[i+12]) << 16 | Int(buffer[i+13]) << 8 | Int(buffer[i+14])
            guard buffer[i] == 0xff, size <= 4 * 1024 * 1024 else {
                throw URLError(.cannotParseResponse)
            }
            let end = i + 136 + size
            let next = end + Int(buffer[i+15])
            guard buffer.endIndex >= next else { break }
            // Ignore metadata packets and superseded frames.
            if size >= 2, buffer[i+136] == 0xff, buffer[i+137] == 0xd8 {
                newest = buffer.subdata(in: (i+136)..<end)
            }
            buffer.removeFirst(next - i)
        }
        return newest
    }
}

final class Renderer {
    static let bounds = CGRect(x: 0, y: 0, width: 1280, height: 720)
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var pool: CVPixelBufferPool?

    init() {
        let attributes: [CFString: Any] = [
            kCVPixelBufferWidthKey: 1280, kCVPixelBufferHeightKey: 720,
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as NSDictionary
        ]
        CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
    }

    func render(_ jpeg: Data) -> CVPixelBuffer? {
        guard let pool, let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 2560
              ] as CFDictionary) else { return nil }
        var output: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &output) == kCVReturnSuccess,
              let output else { return nil }
        let target = Self.bounds
        let scale = max(target.width / CGFloat(image.width), target.height / CGFloat(image.height))
        let scaled = CIImage(cgImage: image).clampedToExtent()
            .applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: 1.2, kCIInputIntensityKey: 0.35])
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let centered = scaled.transformed(by: CGAffineTransform(
            translationX: (target.width - CGFloat(image.width) * scale) / 2,
            y: (target.height - CGFloat(image.height) * scale) / 2))
        context.render(centered.cropped(to: target), to: output)
        return output
    }

    func preview(_ frame: CVPixelBuffer) -> CGImage? {
        context.createCGImage(CIImage(cvPixelBuffer: frame), from: Self.bounds)
    }
}

// OBS exposes a source for video apps and a sink for the producer. Only
// open the sink. We never read from any of the Mac's physical cameras.
final class VirtualCamera {
    enum Failure: Error { case missing, busy, output }
    private let device: CMIODeviceID
    private let sink: CMIOStreamID
    private let queue: CMSimpleQueue

    private static func ids(_ object: CMIOObjectID, _ selector: CMIOObjectPropertySelector) -> [CMIOObjectID] {
        var address = CMIOObjectPropertyAddress(mSelector: selector,
            mScope: CMIOObjectPropertyScopeGlobal, mElement: CMIOObjectPropertyElementMain)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.stride)
        var used: UInt32 = 0
        let result = ids.withUnsafeMutableBytes {
            CMIOObjectGetPropertyData(object, &address, 0, nil, size, &used, $0.baseAddress!)
        }
        return result == noErr ? ids : []
    }

    private static func isOBS(_ id: CMIODeviceID) -> Bool {
        var address = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOObjectPropertyName),
            mScope: CMIOObjectPropertyScopeGlobal, mElement: CMIOObjectPropertyElementMain)
        var name: Unmanaged<CFString>?
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout.size(ofValue: name)),
                                        &used, &name) == noErr, let name else { return false }
        return name.takeRetainedValue() as String == "OBS Virtual Camera"
    }

    init() throws {
        let devices = Self.ids(CMIOObjectID(kCMIOObjectSystemObject), CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices))
        guard let id = devices.first(where: Self.isOBS) else { throw Failure.missing }
        let streams = Self.ids(id, CMIOObjectPropertySelector(kCMIODevicePropertyStreams))
        guard streams.count >= 2 else { throw Failure.missing }
        device = id
        sink = streams[1]
        var reference: Unmanaged<CMSimpleQueue>?
        guard CMIOStreamCopyBufferQueue(sink, { _, _, _ in }, nil, &reference) == noErr,
              let reference else { throw Failure.busy }
        queue = reference.takeRetainedValue()
        guard CMIODeviceStartStream(device, sink) == noErr else { throw Failure.busy }
    }

    deinit { CMIODeviceStopStream(device, sink) }

    static func sample(_ frame: CVPixelBuffer) throws -> CMSampleBuffer {
        var format: CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: frame,
            formatDescriptionOut: &format) == noErr, let format else { throw Failure.output }
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30),
            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        guard CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: frame,
            formatDescription: format, sampleTiming: &timing, sampleBufferOut: &sample) == noErr,
            let sample else { throw Failure.output }
        return sample
    }

    func send(_ frame: CVPixelBuffer) throws {
        guard CMSimpleQueueGetCount(queue) < CMSimpleQueueGetCapacity(queue) else { throw Failure.busy }
        // On successful enqueue the extension takes ownership of the sample.
        let item = Unmanaged.passRetained(try Self.sample(frame))
        if CMSimpleQueueEnqueue(queue, element: item.toOpaque()) != noErr {
            item.release()
            throw Failure.output
        }
    }
}
