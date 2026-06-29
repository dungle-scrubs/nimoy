import XCTest
@testable import Nimoy

final class MLXProviderTests: XCTestCase {

    func testCheckAvailability() async {
        // Availability depends on the host having mlx_lm installed; assert
        // only the documented invariants rather than a hard true/false.
        let result = MLXProvider.shared.checkAvailability()

        if result.available {
            XCTAssertNotNil(result.path, "Path should be set when available")
            XCTAssertNil(result.error, "Error should be nil when available")
        } else {
            XCTAssertNil(result.path, "Path should be nil when not available")
            XCTAssertNotNil(result.error, "Error should explain why not available")
        }
    }

    func testMLXGeneration() async throws {
        // Skip if MLX not available
        guard await MLXProvider.shared.isAvailable else {
            throw XCTSkip("MLX not available on this system")
        }

        let result = await MLXProvider.shared.test()
        XCTAssertTrue(result.success, "MLX test should succeed: \(result.error ?? "unknown error")")
        XCTAssertFalse(result.output.isEmpty, "MLX should return non-empty output")
    }

    func testExtractResponseFromTypicalOutput() async {
        // The response text sits between two "==========" markers.
        let typicalOutput = """
        Loading model from mlx-community/Qwen2.5-1.5B-Instruct-4bit
        ==========
        4
        ==========
        Prompt: 10 tokens, 25.5 tokens-per-sec
        Generation: 1 tokens, 15.2 tokens-per-sec
        """
        let extracted = MLXProvider.shared.extractResponseForTesting(from: typicalOutput)
        XCTAssertEqual(extracted, "4")
    }

    func testExtractResponseNoMarkers() async {
        // No markers: fall back to trimmed raw output.
        let output = "just some text\n"
        let extracted = MLXProvider.shared.extractResponseForTesting(from: output)
        XCTAssertEqual(extracted, "just some text")
    }

    func testExtractResponseEmptyBetweenMarkers() async {
        let output = "==========\n\n=========="
        let extracted = MLXProvider.shared.extractResponseForTesting(from: output)
        XCTAssertEqual(extracted, "")
    }

    func testDefaultModelIsStable() {
        // Pin the default model so model-selection regressions are caught.
        XCTAssertEqual(
            MLXProvider.defaultModel,
            "mlx-community/Qwen2.5-1.5B-Instruct-4bit"
        )
    }

    func testAvailabilityCheckDoesNotCrash() async {
        // Smoke test: the async property returns a Bool without throwing.
        let _: Bool = await MLXProvider.shared.isAvailable
    }
}
