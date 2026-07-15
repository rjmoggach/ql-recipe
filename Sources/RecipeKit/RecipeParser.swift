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
