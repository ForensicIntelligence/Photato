#!/usr/bin/env python3
"""Zero-dependency static server + CORS-free local reverse proxy for Photato /v1 and Adobe Photoshop API v2 Web Studios.

Usage:
  python3 web-studio/serve.py [--port 8787] [--photato-url http://127.0.0.1:49152]

Proxy routes (forwarded transparently with all auth headers):
  /proxy/photato/<path>  ->  Target URL specified in X-Proxy-Target header (or --photato-url)
  /proxy/adobe/<path>    ->  https://image.adobe.io/<path> (or X-Proxy-Target header)
"""

import argparse
import http.server
import os
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent


class StudioHandler(http.server.SimpleHTTPRequestHandler):
    default_photato = "http://127.0.0.1:49152"

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(ROOT), **kwargs)

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Authorization, Content-Type, x-api-key, X-Proxy-Target, X-Photato-Open-Format, X-Photato-Revision, X-Photato-Engine-Mode, X-Photato-Viewport")
        self.end_headers()

    def _proxy(self, method: str):
        if self.path.startswith("/proxy/photato/"):
            rel = self.path[len("/proxy/photato"):]
            base = (self.headers.get("X-Proxy-Target") or self.default_photato).rstrip("/")
        elif self.path.startswith("/proxy/adobe/"):
            rel = self.path[len("/proxy/adobe"):]
            base = (self.headers.get("X-Proxy-Target") or "https://image.adobe.io").rstrip("/")
        else:
            return False

        target_url = base + rel
        length = int(self.headers.get("Content-Length", "0") or "0")
        body = self.rfile.read(length) if length > 0 else None

        fwd_headers = {}
        for h in ("Authorization", "Content-Type", "Accept", "x-api-key", "X-Photato-Open-Format", "X-Photato-Revision", "X-Photato-Engine-Mode", "X-Photato-Viewport"):
            val = self.headers.get(h)
            if val:
                fwd_headers[h] = val

        req = urllib.request.Request(target_url, data=body, headers=fwd_headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                data = resp.read()
                self.send_response(resp.status)
                ctype = resp.headers.get("Content-Type", "application/octet-stream")
                self.send_header("Content-Type", ctype)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)
        except urllib.error.HTTPError as e:
            data = e.read()
            self.send_response(e.code)
            self.send_header("Content-Type", e.headers.get("Content-Type", "application/json"))
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        except Exception as e:
            msg = f'{{"error": "Proxy error reaching {target_url}: {e}"}}'.encode("utf-8")
            self.send_response(502)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(msg)))
            self.end_headers()
            self.wfile.write(msg)
        return True

    def do_GET(self):
        if self._proxy("GET"):
            return
        super().do_GET()

    def do_POST(self):
        if self._proxy("POST"):
            return
        self.send_error(405, "POST only supported on /proxy/* routes")


def main():
    parser = argparse.ArgumentParser(description="Serve Photato & Adobe API Web Studios with CORS-free API proxy.")
    parser.add_argument("--port", type=int, default=8787, help="Local HTTP port (default: 8787)")
    parser.add_argument("--photato-url", default="http://127.0.0.1:49152", help="Default Photato API base URL")
    args = parser.parse_args()
    StudioHandler.default_photato = args.photato_url
    os.chdir(ROOT)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", args.port), StudioHandler)
    print(f"Photato & Adobe Web Studio running at http://127.0.0.1:{args.port}/")
    print(f"  - Compare Hub:        http://127.0.0.1:{args.port}/index.html")
    print(f"  - Photato /v1 Studio: http://127.0.0.1:{args.port}/photato-api-studio.html")
    print(f"  - Adobe v2 Studio:    http://127.0.0.1:{args.port}/adobe-api-studio.html")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped.")


if __name__ == "__main__":
    main()
