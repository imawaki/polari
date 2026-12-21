#!/usr/bin/env python3
"""Minimal path-style S3 stand-in for local Polari testing. Not for production."""

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlparse
import os

ROOT = Path(__file__).resolve().parent.parent / ".mock-s3"
BUCKET_DEFAULT = "meters"


class Handler(BaseHTTPRequestHandler):
    def _cors(self):
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "*")
        self.send_header("Access-Control-Allow-Methods", "GET,PUT,HEAD,OPTIONS")

    def do_OPTIONS(self):
        self.send_response(204)
        self._cors()
        self.end_headers()

    def do_PUT(self):
        bucket, key = self._bucket_key()
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length)
        path = ROOT / bucket / key
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(body)
        self.send_response(200)
        self._cors()
        self.end_headers()

    def do_GET(self):
        parsed = urlparse(self.path)
        query = parse_qs(parsed.query)
        bucket, key = self._bucket_key()
        if query.get("list-type") == ["2"] or "prefix" in query:
            prefix = unquote(query.get("prefix", [""])[0])
            base = ROOT / bucket
            keys = []
            if base.exists():
                for file in base.rglob("*"):
                    if file.is_file():
                        rel = str(file.relative_to(base)).replace(os.sep, "/")
                        if rel.startswith(prefix):
                            keys.append(rel)
            xml = ["<ListBucketResult>"]
            for item in keys:
                xml.append(f"<Contents><Key>{item}</Key></Contents>")
            xml.append("</ListBucketResult>")
            body = "".join(xml).encode()
            self.send_response(200)
            self._cors()
            self.send_header("Content-Type", "application/xml")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        path = ROOT / bucket / key
        if not path.is_file():
            self.send_response(404)
            self._cors()
            self.end_headers()
            return
        body = path.read_bytes()
        self.send_response(200)
        self._cors()
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_HEAD(self):
        bucket, key = self._bucket_key()
        path = ROOT / bucket / key
        self.send_response(200 if path.is_file() else 404)
        self._cors()
        self.end_headers()

    def _bucket_key(self):
        parts = [unquote(part) for part in urlparse(self.path).path.split("/") if part]
        if not parts:
            return BUCKET_DEFAULT, ""
        return parts[0], "/".join(parts[1:])

    def log_message(self, format, *args):
        print("[%s] %s" % (self.log_date_time_string(), format % args))


if __name__ == "__main__":
    ROOT.mkdir(parents=True, exist_ok=True)
    server = ThreadingHTTPServer(("127.0.0.1", 9000), Handler)
    print("Mock S3 on http://127.0.0.1:9000 bucket=meters")
    server.serve_forever()
