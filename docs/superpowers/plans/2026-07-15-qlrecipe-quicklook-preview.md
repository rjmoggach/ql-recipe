# QLRecipe Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A macOS Quick Look extension that previews `.recipe` JSON sidecar files (the generative-cinema render-provenance format) with the prompt front and center and all metadata in a styled definition list.

**Architecture:** Mirrors `/Users/rob/Code/ql-fountain` exactly: a `RecipeKit` framework (parser + HTML renderer, CSS embedded as a Swift string), a `QLRecipeExtension` Quick Look app-extension that renders the file to HTML in a WKWebView, and a `QLRecipe` host app whose installation registers the exported `tv.dashing.recipe` UTI. Built with a manual `swiftc` + `codesign` script (no xcodebuild dependency); unit tests run via SwiftPM (`swift test`).

**Tech Stack:** Swift 5 (compiled with `-swift-version 5`), Foundation/JSONSerialization, WebKit/Quartz (QuickLookUI), SwiftUI host app, XCTest via SwiftPM, xcodegen-style `project.yml` kept for parity, bash build/install scripts.

## Global Constraints

- Project root: `/Users/rob/Code/ql-recipe` (currently empty; `git init` in Task 1).
- Bundle prefix `tv.dashing`; bundles: `tv.dashing.QLRecipe`, `tv.dashing.QLRecipe.extension`, `tv.dashing.RecipeKit`.
- Exported UTI: `tv.dashing.recipe`, file extension `recipe`, conforms to `public.json` and `public.plain-text`.
- Deployment target macOS **13.0**, arch `arm64-apple-macos13.0`, `-swift-version 5`.
- MARKETING_VERSION `1.0`, CURRENT_PROJECT_VERSION `1`.
- Ad-hoc code signing (`codesign --sign -`), sandboxed, **no app group** (no shared settings in v1).
- No JavaScript in previews; all HTML values escaped; CSS supports light + dark via `prefers-color-scheme`.
- Reference project (read freely for patterns): `/Users/rob/Code/ql-fountain`.
- Format authority: `/Users/rob/Code/generative-cinema/context/guide-execution.md` §6, and `skills/render/scripts/render.py` (`inflight_trace()`, `finish()`).
- Commit after every task with a conventional-commit message.

### .recipe format summary (from generative-cinema)

Plain JSON object, one per rendered output, same stem as the output file. Known top-level keys (all optional — the renderer must tolerate any subset):

- Authored pre-render: `asset`, `kind`, `candidate`, `brief`, `note`, `model`, `aspect_ratio`
- Render provenance: `status` (`saved` | `in_flight` | `submitted` | `failed`), `request_id`, `input` (the full payload sent to the model — usually contains `prompt`, `model`, `format`, `aspect_ratio`, `seed`, `references: [{url}]`), `fal_endpoint` or `endpoint`, `pipeline`, `version`, `result_url`, `identity_ref` (array of local paths), `identity_ref_url`, `derived_from`, `lineage` (array of hops `{parent, endpoint, request_id, result_url}`), `context_versions` ({path: sha16}), `cost_estimate`, `cost`, `submitted_at`, `rendered_at` (both `%Y-%m-%dT%H:%M:%SZ`)
- In-flight only: `provider`, `backend`, `base_id`, `status_url`, `response_url`, `ref`, `last_status`, `last_polled_at`

Prompt resolution order: `input.prompt` → top-level `prompt` → `brief`. Unknown keys must still be displayed (an "Other fields" group), never dropped.

---

### Task 1: Project scaffolding + RecipeKit parser (TDD)

**Files:**
- Create: `/Users/rob/Code/ql-recipe/.gitignore`
- Create: `/Users/rob/Code/ql-recipe/LICENSE` (copy of `/Users/rob/Code/ql-fountain/LICENSE` with "QLFountain" → "QLRecipe" if the name appears)
- Create: `/Users/rob/Code/ql-recipe/Package.swift`
- Create: `/Users/rob/Code/ql-recipe/Sources/RecipeKit/RecipeModel.swift`
- Create: `/Users/rob/Code/ql-recipe/Sources/RecipeKit/RecipeParser.swift`
- Create: `/Users/rob/Code/ql-recipe/Sources/RecipeKit/Resources/sample.recipe`
- Test: `/Users/rob/Code/ql-recipe/Tests/RecipeKitTests/RecipeParserTests.swift`

**Interfaces:**
- Produces: `Recipe` struct (`fields: [String: Any]`, `input: [String: Any]`, `prompt: String?`, `status: String?`, `note: String?`, `lineage: [[String: Any]]`, `string(_ key:) -> String?`), `RecipeParser.parse(_ text: String) throws -> Recipe`, `RecipeParseError.invalidJSON(String)` / `.notAnObject`. Task 2's renderer consumes exactly these.

- [ ] **Step 1: git init + scaffolding**

```bash
cd /Users/rob/Code/ql-recipe && git init -b main
mkdir -p Sources/RecipeKit/Resources Sources/QLRecipeExtension Sources/QLRecipe Tests/RecipeKitTests docs
cp /Users/rob/Code/ql-fountain/LICENSE LICENSE   # then edit name if needed
```

`.gitignore`:

```gitignore
build/
.build/
.DS_Store
xcuserdata/
*.xcworkspace
```

`Package.swift`:

```swift
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RecipeKit",
    platforms: [.macOS(.v13)],
    products: [.library(name: "RecipeKit", targets: ["RecipeKit"])],
    targets: [
        .target(name: "RecipeKit", path: "Sources/RecipeKit", exclude: ["Resources"]),
        .testTarget(name: "RecipeKitTests", dependencies: ["RecipeKit"], path: "Tests/RecipeKitTests"),
    ]
)
```

`Sources/RecipeKit/Resources/sample.recipe` (used by the host app's live preview and as human-readable documentation of the format; keep valid JSON):

```json
{
  "asset": "neutra_style_house_and_pool",
  "kind": "driveway_side",
  "candidate": "driveway_01",
  "model": "uni-1-max",
  "note": "See the driveway on the other side of the house, pool in the distance.",
  "status": "saved",
  "fal_endpoint": "luma/agent/uni-1/v1/text-to-image",
  "request_id": "019f667e-46be-7543-a55d-532e3018763a",
  "version": "v001",
  "input": {
    "model": "uni-1-max",
    "format": "png",
    "prompt": "Use IMAGE1 (a single-storey mid-century glass-and-steel Hollywood Hills house with a low flat roof, deep eaves, stone chimney, cool aqua pool, chaparral hillside, flat bleached sun) as a STYLE, MATERIAL and COLOR PALETTE reference. Generate the ENTRY / DRIVEWAY side of this SAME house — the street-approach elevation, the OPPOSITE side from the pool. Flat hot sourceless bleached midday daylight, no lens flare, 35mm grain. Full natural color.",
    "aspect_ratio": "3:2",
    "references": [
      { "url": "https://v3b.fal.media/files/b/example/reference_01.png" }
    ]
  },
  "identity_ref": ["genai/assets/set/neutra_style_house_and_pool/scout/r9clean_02.png"],
  "lineage": [
    {
      "parent": "genai/assets/set/neutra_style_house_and_pool/scout/r9clean_02.png",
      "endpoint": "luma/agent/uni-1/v1/text-to-image",
      "request_id": "019f667e-46be-7543-a55d-532e3018763a",
      "result_url": "https://v3b.fal.media/files/b/example/output_01.png"
    }
  ],
  "pipeline": "direct fal-client; key from ~/.generative-wrangler/env",
  "cost_estimate": 0.04,
  "result_url": "https://v3b.fal.media/files/b/example/output_01.png",
  "submitted_at": "2026-07-15T15:56:19Z",
  "rendered_at": "2026-07-15T15:58:31Z"
}
```

- [ ] **Step 2: Write the failing tests**

`Tests/RecipeKitTests/RecipeParserTests.swift`:

```swift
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
```

- [ ] **Step 3: Run tests, verify they fail**

Run: `cd /Users/rob/Code/ql-recipe && swift test 2>&1 | tail -5`
Expected: compile error — `RecipeParser` not defined.

- [ ] **Step 4: Implement model + parser**

`Sources/RecipeKit/RecipeModel.swift`:

```swift
//
//  RecipeModel.swift
//  RecipeKit
//
//  A parsed .recipe sidecar: the raw JSON object plus typed accessors for the
//  known generative-cinema provenance fields. Unknown keys stay in `fields` so
//  the renderer can surface them — a recipe never hides data it carries.
//

import Foundation

public struct Recipe {
    public let fields: [String: Any]

    public init(fields: [String: Any]) {
        self.fields = fields
    }

    /// The model input payload as submitted (usually holds prompt/seed/refs).
    public var input: [String: Any] {
        fields["input"] as? [String: Any] ?? [:]
    }

    /// The prompt, wherever the recipe recorded it: the submitted input's
    /// prompt, else a top-level prompt, else the pre-render `brief`.
    public var prompt: String? {
        (input["prompt"] as? String) ?? (fields["prompt"] as? String) ?? (fields["brief"] as? String)
    }

    public var status: String? { fields["status"] as? String }
    public var note: String? { fields["note"] as? String }

    /// Cross-model lineage hops, oldest first.
    public var lineage: [[String: Any]] {
        fields["lineage"] as? [[String: Any]] ?? []
    }

    public func string(_ key: String) -> String? {
        fields[key] as? String
    }
}
```

`Sources/RecipeKit/RecipeParser.swift`:

```swift
//
//  RecipeParser.swift
//  RecipeKit
//

import Foundation

public enum RecipeParseError: Error {
    case invalidJSON(String)
    case notAnObject
}

public enum RecipeParser {
    /// Parse the text of a .recipe file. Recipes are "plain JSON-ish, one per
    /// output" — in practice valid JSON objects; anything else is an error the
    /// preview downgrades to a raw-text view.
    public static func parse(_ text: String) throws -> Recipe {
        let obj: Any
        do {
            obj = try JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed])
        } catch {
            throw RecipeParseError.invalidJSON(error.localizedDescription)
        }
        guard let dict = obj as? [String: Any] else {
            throw RecipeParseError.notAnObject
        }
        return Recipe(fields: dict)
    }
}
```

- [ ] **Step 5: Run tests, verify pass**

Run: `cd /Users/rob/Code/ql-recipe && swift test 2>&1 | tail -5`
Expected: `Test Suite 'All tests' passed` (5 tests).

- [ ] **Step 6: Commit**

```bash
cd /Users/rob/Code/ql-recipe && git add -A && git commit -m "feat: scaffold RecipeKit package with .recipe parser"
```

---

### Task 2: RecipeKit HTML renderer + embedded CSS (TDD)

**Files:**
- Create: `/Users/rob/Code/ql-recipe/Sources/RecipeKit/RecipeRenderer.swift`
- Create: `/Users/rob/Code/ql-recipe/Sources/RecipeKit/RecipeCSS.swift`
- Test: `/Users/rob/Code/ql-recipe/Tests/RecipeKitTests/RecipeRendererTests.swift`

**Interfaces:**
- Consumes: `RecipeParser.parse(_:)`, `Recipe` (Task 1).
- Produces: `RecipeRenderer.renderHTML(recipeText: String, title: String) -> String` — the ONLY entry point the extension and host app call. Never throws: parse failures render an error banner + escaped raw text. Also `RecipeRenderer.escape(_ s: String) -> String` (internal, tested via output).

**Design (the deliverable the user asked for):**
- Prompt **front and center**: a hero `<section class="prompt">` right under a slim header — large `ui-serif` type. If no prompt anywhere: muted "No prompt recorded".
- Header: file title, colored status badge (`saved` green / `in_flight` + `submitted` amber / `failed` red / other gray), chips for `kind`, `candidate`, `asset`, model (top-level `model` else `input.model`), `version`.
- `note` as a callout under the prompt.
- Metadata in styled `<dl>` groups (two-column grid, small-caps muted `dt`, `ui-monospace` for ids/urls/paths): **Generation** (model, endpoint = `fal_endpoint` else `endpoint`, request_id, seed, aspect ratio = `input.aspect_ratio` else top-level, format, pipeline, provider, backend, version), **Files & references** (result_url, identity_ref list, identity_ref_url list, input.references urls, derived_from, ref), **Cost & time** (cost, cost_estimate as `$%.4f`, submitted_at / rendered_at / last_polled_at reformatted from `%Y-%m-%dT%H:%M:%SZ` to e.g. `Jul 15, 2026 · 15:56 UTC`, last_status), **Lineage** (ordered hop list: n. parent → endpoint, request_id, result_url), **Context versions** (path: sha rows), **Other fields** (every top-level key not consumed above, value as compact JSON; ditto leftover `input` keys prefixed `input.`).
- URLs render as `<code class="url">` text (no anchors — JS-less Quick Look).
- Everything escaped via `escape()` (`&`, `<`, `>`, `"`).

- [ ] **Step 1: Write the failing tests**

`Tests/RecipeKitTests/RecipeRendererTests.swift`:

```swift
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
}
```

- [ ] **Step 2: Run tests, verify they fail**

Run: `cd /Users/rob/Code/ql-recipe && swift test 2>&1 | tail -5`
Expected: compile error — `RecipeRenderer` not defined.

- [ ] **Step 3: Implement renderer**

`Sources/RecipeKit/RecipeCSS.swift` — embed the stylesheet as a static string (embedding avoids Bundle.module vs framework-bundle divergence between SwiftPM tests and the manual framework build):

```swift
//
//  RecipeCSS.swift
//  RecipeKit
//

enum RecipeCSS {
    static let css = """
    :root {
      color-scheme: light dark;
      --bg: #faf9f7; --fg: #1c1b1a; --muted: #6e6a64; --line: #e4e1db;
      --card: #ffffff; --chip: #efece7; --code: #f2efe9;
      --saved: #1a7f43; --saved-bg: #e3f3e9;
      --pending: #9a6b00; --pending-bg: #fbf0d7;
      --failed: #b3261e; --failed-bg: #fbe3e1;
      --neutral: #5c5852; --neutral-bg: #ecebe8;
    }
    @media (prefers-color-scheme: dark) {
      :root {
        --bg: #1e1d1b; --fg: #ece9e4; --muted: #a09b93; --line: #38352f;
        --card: #262521; --chip: #33312c; --code: #2d2b26;
        --saved: #6fd39a; --saved-bg: #1d3427;
        --pending: #e8b64c; --pending-bg: #3a2f16;
        --failed: #f2867e; --failed-bg: #42221f;
        --neutral: #b5b0a8; --neutral-bg: #33312c;
      }
    }
    * { box-sizing: border-box; }
    html, body { margin: 0; padding: 0; }
    body {
      background: var(--bg); color: var(--fg);
      font: 13px/1.5 -apple-system, system-ui, sans-serif;
      padding: 28px 32px 48px;
      -webkit-text-size-adjust: 100%;
    }
    .sheet { max-width: 760px; margin: 0 auto; }
    header.top { display: flex; flex-wrap: wrap; align-items: baseline; gap: 10px; margin-bottom: 6px; }
    header.top h1 { font-size: 15px; font-weight: 600; margin: 0; word-break: break-all; }
    .badge {
      font-size: 10px; font-weight: 700; letter-spacing: 0.08em; text-transform: uppercase;
      padding: 2px 8px; border-radius: 99px;
    }
    .badge--saved   { color: var(--saved);   background: var(--saved-bg); }
    .badge--pending { color: var(--pending); background: var(--pending-bg); }
    .badge--failed  { color: var(--failed);  background: var(--failed-bg); }
    .badge--neutral { color: var(--neutral); background: var(--neutral-bg); }
    .chips { display: flex; flex-wrap: wrap; gap: 6px; margin: 0 0 22px; }
    .chip {
      font-size: 11px; color: var(--muted); background: var(--chip);
      padding: 2px 9px; border-radius: 99px;
    }
    .chip b { color: var(--fg); font-weight: 600; }
    section.prompt { margin: 0 0 10px; }
    section.prompt .label, section.meta h2, section.lineage h2 {
      font-size: 10px; font-weight: 700; letter-spacing: 0.14em; text-transform: uppercase;
      color: var(--muted); margin: 0 0 8px;
    }
    section.prompt .text {
      font-family: ui-serif, "New York", Georgia, serif;
      font-size: 19px; line-height: 1.55; letter-spacing: 0.01em;
      background: var(--card); border: 1px solid var(--line); border-radius: 12px;
      padding: 20px 24px; white-space: pre-wrap;
    }
    section.prompt .text.empty { color: var(--muted); font-style: italic; font-size: 15px; }
    .note {
      margin: 12px 0 0; padding: 10px 16px; font-size: 13px;
      border-left: 3px solid var(--pending); background: var(--pending-bg);
      border-radius: 0 8px 8px 0;
    }
    section.meta, section.lineage { margin-top: 26px; }
    dl { margin: 0; border-top: 1px solid var(--line); }
    dl .row {
      display: grid; grid-template-columns: 168px 1fr; gap: 14px;
      padding: 7px 2px; border-bottom: 1px solid var(--line);
    }
    dt {
      font-size: 11px; font-weight: 600; letter-spacing: 0.04em;
      text-transform: uppercase; color: var(--muted); padding-top: 2px;
    }
    dd { margin: 0; min-width: 0; overflow-wrap: anywhere; }
    code, .url {
      font-family: ui-monospace, "SF Mono", Menlo, monospace; font-size: 12px;
      background: var(--code); padding: 1px 5px; border-radius: 4px;
    }
    dd .list { display: flex; flex-direction: column; gap: 3px; }
    ol.lineage { margin: 0; padding: 0 0 0 2px; list-style: none; counter-reset: hop; }
    ol.lineage li {
      counter-increment: hop; position: relative; padding: 8px 12px 8px 34px; margin-bottom: 6px;
      background: var(--card); border: 1px solid var(--line); border-radius: 8px; font-size: 12px;
    }
    ol.lineage li::before {
      content: counter(hop); position: absolute; left: 10px; top: 9px;
      width: 16px; height: 16px; border-radius: 99px; background: var(--chip);
      color: var(--muted); font-size: 10px; font-weight: 700;
      display: flex; align-items: center; justify-content: center;
    }
    ol.lineage .hop-line { display: block; overflow-wrap: anywhere; }
    ol.lineage .hop-line b { font-weight: 600; color: var(--muted); font-size: 10px;
      text-transform: uppercase; letter-spacing: 0.06em; margin-right: 6px; }
    .error-banner {
      margin: 0 0 16px; padding: 12px 16px; border-radius: 8px;
      color: var(--failed); background: var(--failed-bg); font-weight: 600;
    }
    pre.raw {
      background: var(--code); border: 1px solid var(--line); border-radius: 8px;
      padding: 16px; white-space: pre-wrap; overflow-wrap: anywhere;
      font-family: ui-monospace, "SF Mono", Menlo, monospace; font-size: 12px;
    }
    """
}
```

`Sources/RecipeKit/RecipeRenderer.swift`:

```swift
//
//  RecipeRenderer.swift
//  RecipeKit
//
//  Renders a .recipe sidecar to preview HTML: the prompt as the hero element,
//  provenance metadata in grouped definition lists, lineage as an ordered hop
//  trail. Parse failures degrade to an error banner over the raw text — a
//  recipe is never previewed as a blank page.
//

import Foundation

public enum RecipeRenderer {

    // Top-level keys given dedicated placement; everything else lands in "Other fields".
    private static let consumedKeys: Set<String> = [
        "asset", "kind", "candidate", "brief", "note", "model", "status", "version",
        "prompt", "input", "fal_endpoint", "endpoint", "request_id", "pipeline",
        "provider", "backend", "seed", "aspect_ratio", "format",
        "result_url", "identity_ref", "identity_ref_url", "ref", "derived_from",
        "lineage", "context_versions", "cost", "cost_estimate",
        "submitted_at", "rendered_at", "last_status", "last_polled_at",
        "base_id", "status_url", "response_url",
    ]
    private static let consumedInputKeys: Set<String> = [
        "prompt", "model", "aspect_ratio", "format", "seed", "references",
    ]

    public static func renderHTML(recipeText: String, title: String) -> String {
        do {
            let recipe = try RecipeParser.parse(recipeText)
            return page(title: title, body: body(recipe: recipe, title: title))
        } catch {
            let message: String
            switch error {
            case RecipeParseError.notAnObject:
                message = "Not a recipe object — the file parses as JSON but is not a {…} object."
            case RecipeParseError.invalidJSON(let detail):
                message = "Not valid JSON — \(detail)"
            default:
                message = "Could not read this recipe."
            }
            let body = """
            <header class="top"><h1>\(escape(title))</h1></header>
            <div class="error-banner">\(escape(message))</div>
            <pre class="raw">\(escape(recipeText))</pre>
            """
            return page(title: title, body: body)
        }
    }

    // MARK: - Page assembly

    private static func page(title: String, body: String) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <title>\(escape(title))</title>
        <style>\(RecipeCSS.css)</style>
        </head>
        <body><div class="sheet">
        \(body)
        </div></body>
        </html>
        """
    }

    private static func body(recipe: Recipe, title: String) -> String {
        var out: [String] = []
        out.append(header(recipe: recipe, title: title))
        out.append(promptSection(recipe: recipe))
        if let note = recipe.note, !note.isEmpty {
            out.append("<div class=\"note\">\(escape(note))</div>")
        }
        out.append(metaSection("Generation", generationRows(recipe)))
        out.append(metaSection("Files &amp; references", fileRows(recipe)))
        out.append(metaSection("Cost &amp; time", costTimeRows(recipe)))
        out.append(lineageSection(recipe))
        out.append(metaSection("Context versions", contextVersionRows(recipe)))
        out.append(metaSection("Other fields", otherRows(recipe)))
        return out.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private static func header(recipe: Recipe, title: String) -> String {
        var h = "<header class=\"top\"><h1>\(escape(title))</h1>"
        if let status = recipe.status {
            h += "<span class=\"badge badge--\(badgeClass(status))\">\(escape(status.replacingOccurrences(of: "_", with: " ")))</span>"
        }
        h += "</header>"

        var chips: [String] = []
        func chip(_ label: String, _ value: String?) {
            guard let value, !value.isEmpty else { return }
            chips.append("<span class=\"chip\">\(escape(label)) <b>\(escape(value))</b></span>")
        }
        chip("asset", recipe.string("asset"))
        chip("kind", recipe.string("kind"))
        chip("candidate", recipe.string("candidate"))
        chip("model", recipe.string("model") ?? recipe.input["model"] as? String)
        chip("version", recipe.string("version"))
        if !chips.isEmpty {
            h += "\n<div class=\"chips\">\(chips.joined())</div>"
        }
        return h
    }

    private static func badgeClass(_ status: String) -> String {
        switch status {
        case "saved": return "saved"
        case "in_flight", "submitted": return "pending"
        case "failed": return "failed"
        default: return "neutral"
        }
    }

    private static func promptSection(recipe: Recipe) -> String {
        let inner: String
        if let prompt = recipe.prompt, !prompt.isEmpty {
            inner = "<div class=\"text\">\(escape(prompt))</div>"
        } else {
            inner = "<div class=\"text empty\">No prompt recorded</div>"
        }
        return "<section class=\"prompt\"><div class=\"label\">Prompt</div>\(inner)</section>"
    }

    // MARK: - Metadata groups

    private static func metaSection(_ heading: String, _ rows: [String]) -> String {
        guard !rows.isEmpty else { return "" }
        return "<section class=\"meta\"><h2>\(heading)</h2><dl>\(rows.joined())</dl></section>"
    }

    private static func row(_ label: String, _ valueHTML: String) -> String {
        "<div class=\"row\"><dt>\(escape(label))</dt><dd>\(valueHTML)</dd></div>"
    }

    private static func generationRows(_ r: Recipe) -> [String] {
        var rows: [String] = []
        if let model = r.string("model") ?? r.input["model"] as? String { rows.append(row("Model", escape(model))) }
        if let endpoint = r.string("fal_endpoint") ?? r.string("endpoint") { rows.append(row("Endpoint", code(endpoint))) }
        if let id = r.string("request_id") { rows.append(row("Request ID", code(id))) }
        if let seed = r.input["seed"] ?? r.fields["seed"] { rows.append(row("Seed", code(stringify(seed)))) }
        if let ar = r.input["aspect_ratio"] as? String ?? r.string("aspect_ratio") { rows.append(row("Aspect ratio", escape(ar))) }
        if let fmt = r.input["format"] as? String ?? r.string("format") { rows.append(row("Format", escape(fmt))) }
        if let pipeline = r.string("pipeline") { rows.append(row("Pipeline", escape(pipeline))) }
        if let provider = r.string("provider") { rows.append(row("Provider", escape(provider))) }
        if let backend = r.string("backend") { rows.append(row("Backend", escape(backend))) }
        return rows
    }

    private static func fileRows(_ r: Recipe) -> [String] {
        var rows: [String] = []
        if let url = r.string("result_url") { rows.append(row("Result URL", code(url))) }
        if let refs = r.fields["identity_ref"] as? [Any], !refs.isEmpty {
            rows.append(row("Identity refs", list(refs.map { code(stringify($0)) })))
        }
        if let urls = r.fields["identity_ref_url"] as? [Any], !urls.isEmpty {
            rows.append(row("Identity ref URLs", list(urls.map { code(stringify($0)) })))
        }
        if let references = r.input["references"] as? [[String: Any]] {
            let urls = references.compactMap { $0["url"] as? String }
            if !urls.isEmpty { rows.append(row("Input references", list(urls.map { code($0) }))) }
        }
        if let refs = r.fields["ref"] as? [Any], !refs.isEmpty {
            rows.append(row("Refs", list(refs.map { code(stringify($0)) })))
        }
        if let derived = r.fields["derived_from"] { rows.append(row("Derived from", code(stringify(derived)))) }
        return rows
    }

    private static func costTimeRows(_ r: Recipe) -> [String] {
        var rows: [String] = []
        if let cost = r.fields["cost"] { rows.append(row("Cost", escape(money(cost)))) }
        if let est = r.fields["cost_estimate"] { rows.append(row("Cost estimate", escape(money(est)))) }
        if let t = r.string("submitted_at") { rows.append(row("Submitted", escape(prettyDate(t)))) }
        if let t = r.string("rendered_at") { rows.append(row("Rendered", escape(prettyDate(t)))) }
        if let t = r.string("last_polled_at") { rows.append(row("Last polled", escape(prettyDate(t)))) }
        if let s = r.string("last_status") { rows.append(row("Last status", escape(s))) }
        return rows
    }

    private static func lineageSection(_ r: Recipe) -> String {
        let hops = r.lineage
        guard !hops.isEmpty else { return "" }
        let items = hops.map { hop -> String in
            var lines: [String] = []
            if let parent = hop["parent"] { lines.append("<span class=\"hop-line\"><b>parent</b><code>\(escape(stringify(parent)))</code></span>") }
            if let endpoint = hop["endpoint"] as? String { lines.append("<span class=\"hop-line\"><b>endpoint</b><code>\(escape(endpoint))</code></span>") }
            if let id = hop["request_id"] as? String { lines.append("<span class=\"hop-line\"><b>request</b><code>\(escape(id))</code></span>") }
            if let url = hop["result_url"] as? String { lines.append("<span class=\"hop-line\"><b>result</b><code>\(escape(url))</code></span>") }
            return "<li>\(lines.joined())</li>"
        }
        return "<section class=\"lineage\"><h2>Lineage</h2><ol class=\"lineage\">\(items.joined())</ol></section>"
    }

    private static func contextVersionRows(_ r: Recipe) -> [String] {
        guard let versions = r.fields["context_versions"] as? [String: Any] else { return [] }
        return versions.keys.sorted().map { row($0, code(stringify(versions[$0] ?? ""))) }
    }

    private static func otherRows(_ r: Recipe) -> [String] {
        var rows: [String] = []
        for key in r.fields.keys.sorted() where !consumedKeys.contains(key) {
            rows.append(row(key, code(stringify(r.fields[key] ?? ""))))
        }
        for key in r.input.keys.sorted() where !consumedInputKeys.contains(key) {
            rows.append(row("input.\(key)", code(stringify(r.input[key] ?? ""))))
        }
        return rows
    }

    // MARK: - Value formatting

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
         .replacingOccurrences(of: "<", with: "&lt;")
         .replacingOccurrences(of: ">", with: "&gt;")
         .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func code(_ s: String) -> String { "<code>\(escape(s))</code>" }

    private static func list(_ items: [String]) -> String {
        "<span class=\"list\">\(items.joined())</span>"
    }

    /// Compact display for a JSON-ish value of unknown shape.
    private static func stringify(_ value: Any) -> String {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        if JSONSerialization.isValidJSONObject(value),
           let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
           let s = String(data: data, encoding: .utf8) {
            return s
        }
        return String(describing: value)
    }

    private static func money(_ value: Any) -> String {
        if let n = value as? NSNumber { return String(format: "$%.4f", n.doubleValue) }
        return stringify(value)
    }

    /// "2026-07-15T15:56:19Z" -> "Jul 15, 2026 · 15:56 UTC" (raw string when unparseable).
    private static func prettyDate(_ raw: String) -> String {
        let inFmt = DateFormatter()
        inFmt.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
        inFmt.locale = Locale(identifier: "en_US_POSIX")
        inFmt.timeZone = TimeZone(identifier: "UTC")
        guard let date = inFmt.date(from: raw) else { return raw }
        let outFmt = DateFormatter()
        outFmt.dateFormat = "MMM d, yyyy · HH:mm 'UTC'"
        outFmt.locale = Locale(identifier: "en_US_POSIX")
        outFmt.timeZone = TimeZone(identifier: "UTC")
        return outFmt.string(from: date)
    }
}
```

- [ ] **Step 4: Run tests, verify pass**

Run: `cd /Users/rob/Code/ql-recipe && swift test 2>&1 | tail -5`
Expected: `Test Suite 'All tests' passed` (14 tests total).

- [ ] **Step 5: Visual smoke check**

Write a tiny scratch runner and eyeball the HTML output against the real sample:

```bash
cd /Users/rob/Code/ql-recipe
cat > /tmp/render_sample.swift <<'EOF'
import Foundation
import RecipeKit
let path = "/Users/rob/Code/ql-recipe/Sources/RecipeKit/Resources/sample.recipe"
let text = try String(contentsOfFile: path, encoding: .utf8)
print(RecipeRenderer.renderHTML(recipeText: text, title: "sample.recipe"))
EOF
swift build && xcrun swiftc -I .build/debug -L .build/debug -lRecipeKit /tmp/render_sample.swift -o /tmp/render_sample && /tmp/render_sample > /tmp/sample_preview.html
open /tmp/sample_preview.html   # optional eyeball; at minimum grep the output
grep -c "class=\"row\"" /tmp/sample_preview.html   # expect >= 10 rows
```

(If linking the scratch runner against the SPM build proves fiddly, an acceptable alternative is a temporary XCTest that writes `/tmp/sample_preview.html` — delete it before committing.)

- [ ] **Step 6: Commit**

```bash
cd /Users/rob/Code/ql-recipe && git add -A && git commit -m "feat: recipe HTML renderer — hero prompt, metadata definition lists, lineage trail"
```

---

### Task 3: Quick Look extension + host app sources

**Files:**
- Create: `/Users/rob/Code/ql-recipe/Sources/QLRecipeExtension/PreviewViewController.swift`
- Create: `/Users/rob/Code/ql-recipe/Sources/QLRecipeExtension/Info.plist`
- Create: `/Users/rob/Code/ql-recipe/Sources/QLRecipeExtension/QLRecipeExtension.entitlements`
- Create: `/Users/rob/Code/ql-recipe/Sources/QLRecipe/QLRecipeApp.swift`
- Create: `/Users/rob/Code/ql-recipe/Sources/QLRecipe/ContentView.swift`
- Create: `/Users/rob/Code/ql-recipe/Sources/QLRecipe/Info.plist`
- Create: `/Users/rob/Code/ql-recipe/Sources/QLRecipe/QLRecipe.entitlements`

**Interfaces:**
- Consumes: `RecipeRenderer.renderHTML(recipeText:title:)` (Task 2).
- Produces: compilable extension + app sources that Task 4's build script compiles by exact path. No new public API.

- [ ] **Step 1: PreviewViewController**

Adapt `/Users/rob/Code/ql-fountain/Sources/QLFountainExtension/PreviewViewController.swift` (read it first). Full content:

```swift
//
//  PreviewViewController.swift
//  QLRecipeExtension
//
//  Quick Look preview for .recipe render-provenance sidecars. Reads the file,
//  renders it to HTML via RecipeKit, and returns it to Quick Look.
//

import Cocoa
import Quartz
@preconcurrency import WebKit
import OSLog
import RecipeKit

private let log = Logger(subsystem: "tv.dashing.QLRecipe.extension", category: "preview")

/// Web view that refuses first-responder status (Quick Look requirement).
final class PreviewWebView: WKWebView {
    override var canBecomeKeyView: Bool { false }
    override func becomeFirstResponder() -> Bool { false }
}

final class PreviewViewController: NSViewController, QLPreviewingController {

    private var webView: PreviewWebView?
    private var handler: ((Error?) -> Void)?

    override func loadView() {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.javaScriptEnabled = false // no JS in previews
        configuration.allowsAirPlayForMediaPlayback = false

        let webView = PreviewWebView(frame: .zero, configuration: configuration)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground") // let page background show

        self.webView = webView
        self.view = webView
    }

    // MARK: - Legacy path (pre-macOS 12 / non data-based)

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        do {
            self.handler = handler
            let html = try render(url: url)
            webView?.loadHTMLString(html, baseURL: nil)
        } catch {
            handler(error)
        }
    }

    // MARK: - Data-based path (macOS 12+)

    @available(macOSApplicationExtension 12.0, *)
    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let html = try render(url: request.fileURL)
        let reply = QLPreviewReply(dataOfContentType: .html,
                                   contentSize: CGSize(width: 800, height: 1000)) { _ in
            html.data(using: .utf8) ?? Data()
        }
        reply.stringEncoding = .utf8
        return reply
    }

    // MARK: - Rendering

    private func render(url: URL) throws -> String {
        let text = try readText(url: url)
        let html = RecipeRenderer.renderHTML(recipeText: text, title: url.lastPathComponent)
        log.info("rendered \(html.count, privacy: .public) chars for \(url.lastPathComponent, privacy: .public)")
        return html
    }

    private func readText(url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        if let s = String(data: data, encoding: .utf8) { return s }
        if let s = String(data: data, encoding: .isoLatin1) { return s }
        return String(decoding: data, as: UTF8.self)
    }
}

extension PreviewViewController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        handler?(nil)
        handler = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handler?(error)
        handler = nil
    }
}
```

- [ ] **Step 2: Extension Info.plist + entitlements**

`Sources/QLRecipeExtension/Info.plist` — copy `/Users/rob/Code/ql-fountain/Sources/QLFountainExtension/Info.plist` verbatim, then change exactly two values: `CFBundleDisplayName` → `QLRecipe Preview`, and the `QLSupportedContentTypes` array entry → `tv.dashing.recipe`.

`Sources/QLRecipeExtension/QLRecipeExtension.entitlements` (no app group — v1 has no shared settings):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.files.user-selected.read-only</key>
    <true/>
</dict>
</plist>
```

- [ ] **Step 3: Host app sources**

`Sources/QLRecipe/QLRecipeApp.swift`:

```swift
//
//  QLRecipeApp.swift
//  QLRecipe
//
//  Container app: shows a live sample preview and, by being installed,
//  registers the Quick Look extension and the .recipe file type.
//

import SwiftUI
import RecipeKit

@main
struct QLRecipeApp: App {
    var body: some Scene {
        Window("QLRecipe", id: "main") {
            ContentView()
                .frame(minWidth: 820, minHeight: 600)
        }
        .windowResizability(.contentMinSize)
    }
}
```

`Sources/QLRecipe/ContentView.swift`:

```swift
//
//  ContentView.swift
//  QLRecipe
//
//  Usage notes on the left, a live preview of the bundled sample.recipe on
//  the right.
//

import SwiftUI
import WebKit
import RecipeKit

struct ContentView: View {
    private var previewHTML: String {
        RecipeRenderer.renderHTML(recipeText: Self.loadSample(), title: "sample.recipe")
    }

    var body: some View {
        HSplitView {
            infoPane
                .frame(minWidth: 240, idealWidth: 280, maxWidth: 340)
            WebPreview(html: previewHTML)
                .frame(minWidth: 520)
        }
    }

    private var infoPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("QLRecipe")
                        .font(.title2.bold())
                    Text("Quick Look previews for .recipe render-provenance sidecars.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                GroupBox("How to use") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("1. Keep this app in /Applications.")
                        Text("2. Select any .recipe file in Finder.")
                        Text("3. Press the space bar.")
                    }
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }

                GroupBox("About the format") {
                    Text("A .recipe file is the JSON provenance sidecar generative-cinema writes beside every render: the prompt, model endpoint, request id, references, lineage, cost, and timestamps needed to re-derive or re-fetch the output.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(6)
                }

                Spacer(minLength: 0)
            }
            .padding(20)
        }
    }

    private static func loadSample() -> String {
        if let url = Bundle.main.url(forResource: "sample", withExtension: "recipe"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        return #"{"status": "failed", "note": "sample.recipe missing from app bundle"}"#
    }
}

/// Minimal JS-less web view for the live preview.
struct WebPreview: NSViewRepresentable {
    let html: String

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.javaScriptEnabled = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.setValue(false, forKey: "drawsBackground")
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        view.loadHTMLString(html, baseURL: nil)
    }
}
```

- [ ] **Step 4: App Info.plist + entitlements**

`Sources/QLRecipe/Info.plist` — copy `/Users/rob/Code/ql-fountain/Sources/QLFountain/Info.plist` and change: `CFBundleDisplayName` → `QLRecipe`; `NSHumanReadableCopyright` → `Quick Look previews for generative-cinema .recipe provenance sidecars.`; replace the whole `UTExportedTypeDeclarations` entry and `CFBundleDocumentTypes` entry with:

```xml
    <key>UTExportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key>
            <string>tv.dashing.recipe</string>
            <key>UTTypeDescription</key>
            <string>Render Recipe Sidecar</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.json</string>
                <string>public.plain-text</string>
            </array>
            <key>UTTypeTagSpecification</key>
            <dict>
                <key>public.filename-extension</key>
                <array>
                    <string>recipe</string>
                </array>
                <key>public.mime-type</key>
                <array>
                    <string>application/x-recipe+json</string>
                </array>
            </dict>
        </dict>
    </array>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Render Recipe Sidecar</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>tv.dashing.recipe</string>
            </array>
        </dict>
    </array>
```

`Sources/QLRecipe/QLRecipe.entitlements` — identical content to the extension's entitlements in Step 2 (sandbox + user-selected read-only, no app group).

- [ ] **Step 5: Sanity compile (sources only, no bundle yet)**

```bash
cd /Users/rob/Code/ql-recipe
swift build 2>&1 | tail -3   # RecipeKit still builds
xcrun -sdk macosx swiftc -target arm64-apple-macos13.0 -swift-version 5 -parse-as-library -typecheck \
  -I .build/debug Sources/QLRecipeExtension/PreviewViewController.swift
xcrun -sdk macosx swiftc -target arm64-apple-macos13.0 -swift-version 5 -parse-as-library -typecheck \
  -I .build/debug Sources/QLRecipe/QLRecipeApp.swift Sources/QLRecipe/ContentView.swift
```

Expected: no errors (warnings about `javaScriptEnabled` deprecation are acceptable — ql-fountain has the same).

- [ ] **Step 6: Commit**

```bash
cd /Users/rob/Code/ql-recipe && git add -A && git commit -m "feat: Quick Look extension and host app for .recipe files"
```

---

### Task 4: Build system — project.yml, build_manual.sh, install.sh; build + sign

**Files:**
- Create: `/Users/rob/Code/ql-recipe/project.yml`
- Create: `/Users/rob/Code/ql-recipe/build_manual.sh` (executable)
- Create: `/Users/rob/Code/ql-recipe/install.sh` (executable)

**Interfaces:**
- Consumes: every source file from Tasks 1–3 at its exact path.
- Produces: `build/manual/QLRecipe.app` — signed app bundle containing `Contents/Frameworks/RecipeKit.framework` and `Contents/PlugIns/QLRecipeExtension.appex`. Task 5 zips and releases exactly this.

- [ ] **Step 1: project.yml**

Copy `/Users/rob/Code/ql-fountain/project.yml` and apply: `QLFountain` → `QLRecipe`, `FountainKit` → `RecipeKit`, `tv.dashing.QLFountain` → `tv.dashing.QLRecipe`, `tv.dashing.FountainKit` → `tv.dashing.RecipeKit`, source paths `Sources/RecipeKit` (keep the `Resources/fonts` exclude removed — we have no fonts; exclude nothing), sample resource path `Sources/RecipeKit/Resources/sample.recipe`, tests path `Tests/RecipeKitTests`, test bundle id `tv.dashing.RecipeKitTests`. (Kept for xcodegen parity; the release build uses build_manual.sh.)

- [ ] **Step 2: build_manual.sh**

Full content (adapted from ql-fountain's; differences: names, no CSS/font resources — CSS is embedded in Swift — sample.recipe copied instead, RecipeKit compiled from `Sources/RecipeKit/*.swift`):

```bash
#!/bin/bash
# Manual bundle build for QLRecipe — assembles and ad-hoc-signs the app,
# framework, and Quick Look appex using swiftc + codesign directly, so it works
# even when `xcodebuild` is unavailable (e.g. Xcode/CLT version skew).
set -euo pipefail
cd "$(dirname "$0")"

TARGET="arm64-apple-macos13.0"
SWIFTC=(xcrun -sdk macosx swiftc -target "$TARGET" -swift-version 5 -O)
OUT="build/manual"
APP="$OUT/QLRecipe.app"
FW="$APP/Contents/Frameworks/RecipeKit.framework"
APPEX="$APP/Contents/PlugIns/QLRecipeExtension.appex"

rm -rf "$OUT"
mkdir -p "$OUT"

# Values used to substitute $(...) variables in the hand-written Info.plists.
subst() {
  sed -e 's/$(DEVELOPMENT_LANGUAGE)/en/g' \
      -e 's/$(EXECUTABLE_NAME)/'"$1"'/g' \
      -e 's/$(PRODUCT_NAME)/'"$1"'/g' \
      -e 's/$(PRODUCT_MODULE_NAME)/'"$2"'/g' \
      -e 's/$(PRODUCT_BUNDLE_IDENTIFIER)/'"$3"'/g' \
      -e 's/$(MARKETING_VERSION)/1.0/g' \
      -e 's/$(CURRENT_PROJECT_VERSION)/1/g' \
      -e 's/$(MACOSX_DEPLOYMENT_TARGET)/13.0/g'
}

echo "==> 1/4  RecipeKit.framework"
mkdir -p "$FW/Versions/A/Resources" "$FW/Versions/A/Modules/RecipeKit.swiftmodule"
"${SWIFTC[@]}" \
  -emit-library -o "$FW/Versions/A/RecipeKit" \
  -emit-module -emit-module-path "$FW/Versions/A/Modules/RecipeKit.swiftmodule/arm64-apple-macos.swiftmodule" \
  -module-name RecipeKit \
  -Xlinker -install_name -Xlinker "@rpath/RecipeKit.framework/Versions/A/RecipeKit" \
  Sources/RecipeKit/*.swift \
  -framework Foundation
cp Sources/RecipeKit/Resources/sample.recipe "$FW/Versions/A/Resources/"
cat > "$FW/Versions/A/Resources/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>tv.dashing.RecipeKit</string>
<key>CFBundleName</key><string>RecipeKit</string>
<key>CFBundlePackageType</key><string>FMWK</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleExecutable</key><string>RecipeKit</string>
</dict></plist>
PLIST
( cd "$FW/Versions" && ln -sf A Current )
( cd "$FW" && ln -sf Versions/Current/RecipeKit RecipeKit \
            && ln -sf Versions/Current/Resources Resources \
            && ln -sf Versions/Current/Modules Modules )

echo "==> 2/4  QLRecipeExtension.appex"
mkdir -p "$APPEX/Contents/MacOS"
"${SWIFTC[@]}" \
  -parse-as-library \
  -F "$APP/Contents/Frameworks" \
  -o "$APPEX/Contents/MacOS/QLRecipeExtension" \
  -module-name QLRecipeExtension \
  Sources/QLRecipeExtension/PreviewViewController.swift \
  -framework RecipeKit -framework Cocoa -framework WebKit -framework Quartz \
  -Xlinker -e -Xlinker _NSExtensionMain \
  -Xlinker -rpath -Xlinker "@executable_path/../../../../Frameworks" \
  -Xlinker -rpath -Xlinker "@loader_path/../../../../Frameworks"
subst QLRecipeExtension QLRecipeExtension tv.dashing.QLRecipe.extension \
  < Sources/QLRecipeExtension/Info.plist > "$APPEX/Contents/Info.plist"

echo "==> 3/4  QLRecipe.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
"${SWIFTC[@]}" \
  -parse-as-library \
  -F "$APP/Contents/Frameworks" \
  -o "$APP/Contents/MacOS/QLRecipe" \
  -module-name QLRecipe \
  Sources/QLRecipe/QLRecipeApp.swift Sources/QLRecipe/ContentView.swift \
  -framework RecipeKit -framework SwiftUI -framework AppKit -framework WebKit \
  -Xlinker -rpath -Xlinker "@executable_path/../Frameworks"
subst QLRecipe QLRecipe tv.dashing.QLRecipe \
  < Sources/QLRecipe/Info.plist > "$APP/Contents/Info.plist"
cp Sources/RecipeKit/Resources/sample.recipe "$APP/Contents/Resources/"
# PkgInfo
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> 4/4  Code signing (ad-hoc)"
codesign --force --sign - --timestamp=none "$FW"
codesign --force --sign - --timestamp=none \
  --entitlements Sources/QLRecipeExtension/QLRecipeExtension.entitlements \
  "$APPEX"
codesign --force --sign - --timestamp=none \
  --entitlements Sources/QLRecipe/QLRecipe.entitlements \
  "$APP"

echo "==> Verifying signatures"
codesign --verify --deep --strict --verbose=2 "$APP" 2>&1 | tail -3
echo "BUILT: $APP"
```

- [ ] **Step 3: install.sh**

Copy `/Users/rob/Code/ql-fountain/install.sh` and apply: `QLFountain` → `QLRecipe`, `grep -i fountain` → `grep -i recipe`, final hint line → `Try it: select any .recipe file in Finder and press the space bar.`

- [ ] **Step 4: Build and verify**

```bash
cd /Users/rob/Code/ql-recipe
chmod +x build_manual.sh install.sh
./build_manual.sh
```

Expected: ends with `BUILT: build/manual/QLRecipe.app`, codesign verify reports `valid on disk` / `satisfies its Designated Requirement`.

Then verify bundle structure:

```bash
test -f build/manual/QLRecipe.app/Contents/PlugIns/QLRecipeExtension.appex/Contents/MacOS/QLRecipeExtension && echo appex-ok
plutil -lint build/manual/QLRecipe.app/Contents/Info.plist
plutil -lint build/manual/QLRecipe.app/Contents/PlugIns/QLRecipeExtension.appex/Contents/Info.plist
/usr/libexec/PlistBuddy -c 'Print :UTExportedTypeDeclarations:0:UTTypeIdentifier' build/manual/QLRecipe.app/Contents/Info.plist   # expect tv.dashing.recipe
/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionAttributes:QLSupportedContentTypes:0' build/manual/QLRecipe.app/Contents/PlugIns/QLRecipeExtension.appex/Contents/Info.plist   # expect tv.dashing.recipe
```

- [ ] **Step 5: Commit**

```bash
cd /Users/rob/Code/ql-recipe && git add -A && git commit -m "build: manual swiftc bundle build, installer, xcodegen project spec"
```

---

### Task 5: README, first release (v1.0.0), dist artifacts

**Files:**
- Create: `/Users/rob/Code/ql-recipe/README.md`
- Create: `/Users/rob/Code/ql-recipe/dist/QLRecipe.app` (built copy) and `/Users/rob/Code/ql-recipe/dist/QLRecipe.zip`

**Interfaces:**
- Consumes: `build/manual/QLRecipe.app` (Task 4).
- Produces: tagged `v1.0.0` release commit with dist artifacts; the user installs via `./install.sh`.

- [ ] **Step 1: README.md**

Model on `/Users/rob/Code/ql-fountain/README.md` (read it for tone/structure). Must include: what `.recipe` files are (generative-cinema provenance sidecars — prompt, endpoint, request id, lineage, cost), a "What you see" section (hero prompt, status badge, chips, metadata definition lists, lineage trail, raw-text fallback), install instructions (`./install.sh`, or manual: copy `dist/QLRecipe.app` to /Applications, `qlmanage -r`), build instructions (`./build_manual.sh`, `swift test`), uninstall (`rm -rf /Applications/QLRecipe.app && qlmanage -r`), license note.

- [ ] **Step 2: Full test + build pass**

```bash
cd /Users/rob/Code/ql-recipe
swift test 2>&1 | tail -3      # all green
./build_manual.sh              # fresh signed build
```

- [ ] **Step 3: Package dist**

```bash
cd /Users/rob/Code/ql-recipe
mkdir -p dist && rm -rf dist/QLRecipe.app dist/QLRecipe.zip
cp -R build/manual/QLRecipe.app dist/QLRecipe.app
ditto -c -k --keepParent dist/QLRecipe.app dist/QLRecipe.zip
```

- [ ] **Step 4: Commit + tag**

```bash
cd /Users/rob/Code/ql-recipe
git add -A && git commit -m "release: v1.0.0 — first QLRecipe release"
git tag v1.0.0
```

- [ ] **Step 5: Smoke-test the preview pipeline locally (no install)**

```bash
cd /Users/rob/Code/ql-recipe
cp Sources/RecipeKit/Resources/sample.recipe /tmp/sample.recipe
qlmanage -p /tmp/sample.recipe >/dev/null 2>&1 || true   # will use system default until installed; OK
```

(The real end-to-end check needs `./install.sh`, which touches /Applications — leave that to the user unless they've said to install.)

---

## Verification checklist (run before telling the user to test)

1. `swift test` — all tests pass.
2. `./build_manual.sh` — completes; codesign verification passes.
3. Bundle plists lint clean; UTI + QLSupportedContentTypes both read `tv.dashing.recipe`.
4. `dist/QLRecipe.zip` exists; `git tag` lists `v1.0.0`.
5. Rendered sample HTML: prompt text present before first `<dl>`, ≥10 metadata rows, lineage list present.
