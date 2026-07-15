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
