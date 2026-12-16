import SwiftUI
import UIKit
import WebKit

struct LibraryWebView: UIViewRepresentable {
    let html: String
    let baseURL: URL?
    let onDownload: (String, String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.userContentController.add(context.coordinator, name: "download")
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.bridgeScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.isOpaque = false
        webView.backgroundColor = .clear

        context.coordinator.attach(to: webView)
        context.coordinator.load(html: html, baseURL: baseURL, in: webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.loadedHTML != html {
            context.coordinator.load(html: html, baseURL: baseURL, in: webView)
        }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.detach()
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "download")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var parent: LibraryWebView
        var loadedHTML: String?
        private var loadedBaseURL: URL?
        private weak var webView: WKWebView?
        private var activeObserver: NSObjectProtocol?

        init(_ parent: LibraryWebView) {
            self.parent = parent
        }

        func attach(to webView: WKWebView) {
            self.webView = webView
            guard activeObserver == nil else { return }
            activeObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self, weak webView] _ in
                guard let self, let webView else { return }
                self.reloadIfBlank(webView)
            }
        }

        func detach() {
            if let activeObserver {
                NotificationCenter.default.removeObserver(activeObserver)
                self.activeObserver = nil
            }
        }

        deinit {
            detach()
        }

        func load(html: String, baseURL: URL?, in webView: WKWebView) {
            loadedHTML = html
            loadedBaseURL = baseURL
            webView.loadHTMLString(html, baseURL: baseURL)
        }

        private func reloadIfBlank(_ webView: WKWebView) {
            guard !webView.isLoading, loadedHTML != nil else { return }
            webView.evaluateJavaScript("(document.documentElement && document.documentElement.innerHTML.length) || 0") { [weak self, weak webView] result, error in
                guard let self, let webView else { return }
                let length = (result as? NSNumber)?.intValue ?? 0
                if error != nil || length == 0 {
                    self.loadCurrent(in: webView)
                }
            }
        }

        private func loadCurrent(in webView: WKWebView) {
            guard let loadedHTML else { return }
            webView.loadHTMLString(loadedHTML, baseURL: loadedBaseURL)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            loadCurrent(in: webView)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "download",
                  let body = message.body as? [String: Any],
                  let path = body["path"] as? String else {
                return
            }
            let disk = (body["disk"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "webdav"
            parent.onDownload(path, disk == "s3" ? "s3" : "webdav")
        }
    }

    private static let bridgeScript = """
    (function () {
      if (window.__ncmBridgeInstalled) { return; }
      window.__ncmBridgeInstalled = true;

      var footer = document.querySelector('footer');
      if (footer) {
        footer.textContent = '单文件离线可用 · 点“下载”由 NCMReader 直接保存，可分享到 Reeden';
      }

      document.addEventListener('click', function (event) {
        var target = event.target;
        var link = target && target.closest ? target.closest('a.dl') : null;
        if (!link) { return; }

        event.preventDefault();
        event.stopPropagation();

        var path = (link.getAttribute('data-path') || '').trim();
        var disk = (link.getAttribute('data-d') || 'webdav').trim() || 'webdav';

        if (!path || path === '—') {
          var row = link.closest('tr');
          var pathNode = row ? row.querySelector('.path') : null;
          path = pathNode ? pathNode.textContent.trim() : '';
        }

        if (!path || path === '—') {
          var href = link.getAttribute('href') || '';
          var marker = 'cloudreve://my/';
          var markerIndex = href.indexOf(marker);
          if (markerIndex >= 0) {
            path = decodeURIComponent(href.slice(markerIndex + marker.length).split('?')[0]);
          }
        }

        if (path && path !== '—') {
          window.webkit.messageHandlers.download.postMessage({ path: path, disk: disk });
        }
      }, true);
    })();
    """
}
