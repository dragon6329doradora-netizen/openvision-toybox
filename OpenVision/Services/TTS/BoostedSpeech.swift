// TOYBOX customization - BoostedSpeech.swift
// Plays the Apple voice louder than the system allows. AVSpeechUtterance.volume tops out at 1.0,
// which is quiet through the glasses' Bluetooth call audio, so the speech is rendered to buffers
// and played through a gain stage followed by a limiter (louder, without clipping).

import AVFoundation

@MainActor
final class BoostedSpeech {

    var onStart: (() -> Void)?
    var onFinish: (() -> Void)?
    /// Playback can't continue (audio route changed); everything queued was dropped.
    var onInterrupted: (() -> Void)?
    /// Couldn't render this one; the caller should speak it the ordinary way.
    var onFallback: ((AVSpeechUtterance) -> Void)?

    private final class Item {
        let utterance: AVSpeechUtterance
        var pendingBuffers = 0
        var received = 0
        var rendered = false
        init(_ utterance: AVSpeechUtterance) { self.utterance = utterance }
    }

    private var synthesizer = AVSpeechSynthesizer()
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let gain = AVAudioUnitEQ(numberOfBands: 0)
    private let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
        componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
        componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
    private var connectedFormat: AVAudioFormat?
    private var waiting: [Item] = []
    private var rendering: Item?
    /// Bumped by `stop()`, so late buffers and completions from a stopped reply are ignored.
    private var generation = 0

    init() {
        engine.attach(player)
        engine.attach(gain)
        engine.attach(limiter)
        NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.routeChanged() }
        }
    }

    func enqueue(_ utterance: AVSpeechUtterance, gainDB: Float) {
        gain.globalGain = min(max(gainDB, 0), 24)
        waiting.append(Item(utterance))
        renderNext()
    }

    func stop() {
        generation += 1
        waiting.removeAll()
        rendering = nil
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer = AVSpeechSynthesizer()
        player.stop()
    }

    func pause() { player.pause() }
    func resume() { if engine.isRunning { player.play() } }

    private func routeChanged() {
        connectedFormat = nil
        guard rendering != nil || player.isPlaying else { return }
        stop()
        onInterrupted?()
    }

    private func renderNext() {
        guard rendering == nil, !waiting.isEmpty else { return }
        let item = waiting.removeFirst()
        rendering = item
        let current = generation
        Self.render(item.utterance, with: synthesizer) { [weak self] buffer in
            MainActor.assumeIsolated { self?.received(buffer, for: item, generation: current) }
        }
        watch(item, received: 0, generation: current)
    }

    /// Off the main actor: the synthesizer calls back on its own thread. Buffers are copied to
    /// float there and handed over in order.
    private nonisolated static func render(
        _ utterance: AVSpeechUtterance, with synthesizer: AVSpeechSynthesizer,
        deliver: @escaping (AVAudioPCMBuffer?) -> Void
    ) {
        synthesizer.write(utterance) { buffer in
            let copy = (buffer as? AVAudioPCMBuffer).flatMap(floatCopy)
            DispatchQueue.main.async { deliver(copy) }
        }
    }

    /// nil for the empty buffer that marks the end.
    private nonisolated static func floatCopy(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard buffer.frameLength > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: buffer.format.sampleRate,
                                         channels: buffer.format.channelCount),
              let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: buffer.frameLength),
              let converter = AVAudioConverter(from: buffer.format, to: format),
              (try? converter.convert(to: copy, from: buffer)) != nil else { return nil }
        return copy
    }

    private func received(_ buffer: AVAudioPCMBuffer?, for item: Item, generation current: Int) {
        guard current == generation, !item.rendered else { return }
        guard let buffer else { finishRendering(item); return }
        guard prepareEngine(for: buffer.format) else {
            if item.received == 0 { giveUp(item) } else { finishRendering(item) }
            return
        }
        item.received += 1
        item.pendingBuffers += 1
        if item.received == 1 { onStart?() }
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, current == self.generation else { return }
                    item.pendingBuffers -= 1
                    self.finishIfDone(item)
                }
            }
        }
        if !player.isPlaying { player.play() }
    }

    private func finishRendering(_ item: Item) {
        item.rendered = true
        if item.received == 0 { giveUp(item); return }
        rendering = nil
        finishIfDone(item)
        renderNext()
    }

    private func giveUp(_ item: Item) {
        item.rendered = true
        rendering = nil
        onFallback?(item.utterance)
        renderNext()
    }

    private func finishIfDone(_ item: Item) {
        if item.rendered, item.pendingBuffers == 0 { onFinish?() }
    }

    /// If the end marker never arrives, don't leave the app stuck on "speaking".
    private func watch(_ item: Item, received: Int, generation current: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, current == self.generation, !item.rendered else { return }
            if item.received == received { self.finishRendering(item) }
            else { self.watch(item, received: item.received, generation: current) }
        }
    }

    private func prepareEngine(for format: AVAudioFormat) -> Bool {
        if connectedFormat != format {
            if player.isPlaying { player.stop() }   // only when the voice itself changed
            engine.connect(player, to: gain, format: format)
            engine.connect(gain, to: limiter, format: format)
            engine.connect(limiter, to: engine.mainMixerNode, format: format)
            connectedFormat = format
        }
        if engine.isRunning { return true }
        engine.prepare()
        return (try? engine.start()) != nil
    }
}
