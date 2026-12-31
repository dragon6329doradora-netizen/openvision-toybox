// OpenVision - GlassesManager.swift
// Singleton manager for Meta Ray-Ban glasses via DAT SDK

import Foundation
import SwiftUI
import CoreMedia
import OSLog
import MWDATCore
import MWDATCamera
import MWDATInputs

/// What a press on the glasses means to the app.
enum GlassesButtonAction {
    case toggleConversation, photo, toggleRecording
}

/// Manages Meta Ray-Ban glasses registration, connection, and camera streaming
@MainActor
final class GlassesManager: ObservableObject {
    // MARK: - Singleton

    static let shared = GlassesManager()

    // MARK: - Published Properties

    /// Whether the app is registered with Meta AI
    @Published var isRegistered: Bool = false

    /// Currently connected device identifier
    @Published var connectedDevice: DeviceIdentifier?

    /// Number of connected devices
    @Published var connectedDeviceCount: Int = 0

    /// Whether camera streaming is active
    @Published var isStreaming: Bool = false

    /// Last captured video frame
    @Published var lastFrame: UIImage?

    /// When `lastFrame` was received. Lets the live loop tell a fresh frame from a stale one when
    /// the Bluetooth stream throttles under head motion (so it doesn't describe an old view).
    private(set) var lastFrameTime: Date = .distantPast

    /// Last captured photo data
    @Published var lastPhotoData: Data?

    /// Error message for UI display
    @Published var errorMessage: String?

    // MARK: - Private Properties

    private let wearables = Wearables.shared
    // 0.9.0 camera lifecycle: DeviceSession owns the device link, Camera owns the camera
    // hardware, camera.stream carries frames. Stopping the camera cascades to the stream.
    private var deviceSession: DeviceSession?
    private var camera: Camera?

    // Listener tokens (retained to keep subscriptions active)
    private var registrationTask: Task<Void, Never>?
    private var devicesTask: Task<Void, Never>?
    private var stateListenerToken: (any AnyListenerToken)?
    private var videoFrameListenerToken: (any AnyListenerToken)?
    private var photoDataListenerToken: (any AnyListenerToken)?
    private var errorListenerToken: (any AnyListenerToken)?

    // MARK: - Callbacks

    /// Called when a video frame is received
    var onVideoFrame: ((UIImage) -> Void)?

    /// Called with the raw sample buffer for every video frame — used by SessionRecorder to mux
    /// the glasses POV into a movie file without going through UIImage. Independent of `onVideoFrame`.
    var onVideoSampleBuffer: ((CMSampleBuffer) -> Void)?

    /// Called when a photo is captured
    var onPhotoCaptured: ((Data) -> Void)?

    // MARK: - Initialization

    private init() {
        print("[GlassesManager] Initializing")
        setupRegistrationListener()
        setupDevicesListener()
    }

    // MARK: - Registration

    /// Register app with Meta AI
    func register() async throws {
        print("[GlassesManager] Starting registration")

        // Check if already registered
        for await state in wearables.registrationStateStream() {
            if case .registered = state {
                print("[GlassesManager] Already registered")
                isRegistered = true
                return
            }
            break
        }

        // Start registration flow
        try await wearables.startRegistration()
        print("[GlassesManager] Registration initiated, waiting for Meta AI callback")
    }

    /// Unregister app from Meta AI
    func unregister() async {
        print("[GlassesManager] Starting unregistration")

        // Stop streaming first if active
        if isStreaming {
            await stopStreaming()
        }

        do {
            try await wearables.startUnregistration()
            isRegistered = false
            connectedDevice = nil
            connectedDeviceCount = 0
            errorMessage = nil
            print("[GlassesManager] Unregistration successful")
        } catch {
            errorMessage = "Unregister failed: \(error.localizedDescription)"
            print("[GlassesManager] Unregistration error: \(error)")
        }
    }

    // MARK: - Streaming

    /// Start camera streaming from glasses
    func startStreaming() async {
        guard isRegistered else {
            errorMessage = "Not registered with Meta AI"
            print("[GlassesManager] Cannot start streaming - not registered")
            return
        }

        guard !isStreaming else {
            print("[GlassesManager] Already streaming")
            return
        }

        // Check for connected device
        guard let deviceId = connectedDevice else {
            errorMessage = "No glasses connected"
            print("[GlassesManager] Cannot start streaming - no device connected")
            return
        }

        print("[GlassesManager] Starting camera stream for device: \(deviceId)")

        // Diagnostic (issue #55 follow-up): the SDK's own verdict on whether it can drive
        // this hardware — surfaces firmware/SDK mismatches that otherwise fail as an opaque
        // "Device unavailable" at session start.
        if let device = wearables.deviceForIdentifier(deviceId) {
            print("[GlassesManager] Device \(device.nameOrId()): type=\(device.deviceType()) link=\(device.linkState) compatibility=\(device.compatibility())")
            if device.compatibility() == .deviceUpdateRequired {
                errorMessage = "Glasses firmware update required — update in the Meta AI app"
            } else if device.compatibility() == .sdkUpdateRequired {
                errorMessage = "Glasses too new for this SDK version"
            }
        } else {
            print("[GlassesManager] deviceForIdentifier returned nil")
        }

        // Request camera permission first (like xmeta does)
        do {
            var status = try await wearables.checkPermissionStatus(.camera)
            print("[GlassesManager] Camera permission status: \(status)")

            if status != .granted {
                print("[GlassesManager] Requesting camera permission...")
                status = try await wearables.requestPermission(.camera)
                print("[GlassesManager] After request, status: \(status)")
            }

            guard status == .granted else {
                errorMessage = "Camera permission denied"
                print("[GlassesManager] Camera permission not granted")
                return
            }
        } catch {
            errorMessage = "Permission error: \(error.localizedDescription)"
            print("[GlassesManager] Permission error: \(error)")
            return
        }

        let config = StreamConfiguration(
            videoCodec: .raw,
            resolution: .medium,
            frameRate: 30
        )

        do {
            guard let session = await startedSession(for: deviceId) else { return }

            guard let cam = try session.addCamera(config: config) else {
                errorMessage = "Failed to attach camera to device session"
                print("[GlassesManager] addCamera returned nil")
                releaseSessionIfUnused()
                return
            }
            camera = cam

            setupStreamListeners(stream: cam.stream)
            cam.stream.start()
            isStreaming = true
            print("[GlassesManager] Streaming started successfully")
        } catch {
            errorMessage = "Stream start failed: \(error.localizedDescription)"
            print("[GlassesManager] Stream start error: \(error)")
            cleanupStreamListeners()
            camera?.stop()
            camera = nil
            releaseSessionIfUnused()
        }
    }

    /// Stop camera streaming
    func stopStreaming() async {
        guard isStreaming || camera != nil || deviceSession != nil else { return }

        print("[GlassesManager] Stopping camera stream")

        camera?.stop()          // cascades to the stream; the camera light goes off with it

        cleanupStreamListeners()
        camera = nil
        releaseSessionIfUnused()
        isStreaming = false
        lastFrame = nil
        lastFrameTime = .distantPast

        print("[GlassesManager] Streaming stopped")
    }

    /// Capture a photo from the glasses camera
    func capturePhoto() async {
        guard isStreaming, let stream = camera?.stream else {
            errorMessage = "Streaming must be active to capture photos"
            return
        }

        print("[GlassesManager] Capturing photo")

        // Non-throwing since 0.9.0; failures surface as StreamError.photoCaptureFailed
        // on the error publisher, which setupStreamListeners already routes to errorMessage.
        if !stream.capturePhoto(format: .jpeg) {
            errorMessage = "Failed to start photo capture"
            print("[GlassesManager] capturePhoto returned false")
        }
    }

    // MARK: - Device session (shared by the camera and the buttons)

    private var sessionOpening: Task<DeviceSession?, Never>?

    /// The running session, or a new one. The glasses allow only one per app, so the camera and
    /// the buttons share it, and simultaneous callers wait for the same start.
    private func startedSession(for deviceId: DeviceIdentifier) async -> DeviceSession? {
        if let session = deviceSession, session.state == .started { return session }
        if let sessionOpening { return await sessionOpening.value }
        let task = Task { @MainActor in await self.openSession(for: deviceId) }
        sessionOpening = task
        let session = await task.value
        sessionOpening = nil
        // A camera request had to replace the session: put the buttons back on the new one.
        if session != nil, !openingForButtons { refreshButtons() }
        return session
    }

    private func openSession(for deviceId: DeviceIdentifier) async -> DeviceSession? {
        detachButtons()
        deviceSession?.stop()
        deviceSession = nil
        do {
            // SpecificDeviceSelector stays the more reliable choice over AutoDeviceSelector.
            let session = try wearables.createSession(deviceSelector: SpecificDeviceSelector(device: deviceId))
            // Subscribe before start() so the .started transition can't be missed.
            let stateStream = session.stateStream()
            let errorTask = Task { @MainActor in
                for await error in session.errorStream() {
                    print("[GlassesManager] Device session error: \(error.description)")
                    // The buttons retry quietly in the background; only a camera request reports.
                    if !self.openingForButtons { self.errorMessage = "Session error: \(error.description)" }
                }
            }
            defer { errorTask.cancel() }
            try session.start()

            let started = await withTaskGroup(of: Bool.self) { group in
                group.addTask {
                    for await state in stateStream {
                        if state == .started { return true }
                        if state == .stopped { return false }
                    }
                    return false
                }
                group.addTask {
                    try? await Task.sleep(nanoseconds: 15_000_000_000)
                    return false
                }
                let first = await group.next() ?? false
                group.cancelAll()
                return first
            }
            guard started else {
                if !openingForButtons { errorMessage = "Device session did not start (timeout)" }
                dumpSDKLogs(since: 30)
                session.stop()
                return nil
            }
            deviceSession = session
            return session
        } catch {
            if !openingForButtons { errorMessage = "Session start failed: \(error.localizedDescription)" }
            print("[GlassesManager] Session start error: \(error)")
            return nil
        }
    }

    /// Stop the session unless the camera or the buttons still need it.
    private func releaseSessionIfUnused() {
        guard camera == nil, inputs == nil else { return }
        deviceSession?.stop()
        deviceSession = nil
    }

    // MARK: - Glasses buttons (experimental in Meta's SDK)

    var onButton: ((GlassesButtonAction) -> Void)?
    /// Shown in Settings → Glasses.
    @Published var buttonStatus: String = "オフ"

    private var inputs: Inputs?
    private var inputsTask: Task<Void, Never>?
    private var inputsErrorToken: (any AnyListenerToken)?
    private var inputsStateToken: (any AnyListenerToken)?
    /// Times in a row the buttons dropped without working; stops endless reconnecting.
    private var buttonDrops = 0
    private var buttonsConnectTask: Task<Void, Never>?
    private var openingForButtons = false
    private var lastButtonAt = Date.distantPast

    /// Turn the buttons on or off to match the setting. Safe to call any time; called again when
    /// the glasses reconnect, so nothing has to be switched back on by hand.
    func refreshButtons() {
        guard SettingsManager.shared.settings.glassesButtonsEnabled else {
            buttonsConnectTask?.cancel()
            buttonsConnectTask = nil
            detachButtons()
            releaseSessionIfUnused()
            buttonDrops = 0
            buttonStatus = "オフ"
            return
        }
        guard isRegistered, connectedDevice != nil else {
            buttonStatus = "メガネの接続待ち"
            return
        }
        guard inputs == nil, buttonsConnectTask == nil else { return }
        buttonStatus = "接続中…"
        buttonsConnectTask = Task { @MainActor [weak self] in
            // A few spaced tries, then wait for the next reconnect instead of draining the battery.
            for delay: UInt64 in [0, 5, 15, 30] {
                try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
                guard let self, !Task.isCancelled else { return }
                if await self.attachButtons() { break }
            }
            guard let self, !Task.isCancelled else { return }
            self.buttonsConnectTask = nil
        }
    }

    /// True when there's nothing more to try (attached, or refused for good).
    private func attachButtons() async -> Bool {
        guard let deviceId = connectedDevice else { return false }
        openingForButtons = true
        let opened = await startedSession(for: deviceId)
        openingForButtons = false
        guard !Task.isCancelled, let session = opened else {
            buttonStatus = "接続できません（メガネをかけて待ってください）"
            return Task.isCancelled
        }
        do {
            let configuration = InputsConfiguration(
                sources: [.captouch, .captureButton, .actionButton], consumeBack: false)
            guard let attached = try session.addInputs(configuration: configuration) else {
                buttonStatus = "このメガネではボタンを使えません"
                releaseSessionIfUnused()
                return true
            }
            inputs = attached
            buttonStatus = attached.state == .active ? "使えます" : "確認中…"
            inputsStateToken = attached.statePublisher.listen { [weak self] state in
                Task { @MainActor in
                    guard state == .active else { return }
                    self?.buttonDrops = 0
                    self?.buttonStatus = "使えます"
                }
            }
            inputsErrorToken = attached.errorPublisher.listen { [weak self] error in
                Task { @MainActor in
                    self?.buttonStatus = error == .permissionDenied
                        ? "Metaの許可がありません（Inputsの申請が必要）"
                        : "エラー：\(error.description)"
                }
            }
            inputsTask = Task { @MainActor [weak self] in
                for await event in attached.events { self?.receive(event) }
                // The stream ends when the glasses disconnect or refuse the capability.
                try? await Task.sleep(nanoseconds: 300_000_000)   // let the error message land first
                guard let self, !Task.isCancelled else { return }
                self.inputsTask = nil   // this task is finishing by itself; don't cancel it below
                self.detachButtons()
                self.releaseSessionIfUnused()
                self.buttonDrops += 1
                if !self.buttonStatus.hasPrefix("Meta"), self.buttonDrops <= 5 {
                    self.buttonStatus = "再接続中…"
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    self.refreshButtons()
                }
            }
            return true
        } catch {
            buttonStatus = "エラー：\(error.localizedDescription)"
            releaseSessionIfUnused()
            return false
        }
    }

    private func detachButtons() {
        inputsTask?.cancel()
        inputsTask = nil
        inputsErrorToken = nil
        inputsStateToken = nil
        if inputs != nil { try? deviceSession?.removeInputs() }
        inputs = nil
    }

    private func receive(_ event: InputEvent) {
        let action: GlassesButtonAction
        switch event {
        case .capture(let press, _, _):
            switch press {
            case .shortPress: action = .toggleConversation
            case .doublePress: action = .photo
            case .hold: action = .toggleRecording
            }
        case .button, .select: action = .toggleConversation
        case .nav, .back, .drag: return
        @unknown default: return
        }
        // One press can arrive from two sources; act on it once.
        guard Date().timeIntervalSince(lastButtonAt) > 0.8 else { return }
        lastButtonAt = Date()
        onButton?(action)
    }

    // MARK: - Private Methods

    private func setupRegistrationListener() {
        registrationTask = Task {
            for await state in wearables.registrationStateStream() {
                await MainActor.run {
                    if case .registered = state {
                        self.isRegistered = true
                        self.refreshButtons()
                        print("[GlassesManager] Registration state: registered")
                    } else {
                        self.isRegistered = false
                        print("[GlassesManager] Registration state: \(state)")
                    }
                }
            }
        }
    }

    private func setupDevicesListener() {
        devicesTask = Task {
            for await devices in wearables.devicesStream() {
                await MainActor.run {
                    self.connectedDeviceCount = devices.count
                    self.connectedDevice = devices.first
                    self.refreshButtons()
                    print("[GlassesManager] Devices updated: \(devices.count) connected")
                }
            }
        }
    }

    private func setupStreamListeners(stream: MWDATCamera.Stream) {
        // State listener
        stateListenerToken = stream.statePublisher.listen { [weak self] state in
            Task { @MainActor in
                switch state {
                case .streaming:
                    self?.isStreaming = true
                case .stopped:
                    self?.isStreaming = false
                default:
                    break
                }
            }
        }

        // Video frame listener
        videoFrameListenerToken = stream.videoFramePublisher.listen { [weak self] frame in
            Task { @MainActor in
                // Hand the raw sample buffer to the recorder (if any). SessionRecorder immediately
                // hops it onto its own writer queue, so this stays cheap even at 30fps.
                self?.onVideoSampleBuffer?(frame.sampleBuffer)
                if let image = frame.makeUIImage() {
                    self?.lastFrame = image
                    self?.lastFrameTime = Date()
                    self?.onVideoFrame?(image)
                }
            }
        }

        // Photo data listener
        photoDataListenerToken = stream.photoDataPublisher.listen { [weak self] photoData in
            Task { @MainActor in
                let data = photoData.data
                self?.lastPhotoData = data
                self?.onPhotoCaptured?(data)
                print("[GlassesManager] Photo captured: \(data.count) bytes")
            }
        }

        // Error listener
        errorListenerToken = stream.errorPublisher.listen { [weak self] error in
            Task { @MainActor in
                // The raw video codec pauses by design when the app leaves the foreground
                // (screen lock, app switch) and the SDK reports that as a scary-sounding
                // error ("Critical error, the stream should end" — issue #55). Only alert
                // for errors that happen while the user is actually looking at the app.
                if UIApplication.shared.applicationState == .active {
                    self?.errorMessage = error.localizedDescription
                }
                print("[GlassesManager] Stream error: \(error)")
            }
        }
    }

    /// TEMP DIAGNOSTIC (issue #55 follow-up): the DAT SDK logs its teardown reasons via OSLog,
    /// which `devicectl --console` can't see. The app CAN read its own process's entries, so on
    /// session failure dump every non-Apple subsystem line from the last `seconds` to stdout.
    private func dumpSDKLogs(since seconds: TimeInterval) {
        do {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let position = store.position(date: Date().addingTimeInterval(-seconds))
            let entries = try store.getEntries(at: position)
            print("[GlassesManager] ===== SDK log dump (last \(Int(seconds))s) =====")
            for entry in entries {
                guard let log = entry as? OSLogEntryLog else { continue }
                let sub = log.subsystem
                guard !sub.isEmpty, !sub.hasPrefix("com.apple") else { continue }
                print("[SDKLOG] \(sub)/\(log.category) [\(log.level.rawValue)] \(log.composedMessage)")
            }
            print("[GlassesManager] ===== end SDK log dump =====")
        } catch {
            print("[GlassesManager] OSLogStore dump failed: \(error)")
        }
    }

    private func cleanupStreamListeners() {
        stateListenerToken = nil
        videoFrameListenerToken = nil
        photoDataListenerToken = nil
        errorListenerToken = nil
    }
}
