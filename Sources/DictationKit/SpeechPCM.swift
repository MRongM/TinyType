import AVFoundation

public enum SpeechPCM {
    public static let rate = 16_000
    public static let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatLinearPCM,
        AVSampleRateKey: rate,
        AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 32,
        AVLinearPCMIsFloatKey: true,
        AVLinearPCMIsBigEndianKey: false,
        AVLinearPCMIsNonInterleaved: false,
    ]

    public enum AudioError: Error { case incompatibleFormat }

    public static func read(_ buffer: CMSampleBuffer) throws -> [Float] {
        guard let description = CMSampleBufferGetFormatDescription(buffer),
              let format = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee,
              format.mFormatID == kAudioFormatLinearPCM, format.mSampleRate == Double(rate),
              format.mChannelsPerFrame == 1, format.mBitsPerChannel == 32,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.mFormatFlags & kAudioFormatFlagIsBigEndian == 0 else {
            throw AudioError.incompatibleFormat
        }
        let count = CMSampleBufferGetNumSamples(buffer)
        guard count > 0 else { return [] }
        var result = [Float](repeating: 0, count: count)
        let status = result.withUnsafeMutableBytes { bytes -> OSStatus in
            let audio = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(bytes.count), mData: bytes.baseAddress)
            var list = AudioBufferList(mNumberBuffers: 1, mBuffers: audio)
            return CMSampleBufferCopyPCMDataIntoAudioBufferList(buffer, at: 0, frameCount: Int32(count), into: &list)
        }
        guard status == noErr else { throw AudioError.incompatibleFormat }
        return result
    }
}
