import SwiftUI
import UIKit
import WebKit

/// 打开任意单文件 HTML 工具，并接管它的“导出”：
/// 1) 网页里的 `<a download>` / `blob:` 下载交给 WKDownload，直接落到 App 的「导出」目录；
/// 2) 网页用 `window.webkit.messageHandlers.ncmSave.postMessage({name,mime,data})` 也能直接写盘；
/// 3) 写完文件后回调 `onExported`，由外层弹出系统分享面板（存到“文件”或分享给 Reeden）。
struct HTMLViewerView: UIViewRepresentable {
    let html: String
    var baseURL: URL? = nil
    var allowsNavigation: Bool = true
    let onExported: (URL) -> Void
    let onError: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        for name in ["ncmSave", "saveFile", "deshelfSave"] {
            controller.add(context.coordinator, name: name)
        }

        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = allowsNavigation
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.isOpaque = false
        webView.backgroundColor = .clear

        context.coordinator.webView = webView
        context.coordinator.loadedHTML = html
        webView.loadHTMLString(html, baseURL: baseURL)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.loadedHTML != html {
            context.coordinator.loadedHTML = html
            webView.loadHTMLString(html, baseURL: baseURL)
        }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        for name in ["ncmSave", "saveFile", "deshelfSave"] {
            uiView.configuration.userContentController.removeScriptMessageHandler(forName: name)
        }
        uiView.navigationDelegate = nil
        uiView.uiDelegate = nil
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var parent: HTMLViewerView
        var loadedHTML: String?
        weak var webView: WKWebView?
        private var downloadHandlers: [ObjectIdentifier: DownloadHandler] = [:]

        init(_ parent: HTMLViewerView) {
            self.parent = parent
        }

        // MARK: 下载

        private func startDownload(_ download: WKDownload) {
            let key = ObjectIdentifier(download)
            let handler = DownloadHandler(
                onFinished: { [weak self] url in
                    self?.downloadHandlers.removeValue(forKey: key)
                    self?.parent.onExported(url)
                },
                onFailed: { [weak self] message in
                    self?.downloadHandlers.removeValue(forKey: key)
                    self?.parent.onError(message)
                }
            )
            downloadHandlers[key] = handler
            download.delegate = handler
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if navigationAction.shouldPerformDownload {
                decisionHandler(.download)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if !navigationResponse.canShowMIMEType {
                decisionHandler(.download)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            startDownload(download)
        }

        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
            startDownload(download)
        }

        // MARK: 页面里 postMessage 的保存请求

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else {
                parent.onError("网页发来的保存请求格式不对")
                return
            }
            let name = (body["name"] as? String) ?? "导出.bin"
            guard let base64 = body["data"] as? String,
                  let data = Data(base64Encoded: base64) else {
                parent.onError("网页发来的文件内容无法解析")
                return
            }
            do {
                let url = try AppFiles.write(data: data, name: name)
                parent.onExported(url)
            } catch {
                parent.onError("保存失败：\(error.localizedDescription)")
            }
        }

        // MARK: 新窗口

        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url {
                webView.load(URLRequest(url: url))
            }
            return nil
        }
    }
}

/// 一次下载的落地处理：决定文件名，写完或失败后回调。
final class DownloadHandler: NSObject, WKDownloadDelegate {
    private let onFinished: (URL) -> Void
    private let onFailed: (String) -> Void
    private var destination: URL?

    init(onFinished: @escaping (URL) -> Void, onFailed: @escaping (String) -> Void) {
        self.onFinished = onFinished
        self.onFailed = onFailed
    }

    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping @MainActor @Sendable (URL?) -> Void) {
        let name = suggestedFilename.isEmpty ? "导出.bin" : suggestedFilename
        let url = AppFiles.uniqueURL(in: AppFiles.exports, name: name)
        destination = url
        completionHandler(url)
    }

    func downloadDidFinish(_ download: WKDownload) {
        if let destination {
            onFinished(destination)
        } else {
            onFailed("下载完成，但没有拿到保存位置")
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        onFailed("下载失败：\(error.localizedDescription)")
    }
}
