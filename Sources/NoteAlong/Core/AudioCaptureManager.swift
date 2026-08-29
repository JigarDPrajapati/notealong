import ScreenCaptureKit
@preconcurrency import AVFoundation
import CoreMedia

/// Captures system-wide audio (whatever video is playing) using ScreenCaptureKit.
/// Records to a mono WAV file at 16 kHz so Whisper can consume it directly.
@MainActor
final class AudioCaptureManager: NSObject, SCStreamOutput, SCStreamDelegate {
    enum CaptureError: LocalizedError {
        case noDisplay
        case permissionDenied

        var errorDescription: String? {
            switch self {
            case .noDisplay:
                return "No display found to capture audio from."
            case .permissionDenied:
                return "Screen Recording permission is required. Enable it in System Settings → Privacy & Security → Screen Recording, then relaunch."
            }
        }
    }

    private var stream: SCStream?
    private var outputURL: URL?
    private let writer = WAVFileWriter()
    private let writeQueue = DispatchQueue(label: "NoteAlong.audio.write")

    /// Returns true if the app has Screen Recording permission (needed for audio capture).
    static func hasPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    func start(outputURL: URL) async throws {
        stop()
        self.outputURL = outputURL
        try? FileManager.default.removeItem(at: outputURL)
        writer.prepare(outputURL: outputURL)
        try await beginStream()
    }

    /// Stops capturing audio but keeps the WAV file open so `resume()` can continue
    /// appending to the same recording.
    func pause() {
        guard let stream else { return }
        self.stream = nil
        Task { try? await stream.stopCapture() }
    }

    func resume() async throws {
        guard outputURL != nil else { return }
        try await beginStream()
    }

    func stop() {
        if let stream {
            self.stream = nil
            Task { try? await stream.stopCapture() }
        }
        writeQueue.sync {
            writer.close()
        }
        outputURL = nil
    }

    private func beginStream() async throws {
        guard outputURL != nil else { return }

        guard AudioCaptureManager.hasPermission() else {
            throw CaptureError.permissionDenied
        }

        let content = try await SCShareableContent.current
        guard let display = content.displays.first else {
            throw CaptureError.noDisplay
        }

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 600)
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = 16000
        config.channelCount = 1
        config.showsCursor = false

        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: writeQueue)
        self.stream = stream
        try await stream.startCapture()
    }

    // MARK: - SCStreamOutput

    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio else { return }
        guard let formatDesc = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(formatDesc) else { return }
        let format = AVAudioFormat(standardFormatWithSampleRate: asbd.pointee.mSampleRate, channels: asbd.pointee.mChannelsPerFrame)
        guard let format, let pcm = Self.makePCMBuffer(from: sampleBuffer, format: format) else { return }

        let writer = self.writer
        let box = PCMBufferBox(pcm)
        writeQueue.async {
            writer.append(box.buffer)
        }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {}

    // MARK: - Helpers

    private nonisolated static func makePCMBuffer(from sampleBuffer: CMSampleBuffer, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frameCount = CMSampleBufferGetNumSamples(sampleBuffer)
        guard frameCount > 0,
              let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frameCount)) else { return nil }

        var blockBuffer: CMBlockBuffer?
        var audioBufferList = AudioBufferList()
        let status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: nil,
            bufferListOut: &audioBufferList,
            bufferListSize: MemoryLayout<AudioBufferList>.size(ofValue: audioBufferList),
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment,
            blockBufferOut: &blockBuffer
        )
        guard status == noErr else { return nil }

        let srcBuffers = UnsafeMutableAudioBufferListPointer(&audioBufferList)
        let dstBuffers = UnsafeMutableAudioBufferListPointer(pcm.mutableAudioBufferList)
        let bytesPerFrame = format.streamDescription.pointee.mBytesPerFrame
        let frameBytes = Int(bytesPerFrame) * Int(frameCount)

        for i in 0..<min(srcBuffers.count, dstBuffers.count) {
            let src = srcBuffers[i]
            let dst = dstBuffers[i]
            guard let srcData = src.mData, let dstData = dst.mData else { continue }
            memcpy(dstData, srcData, min(frameBytes, Int(src.mDataByteSize)))
        }
        pcm.frameLength = AVAudioFrameCount(frameCount)
        return pcm
    }
}

/// Owns the output AVAudioFile. Only ever touched from the serial write queue.
final class WAVFileWriter: @unchecked Sendable {
    private var audioFile: AVAudioFile?
    private var outputURL: URL?

    func prepare(outputURL: URL) {
        self.outputURL = outputURL
        audioFile = nil
    }

    func append(_ pcm: AVAudioPCMBuffer) {
        guard let audioFile else {
            if let url = outputURL {
                audioFile = try? AVAudioFile(forWriting: url, settings: pcm.format.settings)
            }
            return
        }
        try? audioFile.write(from: pcm)
    }

    func close() {
        audioFile = nil
        outputURL = nil
    }
}

/// Silences Sendable capture warnings for AVAudioPCMBuffer, which is confined to the
/// serial write queue by construction.
private final class PCMBufferBox: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
    init(_ buffer: AVAudioPCMBuffer) { self.buffer = buffer }
}
