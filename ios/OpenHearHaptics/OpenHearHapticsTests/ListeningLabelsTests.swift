import XCTest
@testable import OpenHearHaptics

/// Runs on a Mac only, because SoundAnalysis does not exist on Linux.
/// Checks that every label the app listens for is one Apple's classifier can give.
final class ListeningLabelsTests: XCTestCase {
    func testEveryLabelIsKnownToTheBuiltInClassifier() {
        let known = Set(ListeningPipeline.knownLabels())
        XCTAssertFalse(known.isEmpty, "The built-in classifier gave no labels.")
        for label in ListeningRules.allLabels {
            XCTAssertTrue(known.contains(label), "Apple's classifier has no label called \(label)")
        }
    }
}
