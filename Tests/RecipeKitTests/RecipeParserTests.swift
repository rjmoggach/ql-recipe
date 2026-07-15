import XCTest
@testable import RecipeKit

final class RecipeParserTests: XCTestCase {

    func testParsesObjectAndReadsPromptFromInput() throws {
        let recipe = try RecipeParser.parse(#"{"status":"saved","input":{"prompt":"a red door"}}"#)
        XCTAssertEqual(recipe.prompt, "a red door")
        XCTAssertEqual(recipe.status, "saved")
    }

    func testPromptFallsBackToTopLevelPromptThenBrief() throws {
        XCTAssertEqual(try RecipeParser.parse(#"{"prompt":"top"}"#).prompt, "top")
        XCTAssertEqual(try RecipeParser.parse(#"{"brief":"the brief"}"#).prompt, "the brief")
        XCTAssertEqual(try RecipeParser.parse(#"{"input":{"prompt":"inner"},"prompt":"top"}"#).prompt, "inner")
        XCTAssertNil(try RecipeParser.parse(#"{"status":"saved"}"#).prompt)
    }

    func testLineageAndStringAccessors() throws {
        let recipe = try RecipeParser.parse(
            #"{"lineage":[{"endpoint":"e1"},{"endpoint":"e2"}],"pipeline":"direct fal-client"}"#)
        XCTAssertEqual(recipe.lineage.count, 2)
        XCTAssertEqual(recipe.lineage[1]["endpoint"] as? String, "e2")
        XCTAssertEqual(recipe.string("pipeline"), "direct fal-client")
        XCTAssertNil(recipe.string("missing"))
    }

    func testInvalidJSONThrowsInvalidJSON() {
        XCTAssertThrowsError(try RecipeParser.parse("not json {")) { error in
            guard case RecipeParseError.invalidJSON = error else {
                return XCTFail("expected .invalidJSON, got \(error)")
            }
        }
    }

    func testNonObjectJSONThrowsNotAnObject() {
        XCTAssertThrowsError(try RecipeParser.parse("[1,2,3]")) { error in
            guard case RecipeParseError.notAnObject = error else {
                return XCTFail("expected .notAnObject, got \(error)")
            }
        }
    }
}
