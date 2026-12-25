import XCTest
@testable import Kairos

final class ReleasePreflightTests: XCTestCase {
    func testPublicAggregationStaysOffUntilSourcesAreCleared() {
        XCTAssertFalse(ReleasePolicy.publicAggregationEnabled)
        XCTAssertTrue(ReleasePolicy.personalVerificationOnly)
    }

    func testCatalogKeepsOfficialFeedURLs() {
        XCTAssertEqual(AIReleaseProject.allCases.map(\.projectName), ["PyTorch", "Transformers", "vLLM"])
        XCTAssertTrue(AIReleaseProject.allCases.allSatisfy { $0.url.scheme == "https" && $0.url.host == "api.github.com" })
        XCTAssertTrue(SourceCatalog.summary.contains("公开聚合未开启"))
    }
}
