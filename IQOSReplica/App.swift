import SwiftUI
import UIKit
import WebKit

/// Native shell around the rebuilt IQOS UI.
/// The web layer carries the screens lifted from the shipped 5.77.10 resources:
/// the official IQOS font, brand palette, bottom navigation and product renders.
struct IQOSWebView: UIViewRepresentable {

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = .all

        let web = WKWebView(frame: .zero, configuration: cfg)
        web.isOpaque = true
        web.backgroundColor = UIColor(red: 1, green: 253.0 / 255.0, blue: 251.0 / 255.0, alpha: 1)
        web.scrollView.backgroundColor = web.backgroundColor
        web.scrollView.bounces = true
        web.scrollView.alwaysBounceVertical = false
        web.scrollView.showsVerticalScrollIndicator = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.allowsBackForwardNavigationGestures = false

        // behave like an app, not a document viewer
        web.configuration.userContentController.addUserScript(WKUserScript(
            source: "document.documentElement.style.webkitTouchCallout='none';"
                  + "document.documentElement.style.webkitUserSelect='none';",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))

        if let dir = Bundle.main.url(forResource: "www", withExtension: nil),
           let index = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "www") {
            web.loadFileURL(index, allowingReadAccessTo: dir)
        } else {
            web.loadHTMLString(
                "<body style='font-family:-apple-system;padding:32px'>"
                + "<h3>www bundle missing</h3>"
                + "<p>The www folder must be copied into the app bundle.</p></body>",
                baseURL: nil
            )
        }
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

@main
struct IQOSReplicaApp: App {
    var body: some Scene {
        WindowGroup {
            IQOSWebView()
                .ignoresSafeArea(.all)
                .background(Color(red: 1, green: 253.0 / 255.0, blue: 251.0 / 255.0))
                .preferredColorScheme(.light)
        }
    }
}
