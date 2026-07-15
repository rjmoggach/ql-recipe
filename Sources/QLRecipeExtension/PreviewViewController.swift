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
    // Recipe URLs render as anchors: hand clicks to the default browser and
    // never let the preview itself navigate away.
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

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        handler?(nil)
        handler = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handler?(error)
        handler = nil
    }
}
