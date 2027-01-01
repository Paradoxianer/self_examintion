{{flutter_js}}
{{flutter_build_config}}

// Everything is served from our own host. By default Flutter fetches its
// rendering engine and fonts from Google servers (gstatic.com), which would
// send every visitor's IP address there. The fonts are added to the build by
// scripts/fetch_web_fonts.py; the CSP in index.html blocks anything external.
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: "canvaskit/",
    fontFallbackBaseUrl: "fallback-fonts/",
  },
});
