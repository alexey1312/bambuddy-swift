// swiftformat:disable docComments
// The site of a different owner in the web view of Android. The boundary is the same as in SiteView.swift.
#if os(Android)
    import BambuddyCore
    import SkipFuse
    import SwiftUI

    struct SiteView: View {
        let store: BrowseStore

        var body: some View {
            let store = store
            let command = store.state.command
            ComposeView {
                SiteComposer(
                    address: store.state.address ?? BrowseState.home,
                    home: BrowseState.home,
                    command: command?.kind.rawValue ?? "",
                    number: command?.number ?? 0,
                    onPage: { address in
                        if store.state.address != address {
                            store.send(.pageChanged(address))
                        }
                    },
                    onHistory: { canGoBack in store.send(.historyChanged(canGoBack: canGoBack)) },
                    onLoad: { phase in
                        switch phase {
                        case "start": store.send(.loadStarted)
                        case "end": store.send(.loadEnded)
                        case "download": store.send(.downloadCancelled)
                        default: store.send(.loadFailed)
                        }
                    },
                    shouldLoad: { address, isMainPage in
                        switch PageRule(address, isMainPage: isMainPage) {
                        case .load: return true
                        case .refuse: return false
                        case .openOutside:
                            store.send(.openOutside(address))
                            return false
                        }
                    },
                )
            }
        }
    }

    enum SiteData {
        @MainActor
        static func remove() async {
            SiteDataRemover.remove()
        }
    }
#endif

#if SKIP
    import android.webkit.CookieManager
    import android.webkit.WebChromeClient
    import android.webkit.WebResourceError
    import android.webkit.WebResourceRequest
    import android.webkit.WebSettings
    import android.webkit.WebStorage
    import android.webkit.WebView
    import android.webkit.WebViewClient
    import androidx.compose.foundation.layout.fillMaxSize
    import androidx.compose.runtime.Composable
    import androidx.compose.ui.viewinterop.AndroidView
    import skip.foundation.__
    import skip.ui.__

    enum SiteDataRemover {
        static func remove() {
            CookieManager.getInstance().removeAllCookies(nil)
            WebStorage.getInstance().deleteAllData()
        }
    }

    struct SiteComposer: ContentComposer {
        let address: String
        let home: String
        let command: String
        let number: Int
        let onPage: (String) -> Void
        let onHistory: (Bool) -> Void
        let onLoad: (String) -> Void
        let shouldLoad: (String, Bool) -> Bool

        /// The bridge of Skip needs the word `@escaping`, and the automatic initializer does not have it.
        init(
            address: String, home: String, command: String, number: Int,
            onPage: @escaping (String) -> Void, onHistory: @escaping (Bool) -> Void,
            onLoad: @escaping (String) -> Void, shouldLoad: @escaping (String, Bool) -> Bool,
        ) {
            self.address = address
            self.home = home
            self.command = command
            self.number = number
            self.onPage = onPage
            self.onHistory = onHistory
            self.onLoad = onLoad
            self.shouldLoad = shouldLoad
        }

        // The protocol of Skip has this name.
        // swiftlint:disable:next identifier_name
        @Composable func Compose(context: ComposeContext) {
            AndroidView(
                factory: { androidContext in
                    let view = WebView(androidContext)
                    view.settings.javaScriptEnabled = true
                    view.settings.domStorageEnabled = true
                    view.settings.allowFileAccess = false
                    view.settings.allowContentAccess = false
                    view.settings.safeBrowsingEnabled = true
                    view.settings.mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
                    view.webViewClient = SiteClient(
                        onPage: onPage, onHistory: onHistory, onLoad: onLoad, shouldLoad: shouldLoad,
                    )
                    view.setDownloadListener { _, _, _, _, _ in onLoad("download") }
                    view.tag = number
                    view.loadUrl(address)
                    return view
                },
                modifier: context.modifier.fillMaxSize(),
                onRelease: { view in view.destroy() },
                update: { view in
                    if view.tag as? Int != number {
                        view.tag = number
                        switch command {
                        case "back": view.goBack()
                        case "home": view.loadUrl(home)
                        default:
                            if view.url == nil {
                                view.loadUrl(address)
                            } else {
                                view.reload()
                            }
                        }
                    }
                },
            )
        }
    }

    // SKIP @nobridge
    final class SiteClient: WebViewClient {
        let onPage: (String) -> Void
        let onHistory: (Bool) -> Void
        let onLoad: (String) -> Void
        let shouldLoad: (String, Bool) -> Bool

        init(
            onPage: @escaping (String) -> Void, onHistory: @escaping (Bool) -> Void,
            onLoad: @escaping (String) -> Void, shouldLoad: @escaping (String, Bool) -> Bool,
        ) {
            super.init()
            self.onPage = onPage
            self.onHistory = onHistory
            self.onLoad = onLoad
            self.shouldLoad = shouldLoad
        }

        /// Android calls this function also when the site uses the History API, without a page load.
        override func doUpdateVisitedHistory(view: WebView?, url: String?, isReload: Bool) {
            super.doUpdateVisitedHistory(view, url, isReload)
            if let url {
                onPage(url)
            }
            onHistory(view?.canGoBack() == true)
        }

        override func shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?) -> Bool {
            guard let request else { return true }
            return !shouldLoad(request.url.toString(), request.isForMainFrame)
        }

        override func onPageStarted(view: WebView?, url: String?, favicon: android.graphics.Bitmap?) {
            onLoad("start")
        }

        override func onPageFinished(view: WebView?, url: String?) {
            onLoad("end")
        }

        override func onReceivedError(view: WebView?, request: WebResourceRequest?, error: WebResourceError?) {
            if request?.isForMainFrame == true {
                onLoad("error")
            }
        }
    }
#endif
