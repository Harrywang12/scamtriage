import SceneKit
import XCTest
@testable import ScamTriage

final class InteractivePageArtworkTests: XCTestCase {
    func testEveryPrimaryPageBuildsDistinctArtwork() {
        var conceptNames = Set<String>()

        for kind in PageArtworkKind.allCases {
            let scene = PageArtworkSceneFactory.makeScene(for: kind, reduceMotion: true)
            let root = scene.rootNode.childNode(withName: "artwork-root", recursively: true)
            let concept = root?.childNode(withName: "artwork-\(kind.rawValue)", recursively: true)

            XCTAssertNotNil(root, "\(kind.rawValue) should have an interactive root")
            XCTAssertNotNil(concept, "\(kind.rawValue) should have a named concept")
            XCTAssertGreaterThan(geometryCount(in: concept), 2)
            conceptNames.insert(concept?.name ?? "")
        }

        XCTAssertEqual(conceptNames.count, PageArtworkKind.allCases.count)
    }

    func testReducedMotionScenesDoNotRunIdleActions() {
        for kind in PageArtworkKind.allCases {
            let scene = PageArtworkSceneFactory.makeScene(for: kind, reduceMotion: true)
            XCTAssertFalse(scene.rootNode.rootNodeHasRunningActions)
        }
    }

    func testStandardScenesIncludeOneGentleIdleMotion() {
        for kind in PageArtworkKind.allCases {
            let scene = PageArtworkSceneFactory.makeScene(for: kind, reduceMotion: false)
            let concept = scene.rootNode.childNode(withName: "artwork-\(kind.rawValue)", recursively: true)
            XCTAssertNotNil(concept?.action(forKey: "idle-float"))
        }
    }

    private func geometryCount(in node: SCNNode?) -> Int {
        guard let node else { return 0 }
        return (node.geometry == nil ? 0 : 1) + node.childNodes.reduce(0) {
            $0 + geometryCount(in: $1)
        }
    }
}

private extension SCNNode {
    var rootNodeHasRunningActions: Bool {
        !actionKeys.isEmpty || childNodes.contains(where: \.rootNodeHasRunningActions)
    }
}
