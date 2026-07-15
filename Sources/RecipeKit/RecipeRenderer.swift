//
//  RecipeRenderer.swift
//  RecipeKit
//
//  Renders a .recipe sidecar to preview HTML: the prompt as the hero element,
//  provenance metadata in grouped definition lists, lineage as an ordered hop
//  trail. Parse failures degrade to an error banner over the raw text — a
//  recipe is never previewed as a blank page.
//
//  Sections record the keys they actually render into `Consumed`; anything
//  left over — unknown keys AND known keys whose value had an unexpected JSON
//  type — lands in "Other fields", so a recipe never hides data it carries.
//

import Foundation

public enum RecipeRenderer {

    /// Keys the dedicated sections actually rendered. Tracked dynamically so a
    /// known key with a type-mismatched value still falls through to Other fields.
    private final class Consumed {
        var top = Set<String>()
        var input = Set<String>()
    }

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
        let c = Consumed()
        // `input`'s subkeys are handled individually (rendered ones marked in
        // c.input, leftovers shown as input.*); the container itself is only
        // "rendered" when it really is an object.
        if recipe.fields["input"] is [String: Any] { c.top.insert("input") }

        var out: [String] = []
        out.append(header(recipe: recipe, title: title, c: c))
        out.append(promptSection(recipe: recipe, c: c))
        if let note = recipe.note, !note.isEmpty {
            out.append("<div class=\"note\">\(escape(note))</div>")
            c.top.insert("note")
        }
        out.append(metaSection("Generation", generationRows(recipe, c)))
        out.append(metaSection("Files &amp; references", fileRows(recipe, c)))
        out.append(metaSection("Cost &amp; time", costTimeRows(recipe, c)))
        out.append(lineageSection(recipe, c))
        out.append(metaSection("Context versions", contextVersionRows(recipe, c)))
        out.append(metaSection("Other fields", otherRows(recipe, c)))
        return out.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private static func header(recipe: Recipe, title: String, c: Consumed) -> String {
        var h = "<header class=\"top\"><h1>\(escape(title))</h1>"
        if let status = recipe.status {
            h += "<span class=\"badge badge--\(badgeClass(status))\">\(escape(status.replacingOccurrences(of: "_", with: " ")))</span>"
            c.top.insert("status")
        }
        h += "</header>"

        var chips: [String] = []
        func chip(_ label: String, _ value: String?, marks: () -> Void) {
            guard let value, !value.isEmpty else { return }
            chips.append("<span class=\"chip\">\(escape(label)) <b>\(escape(value))</b></span>")
            marks()
        }
        chip("asset", recipe.string("asset")) { c.top.insert("asset") }
        chip("kind", recipe.string("kind")) { c.top.insert("kind") }
        chip("candidate", recipe.string("candidate")) { c.top.insert("candidate") }
        if let model = recipe.string("model") {
            chip("model", model) { c.top.insert("model") }
        } else {
            chip("model", recipe.input["model"] as? String) { c.input.insert("model") }
        }
        chip("version", recipe.string("version")) { c.top.insert("version") }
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

    private static func promptSection(recipe: Recipe, c: Consumed) -> String {
        let inner: String
        if let prompt = recipe.prompt, !prompt.isEmpty {
            inner = "<div class=\"text\">\(escape(prompt))</div>"
            // Mark whichever source Recipe.prompt resolved from.
            if recipe.input["prompt"] is String {
                c.input.insert("prompt")
            } else if recipe.fields["prompt"] is String {
                c.top.insert("prompt")
            } else {
                c.top.insert("brief")
            }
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

    private static func generationRows(_ r: Recipe, _ c: Consumed) -> [String] {
        var rows: [String] = []
        if let model = r.string("model") {
            rows.append(row("Model", escape(model))); c.top.insert("model")
        } else if let model = r.input["model"] as? String {
            rows.append(row("Model", escape(model))); c.input.insert("model")
        }
        if let endpoint = r.string("fal_endpoint") {
            rows.append(row("Endpoint", code(endpoint))); c.top.insert("fal_endpoint")
        } else if let endpoint = r.string("endpoint") {
            rows.append(row("Endpoint", code(endpoint))); c.top.insert("endpoint")
        }
        if let id = r.string("request_id") { rows.append(row("Request ID", code(id))); c.top.insert("request_id") }
        if let seed = r.input["seed"] {
            rows.append(row("Seed", code(stringify(seed)))); c.input.insert("seed")
        } else if let seed = r.fields["seed"] {
            rows.append(row("Seed", code(stringify(seed)))); c.top.insert("seed")
        }
        if let ar = r.input["aspect_ratio"] as? String {
            rows.append(row("Aspect ratio", escape(ar))); c.input.insert("aspect_ratio")
        } else if let ar = r.string("aspect_ratio") {
            rows.append(row("Aspect ratio", escape(ar))); c.top.insert("aspect_ratio")
        }
        if let fmt = r.input["format"] as? String {
            rows.append(row("Format", escape(fmt))); c.input.insert("format")
        } else if let fmt = r.string("format") {
            rows.append(row("Format", escape(fmt))); c.top.insert("format")
        }
        if let pipeline = r.string("pipeline") { rows.append(row("Pipeline", escape(pipeline))); c.top.insert("pipeline") }
        if let provider = r.string("provider") { rows.append(row("Provider", escape(provider))); c.top.insert("provider") }
        if let backend = r.string("backend") { rows.append(row("Backend", escape(backend))); c.top.insert("backend") }
        if let v = r.string("version") { rows.append(row("Version", escape(v))); c.top.insert("version") }
        return rows
    }

    private static func fileRows(_ r: Recipe, _ c: Consumed) -> [String] {
        var rows: [String] = []
        if let url = r.string("result_url") { rows.append(row("Result URL", linkify(url))); c.top.insert("result_url") }
        if let refs = r.fields["identity_ref"] as? [Any], !refs.isEmpty {
            rows.append(row("Identity refs", list(refs.map { value($0) }))); c.top.insert("identity_ref")
        }
        if let urls = r.fields["identity_ref_url"] as? [Any], !urls.isEmpty {
            rows.append(row("Identity ref URLs", list(urls.map { value($0) }))); c.top.insert("identity_ref_url")
        }
        if let references = r.input["references"] as? [[String: Any]] {
            let urls = references.compactMap { $0["url"] as? String }
            if !urls.isEmpty, urls.count == references.count {
                rows.append(row("Input references", list(urls.map { linkify($0) }))); c.input.insert("references")
            }
        }
        if let refs = r.fields["ref"] as? [Any], !refs.isEmpty {
            rows.append(row("Refs", list(refs.map { value($0) }))); c.top.insert("ref")
        }
        if let derived = r.fields["derived_from"] { rows.append(row("Derived from", value(derived))); c.top.insert("derived_from") }
        return rows
    }

    private static func costTimeRows(_ r: Recipe, _ c: Consumed) -> [String] {
        var rows: [String] = []
        if let cost = r.fields["cost"] { rows.append(row("Cost", escape(money(cost)))); c.top.insert("cost") }
        if let est = r.fields["cost_estimate"] { rows.append(row("Cost estimate", escape(money(est)))); c.top.insert("cost_estimate") }
        if let t = r.string("submitted_at") { rows.append(row("Submitted", escape(prettyDate(t)))); c.top.insert("submitted_at") }
        if let t = r.string("rendered_at") { rows.append(row("Rendered", escape(prettyDate(t)))); c.top.insert("rendered_at") }
        if let t = r.string("last_polled_at") { rows.append(row("Last polled", escape(prettyDate(t)))); c.top.insert("last_polled_at") }
        if let s = r.string("last_status") { rows.append(row("Last status", escape(s))); c.top.insert("last_status") }
        return rows
    }

    private static func lineageSection(_ r: Recipe, _ c: Consumed) -> String {
        // Render the trail only when the value really is an array of hop objects;
        // anything else (string, mixed array) falls through to Other fields intact.
        guard r.fields["lineage"] is [[String: Any]] else { return "" }
        c.top.insert("lineage")
        let hops = r.lineage
        guard !hops.isEmpty else { return "" }
        let items = hops.map { hop -> String in
            var lines: [String] = []
            if let parent = hop["parent"] { lines.append("<span class=\"hop-line\"><b>parent</b>\(value(parent))</span>") }
            if let endpoint = hop["endpoint"] as? String { lines.append("<span class=\"hop-line\"><b>endpoint</b><code>\(escape(endpoint))</code></span>") }
            if let id = hop["request_id"] as? String { lines.append("<span class=\"hop-line\"><b>request</b><code>\(escape(id))</code></span>") }
            if let url = hop["result_url"] as? String { lines.append("<span class=\"hop-line\"><b>result</b>\(linkify(url))</span>") }
            return "<li>\(lines.joined())</li>"
        }
        return "<section class=\"lineage\"><h2>Lineage</h2><ol class=\"lineage\">\(items.joined())</ol></section>"
    }

    private static func contextVersionRows(_ r: Recipe, _ c: Consumed) -> [String] {
        guard let versions = r.fields["context_versions"] as? [String: Any] else { return [] }
        c.top.insert("context_versions")
        return versions.keys.sorted().map { row($0, code(stringify(versions[$0] ?? ""))) }
    }

    private static func otherRows(_ r: Recipe, _ c: Consumed) -> [String] {
        var rows: [String] = []
        for key in r.fields.keys.sorted() where !c.top.contains(key) {
            rows.append(row(key, value(r.fields[key] ?? "")))
        }
        for key in r.input.keys.sorted() where !c.input.contains(key) {
            rows.append(row("input.\(key)", value(r.input[key] ?? "")))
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

    /// A URL value becomes a clickable link; only http(s) qualifies so a
    /// hostile scheme (javascript:, file:) can never become an anchor.
    private static func linkify(_ s: String) -> String {
        guard s.hasPrefix("https://") || s.hasPrefix("http://") else { return code(s) }
        let e = escape(s)
        return "<a class=\"url\" href=\"\(e)\"><code>\(e)</code></a>"
    }

    /// Display for a value of unknown shape: linkified when it's an http(s)
    /// URL string, plain code otherwise.
    private static func value(_ v: Any) -> String {
        linkify(stringify(v))
    }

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
