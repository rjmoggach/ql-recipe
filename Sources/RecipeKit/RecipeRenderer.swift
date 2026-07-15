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
        if let v = r.string("version") { rows.append(row("Version", escape(v))) }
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
