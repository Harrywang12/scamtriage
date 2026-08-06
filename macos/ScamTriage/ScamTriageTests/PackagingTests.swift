import Foundation
import XCTest
@testable import ScamTriage

final class PackagingTests: XCTestCase {
    func testTextBackendDefaultsToOpenVINOForCompleteApp() {
        XCTAssertEqual(
            LocalInferenceSidecar.resolveTextBackend(environment: [:]),
            .openvino
        )
        XCTAssertEqual(
            LocalInferenceSidecar.resolveTextBackend(
                environment: ["SCAM_TRIAGE_MODEL_BACKEND": "fake"]
            ),
            .fake
        )
    }

    func testBundledSidecarAndModelsTakePriorityOverRepositoryPaths() throws {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "ScamTriagePackagingTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let bundleRoot = root.appending(path: "Fixture.bundle", directoryHint: .isDirectory)
        let resources = bundleRoot.appending(path: "Contents/Resources", directoryHint: .isDirectory)
        let packageRoot = resources.appending(path: "ScamTriage", directoryHint: .isDirectory)
        let sidecarDirectory = packageRoot
            .appending(path: "Inference/scam-triage-inference", directoryHint: .isDirectory)
        let sidecar = sidecarDirectory.appending(path: "scam-triage-inference")
        let models = packageRoot.appending(path: "Models", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: sidecarDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
        try Data("fixture".utf8).write(to: sidecar)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: sidecar.path
        )
        let info = bundleRoot.appending(path: "Contents/Info.plist")
        try FileManager.default.createDirectory(
            at: info.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.scamtriage.tests.fixture",
            "CFBundleName": "Fixture",
            "CFBundlePackageType": "BNDL",
            "CFBundleVersion": "1",
        ]
        XCTAssertTrue((plist as NSDictionary).write(to: info, atomically: true))
        let bundle = try XCTUnwrap(Bundle(path: bundleRoot.path))

        let launch = LocalInferenceSidecar.resolveLaunchConfiguration(
            bundle: bundle,
            environment: [:]
        )

        XCTAssertTrue(launch.isBundled)
        XCTAssertEqual(launch.executableURL, sidecar)
        XCTAssertEqual(launch.argumentsPrefix, [])
        XCTAssertEqual(
            launch.modelURL.path,
            models.appending(path: "Qwen2.5-1.5B-Instruct-fp16-ov").path
        )
        XCTAssertEqual(
            launch.asrModelURL.path,
            models.appending(path: "whisper-base-fp16-ov").path
        )
        XCTAssertEqual(launch.knowledgeURL.path, packageRoot.appending(path: "Knowledge").path)
    }

    func testDevelopmentModelOverridesRemainAvailable() {
        let textOverride = "/private/tmp/scam-triage-text-model"
        let speechOverride = "/private/tmp/scam-triage-speech-model"
        let knowledgeOverride = "/private/tmp/scam-triage-knowledge"

        let launch = LocalInferenceSidecar.resolveLaunchConfiguration(
            bundle: Bundle(for: PackagingTests.self),
            environment: [
                "SCAM_TRIAGE_MODEL_PATH": textOverride,
                "SCAM_TRIAGE_ASR_MODEL_PATH": speechOverride,
                "SCAM_TRIAGE_KNOWLEDGE_PATH": knowledgeOverride,
            ]
        )

        XCTAssertFalse(launch.isBundled)
        XCTAssertEqual(launch.argumentsPrefix, ["-m", "scam_triage_inference.server"])
        XCTAssertEqual(launch.modelURL.path, textOverride)
        XCTAssertEqual(launch.asrModelURL.path, speechOverride)
        XCTAssertEqual(launch.knowledgeURL.path, knowledgeOverride)
    }
}
