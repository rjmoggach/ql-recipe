import XCTest
@testable import RecipeKit

final class RecipeRendererTests: XCTestCase {

    private let saved = """
    {
      "asset": "house", "kind": "driveway", "candidate": "driveway_01",
      "model": "uni-1-max", "status": "saved", "version": "v001",
      "note": "See the driveway.",
      "fal_endpoint": "luma/agent/uni-1/v1/text-to-image",
      "request_id": "019f-abc",
      "input": {"prompt": "A mid-century house at noon", "aspect_ratio": "3:2", "format": "png",
                "references": [{"url": "https://fal.media/ref1.png"}]},
      "identity_ref": ["genai/assets/ref.png"],
      "lineage": [
        {"parent": "ref.png", "endpoint": "e1", "request_id": "r1", "result_url": "https://fal.media/a.png"},
        {"parent": "a.png", "endpoint": "e2", "request_id": "r2", "result_url": "https://fal.media/b.png"}
      ],
      "pipeline": "direct fal-client",
      "cost_estimate": 0.04,
      "result_url": "https://fal.media/out.png",
      "submitted_at": "2026-07-15T15:56:19Z",
      "rendered_at": "2026-07-15T15:58:31Z",
      "custom_key": {"x": 1}
    }
    """

    func testPromptIsFrontAndCenter() {
        let html = RecipeRenderer.renderHTML(recipeText: saved, title: "driveway_01_v001.recipe")
        XCTAssertTrue(html.contains(#"class="prompt""#))
        XCTAssertTrue(html.contains("A mid-century house at noon"))
        // Prompt section appears before the metadata definition lists.
        let promptIdx = html.range(of: #"class="prompt""#)!.lowerBound
        let metaIdx = html.range(of: "<dl")!.lowerBound
        XCTAssertLessThan(promptIdx, metaIdx)
    }

    func testHeaderBadgeAndChips() {
        let html = RecipeRenderer.renderHTML(recipeText: saved, title: "driveway_01_v001.recipe")
        XCTAssertTrue(html.contains("badge--saved"))
        XCTAssertTrue(html.contains("driveway_01"))   // candidate chip
        XCTAssertTrue(html.contains("uni-1-max"))     // model chip
    }

    func testMetadataDefinitionList() {
        let html = RecipeRenderer.renderHTML(recipeText: saved, title: "t")
        XCTAssertTrue(html.contains("<dl"))
        XCTAssertTrue(html.contains("019f-abc"))                       // request_id
        XCTAssertTrue(html.contains("luma/agent/uni-1/v1/text-to-image"))
        XCTAssertTrue(html.contains("$0.0400"))                        // cost formatting
        XCTAssertTrue(html.contains("Jul 15, 2026"))                   // date formatting
        XCTAssertTrue(html.contains("https://fal.media/out.png"))
    }

    func testLineageHopsInOrder() {
        let html = RecipeRenderer.renderHTML(recipeText: saved, title: "t")
        let e1 = html.range(of: ">e1<")!.lowerBound
        let e2 = html.range(of: ">e2<")!.lowerBound
        XCTAssertLessThan(e1, e2)
    }

    func testUnknownKeysSurfaceInOtherFields() {
        let html = RecipeRenderer.renderHTML(recipeText: saved, title: "t")
        XCTAssertTrue(html.contains("custom_key"))
    }

    func testInFlightBadgeAndMissingPrompt() {
        let html = RecipeRenderer.renderHTML(
            recipeText: #"{"status":"in_flight","request_id":"r-9"}"#, title: "t")
        XCTAssertTrue(html.contains("badge--pending"))
        XCTAssertTrue(html.contains("No prompt recorded"))
    }

    func testInFlightOperationalKeysSurface() {
        let html = RecipeRenderer.renderHTML(
            recipeText: #"{"status":"in_flight","base_id":"fal-ai/model","status_url":"https://queue.fal.run/s","response_url":"https://queue.fal.run/r"}"#, title: "t")
        XCTAssertTrue(html.contains("fal-ai/model"))
        XCTAssertTrue(html.contains("https://queue.fal.run/s"))
        XCTAssertTrue(html.contains("https://queue.fal.run/r"))
    }

    func testEscapesHTMLInValues() {
        let html = RecipeRenderer.renderHTML(
            recipeText: #"{"input":{"prompt":"<script>alert(1)</script>"}}"#, title: "t")
        XCTAssertFalse(html.contains("<script>alert(1)"))
        XCTAssertTrue(html.contains("&lt;script&gt;"))
    }

    func testInvalidJSONFallsBackToRawTextView() {
        let html = RecipeRenderer.renderHTML(recipeText: "oops { not json", title: "broken.recipe")
        XCTAssertTrue(html.contains("error-banner"))
        XCTAssertTrue(html.contains("oops { not json"))
    }

    func testDarkModeCSSPresent() {
        let html = RecipeRenderer.renderHTML(recipeText: "{}", title: "t")
        XCTAssertTrue(html.contains("prefers-color-scheme: dark"))
    }

    func testTypeMismatchedFieldsSurfaceInOtherFields() {
        let html = RecipeRenderer.renderHTML(
            recipeText: #"{"lineage":"oops","note":{"a":1},"status":123,"input":"raw-input"}"#, title: "t")
        XCTAssertTrue(html.contains("oops"))
        XCTAssertTrue(html.contains("raw-input"))
        XCTAssertTrue(html.contains("status"))   // key surfaces even though badge can't render 123
        XCTAssertTrue(html.contains("123"))
        XCTAssertTrue(html.contains("note"))
    }

    func testMixedTypeLineageSurfacesRawInsteadOfPartialTrail() {
        let html = RecipeRenderer.renderHTML(
            recipeText: #"{"lineage":[{"endpoint":"e1"},"stray-string"]}"#, title: "t")
        XCTAssertTrue(html.contains("stray-string"))   // nothing dropped
    }

    func testHTTPURLsAreClickableLinks() {
        let html = RecipeRenderer.renderHTML(
            recipeText: #"{"result_url":"https://fal.media/out.png","identity_ref":["genai/assets/ref.png"]}"#,
            title: "t")
        XCTAssertTrue(html.contains(#"<a class="url" href="https://fal.media/out.png">"#))
        XCTAssertFalse(html.contains(#"href="genai/assets/ref.png""#))   // local paths stay plain code
    }

    func testNonHTTPSchemesAreNotLinkified() {
        let html = RecipeRenderer.renderHTML(
            recipeText: #"{"result_url":"javascript:alert(1)"}"#, title: "t")
        XCTAssertFalse(html.contains("<a "))
        XCTAssertTrue(html.contains("javascript:alert(1)"))   // still shown, just inert
    }

    func testLineageAndOtherFieldURLsAreClickable() {
        let html = RecipeRenderer.renderHTML(
            recipeText: #"{"lineage":[{"result_url":"https://fal.media/a.png"}],"status_url":"https://queue.fal.run/s"}"#,
            title: "t")
        XCTAssertTrue(html.contains(#"href="https://fal.media/a.png""#))
        XCTAssertTrue(html.contains(#"href="https://queue.fal.run/s""#))
    }
}
