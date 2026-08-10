import CoreGraphics
import Foundation

enum CaptureMode: String, CaseIterable, Identifiable, Sendable {
    case applications
    case windows
    case display
    case multipleDisplays

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .applications: "Applications"
        case .windows: "Windows"
        case .display: "One Display"
        case .multipleDisplays: "Multiple Displays"
        }
    }

    var systemImage: String {
        switch self {
        case .applications: "square.stack.3d.up"
        case .windows: "macwindow.on.rectangle"
        case .display, .multipleDisplays: "display"
        }
    }
}

nonisolated struct CaptureDisplayOption: Identifiable, Equatable, Sendable {
    let id: CGDirectDisplayID
    let name: String
    let width: Int
    let height: Int
}

nonisolated struct CaptureSelectionSnapshot: Equatable, Sendable {
    let displayNames: [String]
    let applicationBundleIDs: [String]
    let applicationNames: [String]
    let windowTitles: [String]

    static let empty = CaptureSelectionSnapshot(
        displayNames: [],
        applicationBundleIDs: [],
        applicationNames: [],
        windowTitles: []
    )
}

nonisolated enum ChangeKind: Equatable, Sendable {
    case baseline
    case unchanged
    case incremental
    case fullReplacement
}

nonisolated struct ChangedRegionResult: Equatable, Sendable {
    let kind: ChangeKind
    let rectangles: [CGRect]
    let changedFraction: Double
}

nonisolated struct ChangedRegionReport: Equatable, Sendable {
    let sourceName: String
    let kind: ChangeKind
    let normalizedRectangles: [CGRect]
    let changedFraction: Double
}

nonisolated struct OCRFrame: @unchecked Sendable {
    let sourceName: String
    let image: CGImage
    /// Source-image pixels with a top-left origin.
    let changedRectangles: [CGRect]
    let applicationBundleID: String?
    let windowID: String?
    let windowTitle: String?
    let displayID: String?

    init(
        sourceName: String,
        image: CGImage,
        changedRectangles: [CGRect],
        applicationBundleID: String? = nil,
        windowID: String? = nil,
        windowTitle: String? = nil,
        displayID: String? = nil
    ) {
        self.sourceName = sourceName
        self.image = image
        self.changedRectangles = changedRectangles
        self.applicationBundleID = applicationBundleID
        self.windowID = windowID
        self.windowTitle = windowTitle
        self.displayID = displayID
    }
}

enum CaptureCoordinatorEvent: Sendable {
    case started
    case selectionChanged(CaptureSelectionSnapshot)
    case pausedForLock
    case resumedAfterUnlock
    case regionsChanged(ChangedRegionReport)
    case ocrRequested(OCRFrame)
    case failed(String)
}

@MainActor
protocol ScreenCaptureCoordinating: AnyObject {
    var eventHandler: ((CaptureCoordinatorEvent) -> Void)? { get set }

    func presentSystemPicker(for mode: CaptureMode)
    func configureApplicationPolicy(allowlist: Set<String>, denylist: Set<String>)
    func availableDisplays() async throws -> [CaptureDisplayOption]
    func startDisplays(ids: Set<CGDirectDisplayID>) async throws
    func pause() async throws
    func resume() async throws
    func stop() async
    func forceFullRescan()
}

extension ScreenCaptureCoordinating {
    func configureApplicationPolicy(allowlist: Set<String>, denylist: Set<String>) {}
    func forceFullRescan() {}
}

enum CaptureCoordinatorError: LocalizedError {
    case noDisplaysSelected
    case selectedContentUnavailable
    case unsupportedPickerMode
    case applicationExcluded

    var errorDescription: String? {
        switch self {
        case .noDisplaysSelected:
            String(localized: "Select at least one display.")
        case .selectedContentUnavailable:
            String(localized: "The selected screen content is no longer available.")
        case .unsupportedPickerMode:
            String(localized: "This capture mode is not available in the system picker.")
        case .applicationExcluded:
            String(localized: "The selected application is excluded by the privacy policy.")
        }
    }
}
