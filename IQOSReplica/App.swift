import SwiftUI
import UIKit
import WebKit

/// Native shell around the rebuilt IQOS UI.
///
/// The web layer carries the screens lifted from the shipped 5.77.10 resources;
/// the data they display is *not* baked in — it comes from the real device over
/// CoreBluetooth (see Bluetooth.swift) and is pushed in through `window.__IQOS`.
struct IQOSWebView: UIViewRepresentable {

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = .all

        // native → web bridge (device state, scan results, logs)
        cfg.userContentController.add(context.coordinator, name: "iqos")

        let web = WKWebView(frame: .zero, configuration: cfg)
        web.isOpaque = true
        web.backgroundColor = UIColor(red: 1, green: 253.0 / 255.0, blue: 251.0 / 255.0, alpha: 1)
        web.scrollView.backgroundColor = web.backgroundColor
        web.scrollView.bounces = true
        web.scrollView.alwaysBounceVertical = false
        web.scrollView.showsVerticalScrollIndicator = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.allowsBackForwardNavigationGestures = false
        web.navigationDelegate = context.coordinator
        context.coordinator.webView = web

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

    /// Receives `{cmd:...}` messages from the web layer and forwards them to the
    /// CoreBluetooth controller.
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        weak var webView: WKWebView?

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            IQOSBluetooth.shared.attach(webView)
            IQOSBluetooth.shared.startScan()
        }

        func userContentController(_ controller: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any],
                  let cmd = body["cmd"] as? String else { return }

            switch cmd {
            case "scan":
                IQOSBluetooth.shared.startScan()
            case "stopScan":
                IQOSBluetooth.shared.stopScan()
            case "connect":
                if let id = body["id"] as? String { IQOSBluetooth.shared.connect(id: id) }
            case "disconnect":
                IQOSBluetooth.shared.disconnect()
            case "refresh":
                IQOSBluetooth.shared.refresh()
            case "start":   // page loaded: kick the transport up
                IQOSBluetooth.shared.startScan()
            default:
                break
            }
        }
    }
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
