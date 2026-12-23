import SwiftUI
import UIKit
import WebKit

// MARK: - Точка входа

@main
struct ArenaApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

// MARK: - Корневой экран

struct ContentView: View {
    private let startURL = URL(string: "https://arena.ai")!
    @State private var isOffline = false

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground)
            WebView(url: startURL, isOffline: $isOffline)

            if isOffline {
                offlineOverlay
            }
        }
        .ignoresSafeArea(edges: .all) // полноэкранный режим без рамок
    }

    private var offlineOverlay: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 40, weight: .medium))
            Text("Нет соединения с Arena")
                .font(.headline)
            Text("Проверьте интернет и попробуйте ещё раз")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Повторить") {
                NotificationCenter.default.post(name: .arenaReload, object: nil)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
    }
}

// MARK: - WKWebView

struct WebView: UIViewRepresentable {
    let url: URL
    @Binding var isOffline: Bool

    /// Полный User-Agent Safari на iPhone.
    /// У дефолтного WKWebView нет "Version/..." и "Safari/...",
    /// из-за чего сайты и окна авторизации блокируют встроенный браузер.
    private static let safariUserAgent: String = {
        let osVersion = UIDevice.current.systemVersion
        let osToken = osVersion.replacingOccurrences(of: ".", with: "_")
        return "Mozilla/5.0 (iPhone; CPU iPhone OS \(osToken) like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(osVersion) Mobile/15E148 Safari/604.1"
    }()

    /// Гарантируем viewport-fit=cover, чтобы сайт мог корректно использовать
    /// env(safe-area-inset-*) под Dynamic Island — без нативных inset'ов,
    /// которые смещали координаты нажатий на шторке и оверлеях.
    private static let viewportScript: WKUserScript = {
        let js = """
        (function () {
            var m = document.querySelector('meta[name="viewport"]');
            if (!m) {
                m = document.createElement('meta');
                m.setAttribute('name', 'viewport');
                (document.head || document.documentElement).appendChild(m);
            }
            var c = m.getAttribute('content') || '';
            if (c.indexOf('viewport-fit=') === -1) {
                m.setAttribute('content', (c ? c + ', ' : '') + 'width=device-width, initial-scale=1, viewport-fit=cover');
            }
        })();
        """
        return WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true)
    }()

    func makeCoordinator() -> Coordinator {
        Coordinator(isOffline: $isOffline)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // Постоянное хранилище: cookies, токены и сессии сохраняются между запусками.
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        configuration.userContentController.addUserScript(Self.viewportScript)

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.customUserAgent = Self.safariUserAgent

        // Системный свайп «назад» на самом сайте отключаем: он конфликтовал
        // с левой шторкой (залипание и перехват нажатий).
        // На внешних страницах входа (Google/Apple) он включается в didFinish.
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsLinkPreview = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear

        // Без нативного safe-area inset: координаты тапов совпадают с отрисовкой,
        // вкладки и пункты шторки нажимаются точно.
        webView.scrollView.contentInsetAdjustmentBehavior = .never

        // Без «пружины» по краям и без UIRefreshControl:
        // окно не сдвигается целиком вверх/вниз, фиксированные панели не прыгают.
        webView.scrollView.bounces = false

        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        context.coordinator.webView = webView

        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        // WebView не пересоздаём: сессия, куки и история остаются нетронутыми.
    }
}

// MARK: - Уведомление о повторной загрузке

extension Notification.Name {
    static let arenaReload = Notification.Name("arenaReload")
}

// MARK: - Делегаты

extension WebView {
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        weak var webView: WKWebView?
        private let isOffline: Binding<Bool>

        init(isOffline: Binding<Bool>) {
            self.isOffline = isOffline
            super.init()
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(reloadPage),
                name: .arenaReload,
                object: nil
            )
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }

        @objc private func reloadPage() {
            isOffline.wrappedValue = false
            webView?.reload()
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isOffline.wrappedValue = false
            let host = webView.url?.host?.lowercased() ?? ""
            let isArena = host == "arena.ai" || host.hasSuffix(".arena.ai")
            webView.allowsBackForwardNavigationGestures = !isArena
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handleFailure(error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handleFailure(error)
        }

        private func handleFailure(_ error: Error) {
            // -999 = отмена навигации при редиректах, это не отсутствие сети.
            guard (error as NSError).code != NSURLErrorCancelled else { return }
            isOffline.wrappedValue = true
        }

        /// Редиректы в сторонние схемы (OAuth-возврат) отдаём системе.
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            if let url = navigationAction.request.url,
               let scheme = url.scheme?.lowercased(),
               !["http", "https", "about", "data", "blob", "javascript"].contains(scheme) {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        /// window.open() / target="_blank" (всплывающие окна OAuth)
        /// грузим в тот же WebView, чтобы сохранить общую cookie-сессию.
        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            guard navigationAction.targetFrame == nil,
                  let url = navigationAction.request.url else { return nil }
            DispatchQueue.main.async {
                webView.load(URLRequest(url: url))
            }
            return nil
        }

        // MARK: JS-диалоги (alert / confirm / prompt)

        private var topViewController: UIViewController? {
            var controller = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first { $0.isKeyWindow }?.rootViewController
            while let presented = controller?.presentedViewController {
                controller = presented
            }
            return controller
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptAlertPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping () -> Void
        ) {
            guard let controller = topViewController else {
                completionHandler()
                return
            }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
            controller.present(alert, animated: true)
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (Bool) -> Void
        ) {
            guard let controller = topViewController else {
                completionHandler(false)
                return
            }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in completionHandler(false) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
            controller.present(alert, animated: true)
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptTextInputPanelWithPrompt prompt: String,
            defaultText: String?,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping (String?) -> Void
        ) {
            guard let controller = topViewController else {
                completionHandler(nil)
                return
            }
            let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            alert.addTextField { $0.text = defaultText }
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in completionHandler(nil) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak alert] _ in
                completionHandler(alert?.textFields?.first?.text)
            })
            controller.present(alert, animated: true)
        }
    }
}
