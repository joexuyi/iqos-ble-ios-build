import SwiftUI
import WebKit

/// Hosts the ported reverse-engineering kernel (www/) inside the app bundle.
/// The web layer is the same decoder shipped in the Android replica:
/// 94 SCP response schemas + 14 real-device USB HID frames.
struct ReplicaWebView: UIViewRepresentable {

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true

        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 10 / 255, green: 10 / 255, blue: 11 / 255, alpha: 1)
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never

        if let dir = Bundle.main.url(forResource: "www", withExtension: nil),
           let index = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "www") {
            web.loadFileURL(index, allowingReadAccessTo: dir)
        } else {
            web.loadHTMLString(
                "<body style='background:#0A0A0B;color:#EDEDEF;font-family:-apple-system;padding:24px'>"
                + "<h3>www bundle missing</h3><p>Rebuild with the www folder in Copy Bundle Resources.</p></body>",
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
            ZStack {
                Color(red: 10 / 255, green: 10 / 255, blue: 11 / 255)
                    .ignoresSafeArea()
                ReplicaWebView()
                    .ignoresSafeArea()
            }
            .preferredColorScheme(.dark)
        }
    }
}
