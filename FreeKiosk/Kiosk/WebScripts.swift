import Foundation

/// JavaScript injected into the kiosk page. Ported from the Android `WebViewComponent.tsx`
/// so a page renders the same on both platforms.
enum WebScripts {
    /// Page zoom (Android #188, #382). Returns nil when there is nothing to do.
    ///
    /// - `standard`: CSS zoom on `<html>`. `fit`: CSS zoom on `<body>`, so dashboards re-flow.
    /// - Zoom below 100 % widens the viewport instead, so `100vh` layouts still fill the screen.
    /// - `disableUserZoom` blocks pinch and double-tap zoom.
    static func zoom(level: Int, mode: ZoomMode, disableUserZoom: Bool) -> String? {
        guard level != 100 || disableUserZoom else { return nil }
        return """
        (function() {
          var ZOOM = \(level) / 100;
          var FIT = \(mode == .fit);
          var DISABLE_USER_ZOOM = \(disableUserZoom);

          function viewportMeta() {
            var vp = document.querySelector('meta[name="viewport"]');
            if (!vp) {
              vp = document.createElement('meta');
              vp.setAttribute('name', 'viewport');
              (document.head || document.documentElement).appendChild(vp);
            }
            return vp;
          }

          if (DISABLE_USER_ZOOM) {
            document.addEventListener('touchstart', function(e) {
              if (e.touches.length > 1) { e.preventDefault(); }
            }, { passive: false });
            document.addEventListener('gesturestart', function(e) { e.preventDefault(); });
            viewportMeta().setAttribute('content',
              'width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no');
          }

          if (ZOOM < 1) {
            var applyViewport = function() {
              var content = 'width=' + Math.round(screen.width / ZOOM) +
                ', initial-scale=' + ZOOM + ', minimum-scale=' + ZOOM +
                (DISABLE_USER_ZOOM ? ', maximum-scale=' + ZOOM + ', user-scalable=no' : '');
              var vp = viewportMeta();
              if (vp.getAttribute('content') !== content) { vp.setAttribute('content', content); }
            };
            applyViewport();
            if (document.readyState === 'loading') {
              document.addEventListener('DOMContentLoaded', applyViewport);
            }
            window.addEventListener('orientationchange', function() { setTimeout(applyViewport, 300); });
          } else if (ZOOM !== 1) {
            var applyZoom = function() {
              if (FIT) {
                if (document.body) { document.body.style.zoom = String(ZOOM); }
              } else {
                document.documentElement.style.zoom = String(ZOOM);
              }
            };
            applyZoom();
            if (document.readyState === 'loading') {
              document.addEventListener('DOMContentLoaded', applyZoom);
            }
          }
        })();
        """
    }
}
