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
