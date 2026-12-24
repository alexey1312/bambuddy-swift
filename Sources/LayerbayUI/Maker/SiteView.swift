// The site of a different owner in a web view.
//
// The boundary: this file gives only the address of the page to the core. It runs no script in the page, adds no
// interface for scripts, reads no content and no cookies, and downloads no file. `scripts/check_sources.py` checks it.
#if os(iOS) || os(macOS)
    import BambuddyCore
    import SwiftUI
    import WebKit

    struct SiteView {
        let store: BrowseStore

        @MainActor
        func makeCoordinator() -> SiteCoordinator {
            SiteCoordinator(store)
        }

        @MainActor
        func makeWebView(_ coordinator: SiteCoordinator) -> WKWebView {
            let configuration = WKWebViewConfiguration()
            configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
            #if os(iOS)
                configuration.allowsInlineMediaPlayback = true
            #endif
            let view = WKWebView(frame: .zero, configuration: configuration)
            view.allowsBackForwardNavigationGestures = true
            view.navigationDelegate = coordinator
            view.uiDelegate = coordinator
            coordinator.observe(view)
            // The section opens at the last page after a change of the section.
            coordinator.load(store.state.address ?? BrowseState.home, in: view)
            coordinator.lastCommand = store.state.command?.number
            return view
        }

        @MainActor
        func update(_ view: WKWebView, _ coordinator: SiteCoordinator) {
            guard let command = store.state.command, command.number != coordinator.lastCommand else { return }
            coordinator.lastCommand = command.number
            switch command.kind {
            case .back: view.goBack()
            case .home: coordinator.load(BrowseState.home, in: view)
            case .reload:
                // After an error at the first load there is no page to load again.
                if view.url == nil {
                    coordinator.load(store.state.address ?? BrowseState.home, in: view)
                } else {
                    view.reload()
                }
            }
        }
    }

    #if os(macOS)
        extension SiteView: NSViewRepresentable {
            func makeNSView(context: Context) -> WKWebView {
                makeWebView(context.coordinator)
            }

            func updateNSView(_ view: WKWebView, context: Context) {
                update(view, context.coordinator)
            }
        }
    #else
        extension SiteView: UIViewRepresentable {
            func makeUIView(context: Context) -> WKWebView {
                makeWebView(context.coordinator)
            }

            func updateUIView(_ view: WKWebView, context: Context) {
                update(view, context.coordinator)
            }
        }
    #endif

    @MainActor
    final class SiteCoordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let store: BrowseStore
        var lastCommand: Int?
        private var observations: [NSKeyValueObservation] = []

        init(_ store: BrowseStore) {
            self.store = store
        }

        func load(_ address: String, in view: WKWebView) {
            if let url = URL(string: address) {
                view.load(URLRequest(url: url))
            }
        }

        /// `url` also changes when the site uses the History API, without a page load.
        func observe(_ view: WKWebView) {
            observations = [
                view.observe(\.url) { [weak self] view, _ in
                    MainActor.assumeIsolated {
                        if let address = view.url?.absoluteString, self?.store.state.address != address {
                            self?.store.send(.pageChanged(address))
                        }
                    }
                },
                view.observe(\.canGoBack) { [weak self] view, _ in
                    MainActor.assumeIsolated { self?.store.send(.historyChanged(canGoBack: view.canGoBack)) }
                },
            ]
        }

        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            if action.shouldPerformDownload {
                store.send(.downloadCancelled)
                return .cancel
            }
            guard let address = action.request.url?.absoluteString else { return .cancel }
            // An action without a frame wants a new window: it is a main page.
            switch PageRule(address, isMainPage: action.targetFrame?.isMainFrame ?? true) {
            case .load: return .allow
            case .refuse: return .cancel
            case .openOutside:
                store.send(.openOutside(address))
                return .cancel
            }
        }

        func webView(
            _: WKWebView, decidePolicyFor response: WKNavigationResponse,
        ) async -> WKNavigationResponsePolicy {
            let disposition = (response.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")
            if !response.canShowMIMEType || disposition?.lowercased().hasPrefix("attachment") == true {
                if response.isForMainFrame {
                    store.send(.downloadCancelled)
                }
                return .cancel
            }
            return .allow
        }

        /// The app has one page: a new window opens in it.
        func webView(
            _ view: WKWebView, createWebViewWith _: WKWebViewConfiguration, for action: WKNavigationAction,
            windowFeatures _: WKWindowFeatures,
        ) -> WKWebView? {
            view.load(action.request)
            return nil
        }

        func webView(_: WKWebView, didStartProvisionalNavigation _: WKNavigation?) {
            store.send(.loadStarted)
        }

        func webView(_: WKWebView, didFinish _: WKNavigation?) {
            store.send(.loadEnded)
        }

        func webView(_: WKWebView, didFail _: WKNavigation?, withError error: any Error) {
            finish(error)
        }

        func webView(_: WKWebView, didFailProvisionalNavigation _: WKNavigation?, withError error: any Error) {
            finish(error)
        }

        func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
            view.reload()
        }

        private func finish(_ error: any Error) {
            let error = error as NSError
            // The app or the site stopped this load on purpose: a new page, an outside link or a download.
            let isStopped = error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled
                || error.domain == "WebKitErrorDomain" && error.code == 102
            store.send(isStopped ? .loadEnded : .loadFailed)
        }
    }

    enum SiteData {
        /// Removes the sign-in and the settings of the site from this device.
        @MainActor
        static func remove() async {
            await WKWebsiteDataStore.default().removeData(
                ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast,
            )
        }
    }
#endif
