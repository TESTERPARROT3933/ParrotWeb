import Foundation
import WebKit

enum PageScripts {
    static let trackerObserverJS = """
    (function() {
      if (/^(accounts\\.google\\.com|accounts\\.youtube\\.com|appleid\\.apple\\.com|login\\.microsoftonline\\.com|login\\.live\\.com|accountscenter\\.instagram\\.com|accountscenter\\.facebook\\.com|auth\\.meta\\.com)$/i.test(location.hostname)) return;
      if (/(^|\\.)(instagram\\.com|facebook\\.com|meta\\.com)$/i.test(location.hostname) && /^\\/(accounts\\/|login|checkpoint|challenge|dialog\\/oauth)/i.test(location.pathname)) return;
      if (window.__pwTrackerObserverInstalled) return;
      window.__pwTrackerObserverInstalled = true;
      var reported = 0;
      var known = /doubleclick|googlesyndication|google-analytics|googletagmanager|facebook\\.net|hotjar|taboola|outbrain|criteo|adnxs|scorecardresearch|mixpanel|segment\\.io|amplitude|clarity\\.ms/i;
      function notify(delta) {
        if (!delta) return;
        reported += delta;
        try {
          window.webkit.messageHandlers.parrotBridge.postMessage({ type: 'blockedCount', count: reported });
        } catch (e) {}
      }
      if (typeof PerformanceObserver !== 'undefined') {
        try {
          var obs = new PerformanceObserver(function(list) {
            var count = 0;
            list.getEntries().forEach(function(entry) {
              if (entry.name && known.test(entry.name) && entry.transferSize === 0) {
                count += 1;
              }
            });
            if (count > 0) notify(count);
          });
          obs.observe({ entryTypes: ['resource'] });
        } catch (e) {}
      }

      function findImageUrl(el) {
        var cur = el;
        for (var i = 0; i < 4 && cur; i++) {
          if (cur.tagName === 'IMG') {
            var src = cur.currentSrc || cur.src;
            if (src && /^https?:/i.test(src)) return src;
          }
          if (cur.tagName === 'PICTURE') {
            var img = cur.querySelector('img');
            if (img) {
              var psrc = img.currentSrc || img.src;
              if (psrc && /^https?:/i.test(psrc)) return psrc;
            }
          }
          cur = cur.parentElement;
        }
        return '';
      }

      function reportContextImage(ev) {
        try {
          var imgUrl = findImageUrl(ev.target);
          window.webkit.messageHandlers.parrotBridge.postMessage({ type: 'contextImage', url: imgUrl });
        } catch (e) {}
      }
      document.addEventListener('touchstart', reportContextImage, { capture: true, passive: true });
      document.addEventListener('contextmenu', reportContextImage, { capture: true, passive: true });

      document.addEventListener('click', function(ev) {
        try {
          var target = ev.target;
          if (!target || target.tagName !== 'IMG') return;
          var rect = target.getBoundingClientRect();
          if (rect.width < 64 || rect.height < 64) return;
          if (target.closest('a, button, [role="button"], [onclick], [tabindex], input, label, form')) return;
          if (window.getComputedStyle && window.getComputedStyle(target).cursor === 'pointer') return;
          var src = target.currentSrc || target.src;
          if (!src || !/^https?:/i.test(src)) return;
          window.webkit.messageHandlers.parrotBridge.postMessage({
            type: 'imageTapped',
            url: src,
            alt: (target.alt || '').slice(0, 120)
          });
        } catch (e) {}
      }, { capture: false, passive: true });
    })();
    """

    static func makeTrackerObserverUserScript() -> WKUserScript {
        WKUserScript(source: trackerObserverJS, injectionTime: .atDocumentStart, forMainFrameOnly: true)
    }

    /// In sideloaded / non-default-browser WKWebViews (without Apple's restricted
    /// `com.apple.developer.web-browser` entitlement), WebKit's Passkey / WebAuthn
    /// calls hang indefinitely on sites like Instagram's `two_step_verification`
    /// screen. Keeping `window.PublicKeyCredential` defined (so React never throws
    /// `TypeError`), reporting platform/conditional passkey capabilities as `false`,
    /// and immediately rejecting both `navigator.credentials.get` and `.create` for
    /// `options.publicKey` with `NotAllowedError` triggers instant password/2FA
    /// fallback while keeping password autofill, cookies, and normal logins intact.
    static let webAuthnFallbackJS = """
    (() => {
      if (window.__pwPasskeyFallbackInstalled) return;
      window.__pwPasskeyFallbackInstalled = true;

      // 1. Report no platform passkey authenticator (keep window.PublicKeyCredential defined)
      if (typeof window.PublicKeyCredential !== 'undefined' && window.PublicKeyCredential) {
        const PKC = window.PublicKeyCredential;
        const resolveFalse = () => Promise.resolve(false);
        const resolveEmptyCaps = () => Promise.resolve({
          conditionalCreate: false,
          conditionalGet: false,
          hybridTransport: false,
          passkeyPlatformAuthenticator: false,
          userVerifyingPlatformAuthenticator: false,
          relatedOrigins: false,
          signalAllAcceptedCredentials: false,
          signalCurrentUserDetails: false,
          signalUnknownCredential: false
        });

        try {
          PKC.isUserVerifyingPlatformAuthenticatorAvailable = resolveFalse;
        } catch (e) {
          try {
            Object.defineProperty(PKC, 'isUserVerifyingPlatformAuthenticatorAvailable', {
              configurable: true,
              writable: true,
              value: resolveFalse
            });
          } catch (e2) {}
        }

        try {
          if (typeof PKC.isConditionalMediationAvailable === 'function') {
            PKC.isConditionalMediationAvailable = resolveFalse;
          }
        } catch (e) {
          try {
            Object.defineProperty(PKC, 'isConditionalMediationAvailable', {
              configurable: true,
              writable: true,
              value: resolveFalse
            });
          } catch (e2) {}
        }

        try {
          if (typeof PKC.getClientCapabilities === 'function') {
            PKC.getClientCapabilities = resolveEmptyCaps;
          }
        } catch (e) {
          try {
            Object.defineProperty(PKC, 'getClientCapabilities', {
              configurable: true,
              writable: true,
              value: resolveEmptyCaps
            });
          } catch (e2) {}
        }
      }

      // 2. Reject any WebAuthn get() or create() calls with options.publicKey immediately
      if (navigator.credentials) {
        const creds = navigator.credentials;
        const origGet = typeof creds.get === 'function' ? creds.get.bind(creds) : null;
        const origCreate = typeof creds.create === 'function' ? creds.create.bind(creds) : null;

        const installOverride = (name, origFn) => {
          const fallbackFn = function (options) {
            if (options && options.publicKey) {
              return Promise.reject(
                new DOMException('Passkeys are not supported in this WebView.', 'NotAllowedError')
              );
            }
            return origFn
              ? origFn(options)
              : Promise.reject(new DOMException('Unsupported', 'NotSupportedError'));
          };

          try {
            creds[name] = fallbackFn;
          } catch (e) {
            try {
              Object.defineProperty(creds, name, {
                configurable: true,
                writable: true,
                value: fallbackFn
              });
            } catch (e2) {
              if (typeof window.CredentialsContainer !== 'undefined' && window.CredentialsContainer.prototype) {
                try {
                  Object.defineProperty(window.CredentialsContainer.prototype, name, {
                    configurable: true,
                    writable: true,
                    value: fallbackFn
                  });
                } catch (e3) {}
              }
            }
          }
        };

        installOverride('get', origGet);
        installOverride('create', origCreate);
      }
    })();
    """

    static func makeWebAuthnFallbackUserScript() -> WKUserScript {
        WKUserScript(source: webAuthnFallbackJS, injectionTime: .atDocumentStart, forMainFrameOnly: false)
    }

    static func applyForceDarkJS(enabled: Bool) -> String {
        if !enabled {
            return """
            (function() {
              var el = document.getElementById('pw-force-dark-style');
              if (el) el.remove();
            })();
            """
        }
        return """
        (function() {
          var id = 'pw-force-dark-style';
          if (document.getElementById(id)) return;
          var style = document.createElement('style');
          style.id = id;
          style.textContent = `
            html {
              filter: invert(0.92) hue-rotate(180deg) !important;
              background: #111317 !important;
            }
            img, video, picture, canvas, svg, iframe, [style*="background-image"] {
              filter: invert(1) hue-rotate(180deg) !important;
            }
          `;
          (document.head || document.documentElement).appendChild(style);
        })();
        """
    }

    static func applyReaderModeJS(enabled: Bool, theme: ReaderTheme, font: ReaderFont, fontSize: Double) -> String {
        if !enabled {
            return """
            (function() {
              var overlay = document.getElementById('pw-reader-overlay');
              if (overlay) overlay.remove();
              document.documentElement.style.overflow = '';
            })();
            """
        }

        let bg: String
        let fg: String
        let muted: String
        switch theme {
        case .light:
            bg = "#FFFFFF"; fg = "#171717"; muted = "#525252"
        case .sepia:
            bg = "#F6EFE2"; fg = "#3B2F23"; muted = "#6B5A48"
        case .dark:
            bg = "#121519"; fg = "#E5E7EB"; muted = "#9CA3AF"
        }

        let fontFamily: String
        switch font {
        case .sans:
            fontFamily = "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
        case .serif:
            fontFamily = "Georgia, 'New York', 'Times New Roman', serif"
        case .mono:
            fontFamily = "'SF Mono', ui-monospace, Menlo, monospace"
        }

        let sizePx = Int(max(13, min(32, fontSize)))

        return """
        (function() {
          var existing = document.getElementById('pw-reader-overlay');
          if (existing) existing.remove();
          var candidate = document.querySelector('article') || document.querySelector('main') || document.body;
          var title = document.title || '';
          var blocks = [];
          if (candidate) {
            var nodes = candidate.querySelectorAll('h1, h2, h3, p, blockquote, pre, ul, ol');
            nodes.forEach(function(n) {
              var text = (n.innerText || '').trim();
              if (text.length > 25 || /^H[1-3]$/.test(n.tagName)) {
                blocks.push('<' + n.tagName.toLowerCase() + '>' + n.innerHTML + '</' + n.tagName.toLowerCase() + '>');
              }
            });
          }
          if (blocks.length === 0) {
            blocks.push('<p>' + ((document.body && document.body.innerText) ? document.body.innerText.slice(0, 12000).replace(/\\n/g, '<br>') : 'No readable article content found.') + '</p>');
          }
          var overlay = document.createElement('div');
          overlay.id = 'pw-reader-overlay';
          overlay.style.cssText = 'position:fixed;inset:0;z-index:2147483646;overflow-y:auto;-webkit-overflow-scrolling:touch;background:\(bg);color:\(fg);font-family:\(fontFamily);font-size:\(sizePx)px;line-height:1.7;padding:36px 22px 84px 22px;';
          var inner = document.createElement('div');
          inner.style.cssText = 'max-width:720px;margin:0 auto;';
          inner.innerHTML = '<div style="font-size:13px;color:\(muted);margin-bottom:8px;">' + location.hostname + '</div>' +
            '<h1 style="font-size:1.7em;line-height:1.25;margin:0 0 20px 0;">' + title.replace(/</g, '&lt;') + '</h1>' +
            blocks.join('');
          inner.querySelectorAll('img').forEach(function(img) {
            img.style.maxWidth = '100%';
            img.style.height = 'auto';
            img.style.borderRadius = '8px';
          });
          overlay.appendChild(inner);
          document.documentElement.appendChild(overlay);
          document.documentElement.style.overflow = 'hidden';
        })();
        """
    }

    static let extractTranslatableNodesJS = """
    (function() {
      var skip = { SCRIPT: 1, STYLE: 1, NOSCRIPT: 1, CODE: 1, PRE: 1, SVG: 1, TEXTAREA: 1, INPUT: 1 };
      window.__pwTransNodes = window.__pwTransNodes || [];
      window.__pwTransOriginals = window.__pwTransOriginals || [];
      window.__pwTransSeen = window.__pwTransSeen || new WeakSet();
      var walker = document.createTreeWalker(document.body || document.documentElement, NodeFilter.SHOW_TEXT, null);
      var node;
      while ((node = walker.nextNode())) {
        if (window.__pwTransSeen.has(node)) continue;
        var parent = node.parentElement;
        if (!parent || skip[parent.tagName]) continue;
        var txt = node.nodeValue || '';
        if (txt.trim().length < 2) continue;
        window.__pwTransSeen.add(node);
        window.__pwTransNodes.push(node);
        window.__pwTransOriginals.push(txt);
        if (window.__pwTransNodes.length >= 600) break;
      }
      return window.__pwTransOriginals;
    })();
    """

    static let installTranslationMutationObserverJS = """
    (function() {
      if (window.__pwTransObserver) return;
      var debounce = null;
      window.__pwTransObserver = new MutationObserver(function(mutations) {
        var added = false;
        for (var i = 0; i < mutations.length; i++) {
          if (mutations[i].addedNodes && mutations[i].addedNodes.length > 0) {
            added = true;
            break;
          }
        }
        if (!added) return;
        clearTimeout(debounce);
        debounce = setTimeout(function() {
          try {
            window.webkit.messageHandlers.parrotBridge.postMessage({ type: 'dynamicContentAdded' });
          } catch (e) {}
        }, 900);
      });
      if (document.body) {
        window.__pwTransObserver.observe(document.body, { childList: true, subtree: true });
      }
    })();
    """

    static func applyTranslatedTextsJS(_ texts: [String]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: texts, options: []),
              let json = String(data: data, encoding: .utf8) else {
            return ""
        }
        return """
        (function(items) {
          var nodes = window.__pwTransNodes || [];
          for (var i = 0; i < Math.min(nodes.length, items.length); i++) {
            if (typeof items[i] === 'string' && items[i].length > 0) {
              nodes[i].nodeValue = items[i];
            }
          }
        })(\(json));
        """
    }

    static let restoreTranslatedPageJS = """
    (function() {
      if (window.__pwTransObserver) {
        window.__pwTransObserver.disconnect();
        window.__pwTransObserver = null;
      }
      var nodes = window.__pwTransNodes || [];
      var origs = window.__pwTransOriginals || [];
      for (var i = 0; i < Math.min(nodes.length, origs.length); i++) {
        nodes[i].nodeValue = origs[i];
      }
    })();
    """

    static func autofillCredentialsJS(username: String, password: String) -> String {
        let userData = (try? JSONSerialization.data(withJSONObject: [username])) ?? Data("[\"\"]".utf8)
        let passData = (try? JSONSerialization.data(withJSONObject: [password])) ?? Data("[\"\"]".utf8)
        let userJSON = String(data: userData, encoding: .utf8) ?? "[\"\"]"
        let passJSON = String(data: passData, encoding: .utf8) ?? "[\"\"]"
        return """
        (function(uArr, pArr) {
          var u = uArr[0], p = pArr[0];
          function setVal(el, val) {
            if (!el) return;
            var proto = Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype, 'value');
            if (proto && proto.set) { proto.set.call(el, val); } else { el.value = val; }
            el.dispatchEvent(new Event('input', { bubbles: true }));
            el.dispatchEvent(new Event('change', { bubbles: true }));
          }
          var pwField = document.querySelector('input[type="password"]');
          var userField = document.querySelector('input[type="email"], input[autocomplete="username"], input[name*="user" i], input[name*="email" i], input[type="text"]');
          setVal(userField, u);
          setVal(pwField, p);
          return Boolean(pwField || userField);
        })(\(userJSON), \(passJSON));
        """
    }

    static func findInPageCountJS(query: String, caseSensitive: Bool) -> String {
        let qData = (try? JSONSerialization.data(withJSONObject: [query])) ?? Data("[\"\"]".utf8)
        let qJSON = String(data: qData, encoding: .utf8) ?? "[\"\"]"
        return """
        (function(qArr, cs) {
          var q = qArr[0];
          if (!q) return 0;
          var bodyText = (document.body && document.body.innerText) ? document.body.innerText : '';
          var haystack = cs ? bodyText : bodyText.toLowerCase();
          var needle = cs ? q : q.toLowerCase();
          var count = 0, pos = 0;
          while ((pos = haystack.indexOf(needle, pos)) !== -1) {
            count++;
            pos += needle.length;
            if (count > 999) break;
          }
          return count;
        })(\(qJSON), \(caseSensitive ? "true" : "false"));
        """
    }

    static let extractFaviconURLJS = """
    (function() {
      var selectors = [
        'link[rel="apple-touch-icon"]',
        'link[rel="apple-touch-icon-precomposed"]',
        'link[rel="icon"][sizes*="64"]',
        'link[rel="icon"][sizes*="48"]',
        'link[rel="icon"][sizes*="32"]',
        'link[rel="icon"]',
        'link[rel="shortcut icon"]'
      ];
      for (var i = 0; i < selectors.length; i++) {
        var el = document.querySelector(selectors[i]);
        if (el && el.href) return el.href;
      }
      return '';
    })();
    """
}
