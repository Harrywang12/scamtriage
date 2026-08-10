import AppKit
import CoreImage
import CoreMedia
import CoreVideo
import ScreenCaptureKit

@MainActor
final class ScreenCaptureCoordinator: NSObject, ScreenCaptureCoordinating {
    var eventHandler: ((CaptureCoordinatorEvent) -> Void)?

    private let picker: any ContentSharingPicking
    private var sessions: [CaptureStreamSession] = []
    private var notificationTokens: [NSObjectProtocol] = []
    private var paused = false
    private var pausedForLock = false
    private var pausedBeforeLock = false
    private var stopping = false
    private var applicationAllowlist: Set<String> = []
    private var applicationDenylist: Set<String> = []

    override convenience init() {
        self.init(picker: SCContentSharingPicker.shared)
    }

    init(picker: any ContentSharingPicking) {
        self.picker = picker
        super.init()
        picker.add(self)
        observeSessionActivity()
    }

    deinit {
        picker.remove(self)
        for token in notificationTokens {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
    }

    func presentSystemPicker(for mode: CaptureMode) {
        guard mode != .multipleDisplays else {
            eventHandler?(.failed(CaptureCoordinatorError.unsupportedPickerMode.localizedDescription))
            return
        }

        let configuration = Self.pickerConfiguration(
            for: mode,
            bundleIdentifier: Bundle.main.bundleIdentifier,
            deniedBundleIdentifiers: applicationDenylist
        )
        // AppModel creates this coordinator before SwiftUI has installed the app's window.
        // Activating the system picker that early can leave ReplayKit without a Control Center
        // picker client, so later presentations never deliver an observer callback. Re-register
        // immediately before presenting, when the app has a window and the user has initiated it.
        picker.isActive = false
        picker.maximumStreamCount = 8
        picker.defaultConfiguration = configuration
        picker.isActive = true
        picker.present(using: contentStyle(for: mode))
    }

    static func pickerConfiguration(
        for mode: CaptureMode,
        bundleIdentifier: String?,
        deniedBundleIdentifiers: Set<String> = []
    ) -> SCContentSharingPickerConfiguration {
        var configuration = SCContentSharingPickerConfiguration()
        configuration.allowedPickerModes = pickerModes(for: mode)
        var excludedBundleIDs = deniedBundleIdentifiers
        if let bundleIdentifier { excludedBundleIDs.insert(bundleIdentifier) }
        configuration.excludedBundleIDs = excludedBundleIDs.sorted()
        configuration.allowsChangingSelectedContent = false
        return configuration
    }

    func configureApplicationPolicy(allowlist: Set<String>, denylist: Set<String>) {
        applicationAllowlist = allowlist
        applicationDenylist = denylist
    }

    func availableDisplays() async throws -> [CaptureDisplayOption] {
        let content = try await SCShareableContent.current
        return content.displays.map { display in
            CaptureDisplayOption(
                id: display.displayID,
                name: screenName(for: display.displayID),
                width: display.width,
                height: display.height
            )
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func startDisplays(ids: Set<CGDirectDisplayID>) async throws {
        guard !ids.isEmpty else { throw CaptureCoordinatorError.noDisplaysSelected }
        let content = try await SCShareableContent.current
        let selectedDisplays = content.displays.filter { ids.contains($0.displayID) }
        guard selectedDisplays.count == ids.count else {
            throw CaptureCoordinatorError.selectedContentUnavailable
        }

        let ownWindows = content.windows.filter { $0.owningApplication?.processID == getpid() }
        let selections = selectedDisplays.map { display in
            let filter = self.filter(
                for: display,
                applications: content.applications,
                ownWindows: ownWindows
            )
            return CaptureStreamSelection(
                filter: filter,
                sourceName: self.screenName(for: display.displayID),
                displayID: String(display.displayID)
            )
        }
        eventHandler?(
            .selectionChanged(
                CaptureSelectionSnapshot(
                    displayNames: selections.map(\.sourceName),
                    applicationBundleIDs: explicitlyAllowedApplications(in: content.applications)
                        .map(\.bundleIdentifier),
                    applicationNames: explicitlyAllowedApplications(in: content.applications)
                        .map(\.applicationName),
                    windowTitles: []
                )
            )
        )
        try await replaceSessions(with: selections)
    }

    func pause() async throws {
        guard !sessions.isEmpty, !paused else { return }
        paused = true
        sessions.forEach { $0.clearFrameData() }
        for session in sessions {
            try await session.stop()
        }
    }

    /// Forces the next captured frame of every active stream to be treated as a
    /// full replacement, re-running OCR over the entire selection even when the
    /// screen content has not changed. Used by the periodic rescan heartbeat so
    /// persistent threats keep re-detecting.
    func forceFullRescan() {
        guard !sessions.isEmpty, !paused, !pausedForLock else { return }
        sessions.forEach { $0.scanNextFrameInFull() }
    }

    func resume() async throws {
        guard !sessions.isEmpty, paused else { return }
        for session in sessions {
            try await session.start()
        }
        paused = false
    }

    func stop() async {
        stopping = true
        paused = false
        pausedForLock = false
        pausedBeforeLock = false
        let oldSessions = sessions
        sessions = []
        oldSessions.forEach { $0.clearFrameData() }
        for session in oldSessions {
            try? await session.stop()
        }
        stopping = false
    }

    private func startPickerSelection(_ filter: SCContentFilter) async {
        do {
            guard !containsOwnContent(filter) else {
                throw CaptureCoordinatorError.selectedContentUnavailable
            }

            let selectedFilter: SCContentFilter
            if filter.style == .display, let display = filter.includedDisplays.first {
                let content = try await SCShareableContent.current
                let ownWindows = content.windows.filter {
                    $0.owningApplication?.processID == getpid()
                }
                selectedFilter = self.filter(
                    for: display,
                    applications: content.applications,
                    ownWindows: ownWindows
                )
            } else {
                guard selectedApplications(in: filter).allSatisfy({ applicationIsPermitted($0) }) else {
                    throw CaptureCoordinatorError.applicationExcluded
                }
                selectedFilter = filter
            }

            let name = sourceName(for: selectedFilter)
            let includedApplication = selectedFilter.includedApplications.only
            let includedWindow = selectedFilter.includedWindows.only
            let includedDisplay = selectedFilter.includedDisplays.only
            let applications = selectedApplications(in: selectedFilter)
            eventHandler?(
                .selectionChanged(
                    CaptureSelectionSnapshot(
                        displayNames: selectedFilter.includedDisplays.map {
                            screenName(for: $0.displayID)
                        },
                        applicationBundleIDs: applications.map(\.bundleIdentifier),
                        applicationNames: applications.map(\.applicationName),
                        windowTitles: selectedFilter.includedWindows.compactMap(\.title)
                    )
                )
            )
            try await replaceSessions(
                with: [
                    CaptureStreamSelection(
                        filter: selectedFilter,
                        sourceName: name,
                        applicationBundleID: includedWindow?.owningApplication?.bundleIdentifier
                            ?? includedApplication?.bundleIdentifier,
                        windowID: includedWindow.map { String($0.windowID) },
                        windowTitle: includedWindow?.title,
                        displayID: includedDisplay.map { String($0.displayID) }
                    ),
                ]
            )
        } catch {
            eventHandler?(.failed(error.localizedDescription))
        }
    }

    private func replaceSessions(with selections: [CaptureStreamSelection]) async throws {
        await stop()
        var newSessions: [CaptureStreamSession] = []

        do {
            for selection in selections {
                let session = try CaptureStreamSession(
                    selection: selection,
                    delegate: self,
                    onReport: { [weak self] report in
                        self?.eventHandler?(.regionsChanged(report))
                    },
                    onOCR: { [weak self] frame in
                        self?.eventHandler?(.ocrRequested(frame))
                    }
                )
                newSessions.append(session)
                try await session.start()
            }
        } catch {
            newSessions.forEach { $0.clearFrameData() }
            for session in newSessions {
                try? await session.stop()
            }
            throw error
        }

        sessions = newSessions
        paused = false
        eventHandler?(.started)
    }

    private func filter(
        for display: SCDisplay,
        applications: [SCRunningApplication],
        ownWindows: [SCWindow]
    ) -> SCContentFilter {
        if !applicationAllowlist.isEmpty {
            return SCContentFilter(
                display: display,
                including: permittedApplications(in: applications),
                exceptingWindows: []
            )
        }
        let excludedApplications = applications.filter { application in
            applicationDenylist.contains(application.bundleIdentifier)
        }
        if !excludedApplications.isEmpty {
            return SCContentFilter(
                display: display,
                excludingApplications: excludedApplications,
                exceptingWindows: []
            )
        }
        return SCContentFilter(display: display, excludingWindows: ownWindows)
    }

    private func permittedApplications(
        in applications: [SCRunningApplication]
    ) -> [SCRunningApplication] {
        applications.filter(applicationIsPermitted)
    }

    private func explicitlyAllowedApplications(
        in applications: [SCRunningApplication]
    ) -> [SCRunningApplication] {
        guard !applicationAllowlist.isEmpty else { return [] }
        return permittedApplications(in: applications)
    }

    private func applicationIsPermitted(_ application: SCRunningApplication) -> Bool {
        let bundleIdentifier = application.bundleIdentifier
        return !applicationDenylist.contains(bundleIdentifier)
            && (applicationAllowlist.isEmpty || applicationAllowlist.contains(bundleIdentifier))
    }

    private func selectedApplications(in filter: SCContentFilter) -> [SCRunningApplication] {
        let windowApplications = filter.includedWindows.compactMap(\.owningApplication)
        let applications = filter.includedApplications + windowApplications
        return applications.reduce(into: []) { result, application in
            guard !result.contains(where: { $0.processID == application.processID }) else { return }
            result.append(application)
        }
    }

    private func containsOwnContent(_ filter: SCContentFilter) -> Bool {
        filter.includedApplications.contains { $0.processID == getpid() }
            || filter.includedWindows.contains { $0.owningApplication?.processID == getpid() }
    }

    private static func pickerModes(for mode: CaptureMode) -> SCContentSharingPickerMode {
        switch mode {
        case .applications: [.singleApplication, .multipleApplications]
        case .windows: [.singleWindow, .multipleWindows]
        case .display: .singleDisplay
        case .multipleDisplays: []
        }
    }

    private func contentStyle(for mode: CaptureMode) -> SCShareableContentStyle {
        switch mode {
        case .applications: .application
        case .windows: .window
        case .display, .multipleDisplays: .display
        }
    }

    private func sourceName(for filter: SCContentFilter) -> String {
        switch filter.style {
        case .application: "Selected applications"
        case .window: "Selected windows"
        case .display:
            filter.includedDisplays.first.map { screenName(for: $0.displayID) } ?? "Display"
        default: "Selected content"
        }
    }

    private func screenName(for displayID: CGDirectDisplayID) -> String {
        let matchingScreen = NSScreen.screens.first { screen in
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?
                .uint32Value == displayID
        }
        return matchingScreen?.localizedName ?? "Display \(displayID)"
    }

    private func observeSessionActivity() {
        let center = NSWorkspace.shared.notificationCenter
        notificationTokens.append(
            center.addObserver(
                forName: NSWorkspace.sessionDidResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    await self?.handleSessionLocked()
                }
            }
        )
        notificationTokens.append(
            center.addObserver(
                forName: NSWorkspace.sessionDidBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    await self?.handleSessionUnlocked()
                }
            }
        )
    }

    private func handleSessionLocked() async {
        guard !sessions.isEmpty, !pausedForLock else { return }
        pausedForLock = true
        pausedBeforeLock = paused
        if paused {
            eventHandler?(.pausedForLock)
            return
        }
        do {
            try await pause()
            eventHandler?(.pausedForLock)
        } catch {
            eventHandler?(.failed(error.localizedDescription))
        }
    }

    private func handleSessionUnlocked() async {
        guard pausedForLock, !sessions.isEmpty else { return }
        pausedForLock = false
        if pausedBeforeLock {
            pausedBeforeLock = false
            eventHandler?(.resumedAfterUnlock)
            return
        }
        do {
            try await resume()
            eventHandler?(.resumedAfterUnlock)
        } catch {
            eventHandler?(.failed(error.localizedDescription))
        }
    }
}

@MainActor
protocol ContentSharingPicking: AnyObject {
    var defaultConfiguration: SCContentSharingPickerConfiguration { get set }
    var isActive: Bool { get set }
    var maximumStreamCount: Int? { get set }

    func add(_ observer: any SCContentSharingPickerObserver)
    nonisolated func remove(_ observer: any SCContentSharingPickerObserver)
    func present(using contentStyle: SCShareableContentStyle)
}

extension SCContentSharingPicker: ContentSharingPicking {}

extension ScreenCaptureCoordinator: SCContentSharingPickerObserver {
    nonisolated func contentSharingPicker(
        _ picker: SCContentSharingPicker,
        didCancelFor stream: SCStream?
    ) {}

    nonisolated func contentSharingPicker(
        _ picker: SCContentSharingPicker,
        didUpdateWith filter: SCContentFilter,
        for stream: SCStream?
    ) {
        Task { @MainActor [weak self] in
            await self?.startPickerSelection(filter)
        }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: any Error) {
        Task { @MainActor [weak self] in
            self?.eventHandler?(.failed(error.localizedDescription))
        }
    }
}

extension ScreenCaptureCoordinator: SCStreamDelegate {
    nonisolated func stream(_ stream: SCStream, didStopWithError error: any Error) {
        Task { @MainActor [weak self] in
            guard let self, !self.stopping, !self.paused else { return }
            self.eventHandler?(.failed(error.localizedDescription))
        }
    }
}

private struct CaptureStreamSelection {
    let filter: SCContentFilter
    let sourceName: String
    let applicationBundleID: String?
    let windowID: String?
    let windowTitle: String?
    let displayID: String?

    init(
        filter: SCContentFilter,
        sourceName: String,
        applicationBundleID: String? = nil,
        windowID: String? = nil,
        windowTitle: String? = nil,
        displayID: String? = nil
    ) {
        self.filter = filter
        self.sourceName = sourceName
        self.applicationBundleID = applicationBundleID
        self.windowID = windowID
        self.windowTitle = windowTitle
        self.displayID = displayID
    }
}

@MainActor
private final class CaptureStreamSession {
    private let stream: SCStream
    private let processor: CaptureFrameProcessor
    private var running = false

    init(
        selection: CaptureStreamSelection,
        delegate: SCStreamDelegate,
        onReport: @escaping @MainActor (ChangedRegionReport) -> Void,
        onOCR: @escaping @MainActor (OCRFrame) -> Void
    ) throws {
        let configuration = Self.configuration(for: selection.filter)
        processor = CaptureFrameProcessor(
            sourceName: selection.sourceName,
            applicationBundleID: selection.applicationBundleID,
            windowID: selection.windowID,
            windowTitle: selection.windowTitle,
            displayID: selection.displayID,
            onReport: onReport,
            onOCR: onOCR
        )
        stream = SCStream(
            filter: selection.filter,
            configuration: configuration,
            delegate: delegate
        )
        try stream.addStreamOutput(
            processor,
            type: .screen,
            sampleHandlerQueue: processor.queue
        )
    }

    func start() async throws {
        guard !running else { return }
        try await stream.startCapture()
        running = true
    }

    func stop() async throws {
        guard running else { return }
        running = false
        try await stream.stopCapture()
    }

    func clearFrameData() {
        processor.clearFrameData()
    }

    func scanNextFrameInFull() {
        processor.scanNextFrameInFull()
    }

    private static func configuration(for filter: SCContentFilter) -> SCStreamConfiguration {
        let configuration = SCStreamConfiguration()
        let scale = max(1, Double(filter.pointPixelScale))
        configuration.width = max(1, Int((filter.contentRect.width * scale).rounded()))
        configuration.height = max(1, Int((filter.contentRect.height * scale).rounded()))
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 2)
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.queueDepth = 2
        configuration.showsCursor = false
        configuration.showMouseClicks = false
        configuration.capturesAudio = false
        configuration.captureMicrophone = false
        configuration.scalesToFit = true
        configuration.preservesAspectRatio = true
        return configuration
    }
}

private final class CaptureFrameProcessor: NSObject, SCStreamOutput, @unchecked Sendable {
    let queue: DispatchQueue

    private let detector = ChangedRegionDetector()
    private let imageContext = CIContext(options: [.cacheIntermediates: false])
    private let sourceName: String
    private let applicationBundleID: String?
    private let windowID: String?
    private let windowTitle: String?
    private let displayID: String?
    private let onReport: @MainActor (ChangedRegionReport) -> Void
    private let onOCR: @MainActor (OCRFrame) -> Void
    private var lastComparisonTime: TimeInterval = -.infinity
    /// Makes the next processed frame scan the whole image instead of only the
    /// tiles that changed. Set for the first frame of a session and by the
    /// periodic rescan, so content that is already on screen — and stays there —
    /// is analyzed rather than waiting for a pixel to change.
    private var scansNextFrameInFull = true

    init(
        sourceName: String,
        applicationBundleID: String?,
        windowID: String?,
        windowTitle: String?,
        displayID: String?,
        onReport: @escaping @MainActor (ChangedRegionReport) -> Void,
        onOCR: @escaping @MainActor (OCRFrame) -> Void
    ) {
        self.sourceName = sourceName
        self.applicationBundleID = applicationBundleID
        self.windowID = windowID
        self.windowTitle = windowTitle
        self.displayID = displayID
        self.onReport = onReport
        self.onOCR = onOCR
        queue = DispatchQueue(label: "ca.scamtriage.capture.\(UUID().uuidString)")
    }

    func stream(
        _ stream: SCStream,
        didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
        of outputType: SCStreamOutputType
    ) {
        guard outputType == .screen, sampleBuffer.isValid else { return }
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(
            sampleBuffer,
            createIfNecessary: false
        ) as? [[SCStreamFrameInfo: Any]],
            let statusValue = attachments.first?[.status] as? Int,
            SCFrameStatus(rawValue: statusValue) == .complete else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastComparisonTime >= 0.5 else { return }
        lastComparisonTime = now

        guard let pixelBuffer = sampleBuffer.imageBuffer,
              let frame = LuminanceFrame(pixelBuffer: pixelBuffer) else { return }
        let result = detector.analyze(frame)
        // A baseline frame reports no rectangles because there is nothing to
        // compare against yet, so without this the very first frame of a
        // session — and every forced rescan — would emit no OCR at all.
        let scansInFull = scansNextFrameInFull
        scansNextFrameInFull = false
        let normalizedRectangles = scansInFull
            ? [CGRect(x: 0, y: 0, width: 1, height: 1)]
            : result.rectangles.map { rectangle in
                CGRect(
                    x: rectangle.minX / Double(frame.width),
                    y: rectangle.minY / Double(frame.height),
                    width: rectangle.width / Double(frame.width),
                    height: rectangle.height / Double(frame.height)
                )
            }
        let report = ChangedRegionReport(
            sourceName: sourceName,
            kind: result.kind,
            normalizedRectangles: normalizedRectangles,
            changedFraction: result.changedFraction
        )
        Task { @MainActor in
            onReport(report)
        }

        guard !normalizedRectangles.isEmpty else { return }
        let image = CIImage(cvPixelBuffer: pixelBuffer)
        guard let cgImage = imageContext.createCGImage(image, from: image.extent) else { return }
        let changedRectangles = normalizedRectangles.map { rectangle in
            CGRect(
                x: rectangle.minX * Double(cgImage.width),
                y: rectangle.minY * Double(cgImage.height),
                width: rectangle.width * Double(cgImage.width),
                height: rectangle.height * Double(cgImage.height)
            )
        }
        let ocrFrame = OCRFrame(
            sourceName: sourceName,
            image: cgImage,
            changedRectangles: changedRectangles,
            applicationBundleID: applicationBundleID,
            windowID: windowID,
            windowTitle: windowTitle,
            displayID: displayID
        )
        Task { @MainActor in
            onOCR(ocrFrame)
        }
    }

    func clearFrameData() {
        queue.sync {
            detector.clear()
            lastComparisonTime = -.infinity
            scansNextFrameInFull = true
        }
    }

    /// Re-scans the whole frame on the next capture without discarding the
    /// comparison baseline, so incremental change detection keeps working
    /// between rescans.
    func scanNextFrameInFull() {
        queue.sync {
            lastComparisonTime = -.infinity
            scansNextFrameInFull = true
        }
    }
}

private extension Collection {
    var only: Element? {
        count == 1 ? first : nil
    }
}
