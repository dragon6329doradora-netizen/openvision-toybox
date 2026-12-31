// TOYBOX customization - MeetingAudio.swift
// Keeps the sound of a recording next to its transcript, as one compact .m4a (about 20 MB an hour).

import AVFoundation
import SwiftUI

/// Writes mic buffers to a file. `feed` is called on the audio thread, so it only copies; the
/// converting and writing happen on a private queue.
final class MeetingAudioRecorder: @unchecked Sendable {
    private let url: URL
    private let queue = DispatchQueue(label: "toybox.meeting-audio", qos: .utility)
    // Used only on `queue`.
    private var file: AVAudioFile?
    private var converter: AVAudioConverter?
    private var failed = false
    private var finished = false

    init(url: URL) { self.url = url }

    func feed(_ buffer: AVAudioPCMBuffer) {
        guard buffer.frameLength > 0,
              let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength) else { return }
        copy.frameLength = buffer.frameLength
        let source = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: buffer.audioBufferList))
        let target = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        for (from, to) in zip(source, target) {
            if let a = from.mData, let b = to.mData { memcpy(b, a, Int(min(from.mDataByteSize, to.mDataByteSize))) }
        }
        queue.async { self.write(copy) }
    }

    private func write(_ buffer: AVAudioPCMBuffer) {
        guard !failed, !finished else { return }
        do {
            if file == nil {
                let settings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 24_000.0,
                    AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 48_000,
                ]
                file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
                try? FileManager.default.setAttributes(
                    [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
            }
            guard let file else { return }
            // The input format changes when the mic does (phone <-> glasses); the file's doesn't.
            if converter?.inputFormat != buffer.format {
                converter = AVAudioConverter(from: buffer.format, to: file.processingFormat)
            }
            guard let converter else { return }
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * 24_000 / buffer.format.sampleRate) + 1_024
            guard let output = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: capacity) else { return }
            var given = false
            var error: NSError?
            converter.convert(to: output, error: &error) { _, status in
                if given { status.pointee = .noDataNow; return nil }
                given = true
                status.pointee = .haveData
                return buffer
            }
            if let error { throw error }
            if output.frameLength > 0 { try file.write(from: output) }
        } catch {
            // Storage full or similar: the transcript carries on without the sound.
            failed = true
            NSLog("[Meeting] audio file stopped: %@", "\(error)")
        }
    }

    /// Close the file. True if there is a recording to keep.
    func finish() async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                self.finished = true
                let frames = self.file?.length ?? 0
                self.file = nil   // closing writes the index that makes the file playable
                self.converter = nil
                continuation.resume(returning: frames > 24_000)   // more than a second
            }
        }
    }
}

/// Play, seek and share, on the recording's page.
struct MeetingAudioSection: View {
    let meeting: Meeting
    @StateObject private var player = MeetingAudioPlayer()
    @State private var shareURL: URL?

    var body: some View {
        let url = MeetingStore.shared.audioURL(for: meeting.id)
        if meeting.status != .recording, FileManager.default.fileExists(atPath: url.path) {
            Section("音声") {
                if player.failed {
                    Label("この音声は再生できません（録音中にアプリが終了した可能性があります）", systemImage: "exclamationmark.triangle")
                        .foregroundColor(.orange)
                } else {
                    HStack(spacing: 12) {
                        Button { player.toggle() } label: {
                            Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill").font(.title)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(player.isPlaying ? "一時停止" : "再生")
                        Slider(value: Binding(get: { player.time }, set: { player.seek($0) }), in: 0...max(player.duration, 1))
                        Text("\(MeetingNotesLogic.clock(player.time)) / \(MeetingNotesLogic.clock(player.duration))")
                            .font(.caption.monospacedDigit()).foregroundColor(.secondary)
                    }
                    if let shareURL {
                        ShareLink(item: shareURL) { Label("音声ファイルを保存・共有", systemImage: "square.and.arrow.up") }
                    }
                }
            }
            .onAppear {
                player.load(url)
                shareURL = Self.namedCopy(of: url, startedAt: meeting.startedAt)
            }
            .onDisappear { player.stop() }
        }
    }

    /// Shared under a readable name instead of an id.
    private static func namedCopy(of url: URL, startedAt: Date) -> URL? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HHmmss"
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("録音_\(formatter.string(from: startedAt)).m4a")
        if FileManager.default.fileExists(atPath: copy.path) { return copy }
        do { try FileManager.default.copyItem(at: url, to: copy); return copy } catch { return url }
    }
}

@MainActor
private final class MeetingAudioPlayer: ObservableObject {
    @Published var isPlaying = false
    @Published var time: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var failed = false
    private var player: AVAudioPlayer?
    private var timer: Timer?

    func load(_ url: URL) {
        guard player == nil else { return }
        guard let loaded = try? AVAudioPlayer(contentsOf: url), loaded.duration > 0 else { failed = true; return }
        player = loaded
        duration = loaded.duration
    }

    func toggle() {
        guard let player else { return }
        if isPlaying { player.pause(); isPlaying = false; timer?.invalidate(); return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        isPlaying = player.play()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        guard let player else { return }
        time = player.currentTime
        if !player.isPlaying { isPlaying = false; timer?.invalidate() }
    }

    func seek(_ to: TimeInterval) { player?.currentTime = to; time = to }

    func stop() { player?.stop(); isPlaying = false; timer?.invalidate() }
}
