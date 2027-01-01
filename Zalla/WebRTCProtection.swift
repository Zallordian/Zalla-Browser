import Foundation

/// Stops pages from learning the device IP through WebRTC. On by default.
enum WebRTCProtection {
    static let storageKey = "shieldBlockWebRTCLeaks"

    static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: storageKey) as? Bool ?? true
    }

    /// Removes host, server-reflexive, and peer-reflexive candidates, and blanks connection addresses.
    /// Relay candidates stay, so a call that can use a relay still has a path.
    static func sanitizeSDP(_ sdp: String) -> String {
        let newline = sdp.contains("\r\n") ? "\r\n" : "\n"
        let lines = sdp.components(separatedBy: newline)
        let kept = lines.compactMap { line -> String? in
            let bare = line.hasSuffix("\r") ? String(line.dropLast()) : line
            let lower = bare.lowercased()
            if lower.hasPrefix("a=candidate:") {
                return lower.contains(" typ relay") ? line : nil
            }
            if lower.hasPrefix("c=in ip4 ") {
                return "c=IN IP4 0.0.0.0"
            }
            if lower.hasPrefix("c=in ip6 ") {
                return "c=IN IP6 0.0.0.0"
            }
            return line
        }
        return kept.joined(separator: newline)
    }

    /// Installed at document start in every frame, in the page's own JavaScript world.
    static let script = #"""
    (function () {
      if (window.__zallaWebRTCInstalled) return;
      window.__zallaWebRTCInstalled = true;
      window.__zallaBlockWebRTC = true;

      function enabled() { return window.__zallaBlockWebRTC !== false; }

      function sanitizeSDP(sdp) {
        if (!sdp || typeof sdp !== 'string') return sdp;
        var newline = sdp.indexOf('\r\n') !== -1 ? '\r\n' : '\n';
        return sdp.split(newline).filter(function (line) {
          var lower = String(line).toLowerCase();
          if (lower.indexOf('a=candidate:') === 0) return lower.indexOf(' typ relay') !== -1;
          return true;
        }).map(function (line) {
          var lower = String(line).toLowerCase();
          if (lower.indexOf('c=in ip4 ') === 0) return 'c=IN IP4 0.0.0.0';
          if (lower.indexOf('c=in ip6 ') === 0) return 'c=IN IP6 0.0.0.0';
          return line;
        }).join(newline);
      }

      function cleanDescription(desc) {
        if (!desc || !enabled()) return desc;
        var sdp = sanitizeSDP(desc.sdp || '');
        try { return new RTCSessionDescription({ type: desc.type, sdp: sdp }); }
        catch (e) { return { type: desc.type, sdp: sdp }; }
      }

      function relayOnly(config) {
        if (!enabled()) return config;
        var next = {};
        if (config && typeof config === 'object') {
          for (var key in config) {
            try { next[key] = config[key]; } catch (e) {}
          }
        }
        next.iceTransportPolicy = 'relay';
        return next;
      }

      function candidateIsRelay(candidate) {
        if (!candidate) return true;
        var text = candidate.candidate || '';
        if (!text) return true;
        return String(text).toLowerCase().indexOf(' typ relay') !== -1;
      }

      function wrapCandidateHandler(handler, pc) {
        if (typeof handler !== 'function') return handler;
        return function (event) {
          if (enabled() && event && event.candidate && !candidateIsRelay(event.candidate)) return;
          return handler.call(pc, event);
        };
      }

      function wrapPeerConnection(Native, label) {
        if (typeof Native !== 'function') return Native;

        function Wrapped(config, constraints) {
          if (!(this instanceof Wrapped)) return new Wrapped(config, constraints);
          var pc = new Native(relayOnly(config), constraints);
          var ownHandler = null;
          try {
            Object.defineProperty(pc, 'onicecandidate', {
              configurable: true,
              enumerable: true,
              get: function () { return ownHandler; },
              set: function (handler) { ownHandler = wrapCandidateHandler(handler, pc); }
            });
          } catch (e) {}

          var nativeAdd = pc.addEventListener.bind(pc);
          pc.addEventListener = function (type, listener, options) {
            if (enabled() && type === 'icecandidate' && typeof listener === 'function') {
              return nativeAdd(type, wrapCandidateHandler(listener, pc), options);
            }
            return nativeAdd(type, listener, options);
          };

          function wrapAsync(name) {
            var native = pc[name];
            if (typeof native !== 'function') return;
            pc[name] = function () {
              var result = native.apply(pc, arguments);
              if (!enabled() || !result || typeof result.then !== 'function') return result;
              return result.then(function (desc) { return cleanDescription(desc); });
            };
          }
          wrapAsync('createOffer');
          wrapAsync('createAnswer');

          var nativeSetLocal = pc.setLocalDescription;
          if (typeof nativeSetLocal === 'function') {
            pc.setLocalDescription = function (desc) {
              if (enabled() && desc && desc.sdp) desc = cleanDescription(desc);
              return nativeSetLocal.call(pc, desc);
            };
          }

          try {
            var local = Object.getOwnPropertyDescriptor(Native.prototype, 'localDescription');
            if (local && local.get) {
              Object.defineProperty(pc, 'localDescription', {
                configurable: true,
                enumerable: true,
                get: function () { return cleanDescription(local.get.call(pc)); }
              });
            }
          } catch (e) {}
          return pc;
        }

        Wrapped.prototype = Native.prototype;
        try { Object.setPrototypeOf(Wrapped, Native); } catch (e) {}
        try {
          Object.defineProperty(Wrapped, 'name', { value: label });
          Wrapped.toString = function () { return 'function ' + label + '() { [native code] }'; };
        } catch (e) {}
        return Wrapped;
      }

      try {
        if (window.RTCPeerConnection) {
          window.RTCPeerConnection = wrapPeerConnection(window.RTCPeerConnection, 'RTCPeerConnection');
        }
        if (window.webkitRTCPeerConnection) {
          window.webkitRTCPeerConnection = wrapPeerConnection(window.webkitRTCPeerConnection, 'webkitRTCPeerConnection');
        }
      } catch (e) {}
    })();
    """#

    static let disableScript = "window.__zallaBlockWebRTC = false;"
    static let enableScript = "window.__zallaBlockWebRTC = true;"
}
