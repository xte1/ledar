import SwiftUI
import UIKit
import WebKit

/// Owns one web view and forwards hand taps into the page.
@MainActor
final class WebModel: NSObject, WKUIDelegate {
    private var home: URL?

    private(set) lazy var webView: WKWebView = {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.allowsPictureInPictureMediaPlayback = false
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let inlinePlaybackScript = """
        (() => {
          const enforceInline = () => document.querySelectorAll('video').forEach(video => {
            video.setAttribute('playsinline', '');
            video.setAttribute('webkit-playsinline', '');
            video.disablePictureInPicture = true;
            video.setAttribute('disablepictureinpicture', '');
          });
          enforceInline();
          new MutationObserver(enforceInline).observe(document.documentElement, {childList: true, subtree: true});
        })();
        """
        let script = WKUserScript(source: inlinePlaybackScript, injectionTime: .atDocumentEnd, forMainFrameOnly: false)
        configuration.userContentController.addUserScript(script)
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.allowsBackForwardNavigationGestures = true
        view.uiDelegate = self
        return view
    }()

    func loadHome(_ address: String) {
        guard home == nil, let url = URL(string: address) else { return }
        home = url
        webView.load(URLRequest(url: url))
    }

    func goHome() {
        guard let home else { return }
        webView.load(URLRequest(url: home))
    }

    /// Opens an address, or searches the web when the text is not one.
    func open(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var url: URL?
        if trimmed.contains(".") && !trimmed.contains(" ") {
            url = URL(string: trimmed.contains("://") ? trimmed : "https://" + trimmed)
        } else {
            var search = URLComponents(string: "https://www.google.com/search")
            search?.queryItems = [URLQueryItem(name: "q", value: trimmed)]
            url = search?.url
        }
        guard let url else { return }
        webView.load(URLRequest(url: url))
    }

    /// Clicks whatever the page shows at a screen point.
    func click(atScreenPoint point: CGPoint, onField: @escaping (String) -> Void) {
        let local = webView.convert(point, from: nil)
        guard webView.bounds.contains(local) else { return }
        let script = """
        (() => {
          const view = window.visualViewport;
          const x = \(Double(local.x)) / view.scale + view.offsetLeft;
          const y = \(Double(local.y)) / view.scale + view.offsetTop;
          const element = document.elementFromPoint(x, y);
          if (!element) return null;
          const field = element.closest('input, textarea, [contenteditable="true"]');
          if (field) field.focus();
          element.dispatchEvent(new MouseEvent('click', {bubbles: true, cancelable: true, clientX: x, clientY: y}));
          return field ? (field.value ?? field.textContent ?? '') : null;
        })();
        """
        webView.evaluateJavaScript(script) { result, _ in
            if let value = result as? String { onField(value) }
        }
    }

    /// Writes the keyboard's text into the focused field of the page.
    func type(_ text: String) {
        guard let data = try? JSONEncoder().encode([text]),
              let json = String(data: data, encoding: .utf8) else { return }
        let script = """
        (() => {
          const field = document.activeElement;
          if (!field) return;
          const value = \(json)[0];
          if ('value' in field) {
            const owner = field.tagName === 'TEXTAREA' ? HTMLTextAreaElement : HTMLInputElement;
            Object.getOwnPropertyDescriptor(owner.prototype, 'value').set.call(field, value);
          } else {
            field.textContent = value;
          }
          field.dispatchEvent(new Event('input', {bubbles: true}));
        })();
        """
        webView.evaluateJavaScript(script, completionHandler: nil)
    }

    func submitField() {
        let script = """
        (() => {
          const field = document.activeElement;
          if (!field) return;
          const options = {key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true, cancelable: true};
          const proceed = field.dispatchEvent(new KeyboardEvent('keydown', options));
          field.dispatchEvent(new KeyboardEvent('keyup', options));
          if (proceed && field.form) field.form.requestSubmit();
        })();
        """
        webView.evaluateJavaScript(script, completionHandler: nil)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        // There are no tabs, so open "new window" links in place.
        webView.load(navigationAction.request)
        return nil
    }
}

private struct WebContainer: UIViewRepresentable {
    let model: WebModel

    func makeUIView(context: Context) -> WKWebView {
        model.webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct SpatialWebAppView: View {
    private let homeAddress: String
    private let showsAddressBar: Bool
    private let isActive: Bool

    @State private var model = WebModel()
    @State private var address = ""
    @Environment(KeyboardController.self) private var keyboard

    private let shortcuts = [("Google", "google.com"),
                             ("Wikipedia", "wikipedia.org"),
                             ("Apple", "apple.com")]

    init(homeAddress: String, showsAddressBar: Bool, isActive: Bool) {
        self.homeAddress = homeAddress
        self.showsAddressBar = showsAddressBar
        self.isActive = isActive
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                button("chevron.left", label: "Back") { model.webView.goBack() }
                button("chevron.right", label: "Forward") { model.webView.goForward() }
                button("house.fill", label: "Home page") { model.goHome() }
                if showsAddressBar {
                    SpatialField("Search or address", text: $address) { model.open(address) }
                } else {
                    Spacer()
                }
                button("arrow.clockwise", label: "Reload") { model.webView.reload() }
            }

            // Shortcuts allow browsing by hand without typing.
            if showsAddressBar {
                HStack(spacing: 6) {
                    ForEach(shortcuts, id: \.1) { name, link in
                        Button {
                            model.open(link)
                        } label: {
                            Text(name)
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 30)
                                .background(.white.opacity(0.1), in: Capsule())
                        }
                        .handTap { model.open(link) }
                    }
                }
            }

            WebContainer(model: model)
                .handTarget(onTap: { point, _ in
                    model.click(atScreenPoint: point) { value in
                        keyboard.show(title: "Type here", text: value,
                                      onChange: { model.type($0) },
                                      onSubmit: { model.submitField() })
                    }
                })
        }
        .padding(8)
        .onAppear { model.loadHome(homeAddress) }
    }

    private func button(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(.white.opacity(0.12), in: Circle())
        }
        .buttonStyle(SpatialPressStyle())
        .accessibilityLabel(label)
        .handTap(action)
    }
}
