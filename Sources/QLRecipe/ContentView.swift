//
//  ContentView.swift
//  QLRecipe
//
//  Usage notes on the left, a live preview of the bundled sample.recipe on
//  the right.
//

import SwiftUI
import AppKit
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

/// Minimal JS-less web view for the live preview. Link clicks open in the
/// default browser rather than navigating the preview.
struct WebPreview: NSViewRepresentable {
    let html: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.javaScriptEnabled = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.setValue(false, forKey: "drawsBackground")
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        view.loadHTMLString(html, baseURL: nil)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if navigationAction.navigationType == .linkActivated {
                if let url = navigationAction.request.url {
                    NSWorkspace.shared.open(url)
                }
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}
