// 共用核心（見 CaptiveModels.swift 開頭說明）
import CryptoKit
import Foundation
import WebKit

enum AgentOutcome {
    case success(String?)        // 按下的按鈕文字（已經連網就是 nil）
    case needsInput(String)      // 登入頁要輸入資料（密碼、手機…）
    case noButton([String])      // 找不到可以按的按鈕；附上頁面上看到的按鈕文字
    case unapprovedHost(String)  // 登入頁網域還沒有允許過
    case failed(String)
    case cancelled               // 暫停、換網路或規則被關掉
}

enum PortalCertificate {
    /// 伺服器憑證（不含上層）的 SHA‑256 指紋。
    static func fingerprint(_ trust: SecTrust) -> String? {
        guard let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first else { return nil }
        return SHA256.hash(data: SecCertificateCopyData(leaf) as Data).map { String(format: "%02x", $0) }.joined()
    }
}

/// 開一個看不見的網頁，載入登入頁、自動勾選與按按鈕，直到連網檢查通過。
@MainActor
final class PortalAgent: NSObject, WKNavigationDelegate, WKUIDelegate {
    private(set) var webView: WKWebView!
    private var lastNavigationEvent = Date()
    private var lastError: String?
    private var finishedOnce = false
    private var certificateRejected = false
    /// 被擋下來的跳轉目標（還沒有允許過的網域）
    private var blockedHost: String?
    private var probeHost: String?
    private var approved: (String) -> Bool = { _ in false }
    private var trustedFingerprint: (String, Int) -> String? = { _, _ in nil }

    /// persistent：手動登入視窗用一般的資料存放區；背景自動登入用不保存的（不帶 cookie、不留資料）。
    static func makeConfiguration(persistent: Bool) -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = persistent ? .default() : .nonPersistent()
        config.applicationNameForUserAgent = "Version/18.0 Safari/605.1.15"
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        // 視窗不在畫面上時也不要降速
        config.preferences.inactiveSchedulingPolicy = .none
        return config
    }

    override init() {
        super.init()
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 1024, height: 768), configuration: Self.makeConfiguration(persistent: false))
        webView.navigationDelegate = self
        webView.uiDelegate = self
    }

    /// approved：這個登入頁網域使用者允許過嗎；trustedFingerprint：這個登入頁允許過的憑證指紋。
    /// shouldContinue：每一步之前問一次，回 false（暫停、換網路）就停下。整體最多約 60 秒。
    func run(startURL: URL, steps: [LearnedStep], probeURL: URL, approved: @escaping (String) -> Bool,
             trustedFingerprint: @escaping (String, Int) -> String?,
             shouldContinue: @escaping () -> Bool, log: (String) -> Void) async -> AgentOutcome {
        self.approved = approved
        self.trustedFingerprint = trustedFingerprint
        probeHost = probeURL.host
        let deadline = Date().addingTimeInterval(60)
        var lastClicked: String?
        var noneStreak = 0
        var clicks = 0
        var lastCandidates: [String] = []
        var doneSteps: [Int] = []
        var clickCount: [String: Int] = [:]
        defer { webView.stopLoading() }

        webView.load(URLRequest(url: startURL, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 15))

        while Date() < deadline {
            await waitUntilIdle(timeout: min(10, max(0, deadline.timeIntervalSinceNow)))
            try? await Task.sleep(nanoseconds: 800_000_000)   // 讓頁面上的 JavaScript 畫出按鈕
            guard shouldContinue() else { return .cancelled }

            if await CaptiveProbe.check(probeURL) == .online { return .success(lastClicked) }
            guard shouldContinue(), Date() < deadline else { break }
            // 按過之後常會跳去醫院首頁之類的地方，擋下來沒關係，先等網路恢復
            if let blockedHost {
                if clicks == 0 { return .unapprovedHost(blockedHost) }
                return await finish(lastClicked: lastClicked, clicks: clicks, candidates: lastCandidates,
                                    probeURL: probeURL, until: deadline, shouldContinue: shouldContinue)
            }
            // 沒有轉址、直接在檢查網址顯示的登入頁，也要允許過才按
            if let host = webView.url?.host, !approved(host) { return .unapprovedHost(host) }
            if !finishedOnce, certificateRejected { return .failed(String(localized: "登入頁的安全憑證無效，請打開登入頁確認")) }
            if !finishedOnce, let err = lastError { return .failed(String(localized: "登入頁打不開：\(err)")) }

            let obj = await PortalScript.run(in: webView, steps: steps, done: doneSteps)
            let action = obj["action"] as? String ?? "none"

            switch action {
            case "ticked":
                log(String(localized: "勾選了 \(obj["count"] as? Int ?? 1) 個同意方塊"))
                try? await Task.sleep(nanoseconds: 600_000_000)
            case "clicked":
                let text = obj["text"] as? String ?? ""
                let via = (obj["via"] as? String) == "learned" ? String(localized: "（教學記下的按鈕）") : ""
                if let step = obj["step"] as? Int { doneSteps.append(step) }
                // 同一顆按鈕最多按 2 次，避免重複送出
                let n = (clickCount[text] ?? 0) + 1
                clickCount[text] = n
                log(String(localized: "按下「\(text.isEmpty ? String(localized: "按鈕") : text)」\(via)"))
                lastClicked = text
                clicks += 1
                noneStreak = 0
                lastNavigationEvent = Date()
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if n >= 2 { return await finish(lastClicked: lastClicked, clicks: clicks, candidates: lastCandidates,
                                                probeURL: probeURL, until: deadline, shouldContinue: shouldContinue) }
            case "needsInput":
                return .needsInput(obj["text"] as? String ?? String(localized: "資料"))
            default:
                lastCandidates = obj["candidates"] as? [String] ?? []
                noneStreak += 1
                // 按過之後頁面可能顯示「登入成功」就沒按鈕了，交給最後的確認
                if noneStreak >= 3 { return await finish(lastClicked: lastClicked, clicks: clicks, candidates: lastCandidates,
                                                         probeURL: probeURL, until: deadline, shouldContinue: shouldContinue) }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
        }
        return await finish(lastClicked: lastClicked, clicks: clicks, candidates: lastCandidates,
                            probeURL: probeURL, until: deadline, shouldContinue: shouldContinue)
    }

    /// 最後確認網路有沒有恢復（最多再等 10 秒，不超過整體時限太多）。
    private func finish(lastClicked: String?, clicks: Int, candidates: [String], probeURL: URL,
                        until deadline: Date, shouldContinue: () -> Bool) async -> AgentOutcome {
        let end = min(Date().addingTimeInterval(10), deadline.addingTimeInterval(10))
        repeat {
            guard shouldContinue() else { return .cancelled }
            if await CaptiveProbe.check(probeURL) == .online { return .success(lastClicked) }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        } while Date() < end
        if let blockedHost { return .unapprovedHost(blockedHost) }
        if clicks == 0 { return .noButton(candidates) }
        return .failed(String(localized: "按了「\(lastClicked ?? String(localized: "按鈕"))」但還是沒有網路"))
    }

    private func waitUntilIdle(timeout: TimeInterval) async {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if !webView.isLoading && Date().timeIntervalSince(lastNavigationEvent) > 0.8 { return }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
    }

    // MARK: - WKNavigationDelegate

    /// 背景網頁只能到允許過的網域；連網檢查網址本身可以讀，但不會在上面按按鈕（見 run）。
    nonisolated static func allowsNavigation(to url: URL?, probeHost: String?, approved: (String) -> Bool) -> Bool {
        guard let url, let scheme = url.scheme?.lowercased() else { return false }
        if scheme == "about" { return true }
        guard scheme == "http" || scheme == "https", let host = url.host else { return false }
        return approved(host) || host.caseInsensitiveCompare(probeHost ?? "") == .orderedSame
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        let url = navigationAction.request.url
        if Self.allowsNavigation(to: url, probeHost: probeHost, approved: approved) { return .allow }
        // 內嵌框架只擋掉；整頁跳轉才需要問使用者
        if navigationAction.targetFrame?.isMainFrame ?? true, let host = url?.host { blockedHost = host }
        return .cancel
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        lastNavigationEvent = Date()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        lastNavigationEvent = Date()
        finishedOnce = true
        lastError = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        lastNavigationEvent = Date()
        if (error as NSError).code != NSURLErrorCancelled { lastError = error.localizedDescription }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        lastNavigationEvent = Date()
        let code = (error as NSError).code
        if code != NSURLErrorCancelled { lastError = error.localizedDescription }
        if (NSURLErrorServerCertificateNotYetValid...NSURLErrorServerCertificateHasBadDate).contains(code) { certificateRejected = true }
    }

    /// 憑證由系統檢查。醫院登入頁常用的自簽憑證，只接受使用者在登入視窗按過「仍要繼續」的那一張。
    func webView(_ webView: WKWebView, respondTo challenge: URLAuthenticationChallenge) async
        -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust,
           let allowed = trustedFingerprint(challenge.protectionSpace.host, challenge.protectionSpace.port),
           PortalCertificate.fingerprint(trust) == allowed {
            return (.useCredential, URLCredential(trust: trust))
        }
        return (.performDefaultHandling, nil)
    }

    // MARK: - WKUIDelegate（登入頁的 alert／confirm／新視窗）

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async {}

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        // 「確定要同意嗎？」這類才按確定；付費、登出、分享資料等一律取消
        return PortalScript.shouldAcceptConfirm(message)
    }
}
