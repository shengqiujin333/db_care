#!/usr/bin/env python3
"""Minimal local /upload_data stub for the iOS simulator integration test.
Records each request (method, headers, body) and returns a fixed HTTP status.
This is a test fixture, not the production service.
"""
import argparse
import json
import http.server
import socketserver

LOG = "/tmp/upload_stub_requests.log"


class Handler(http.server.BaseHTTPRequestHandler):
    mode = 200

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0") or "0")
        body = self.rfile.read(length)
        record = {
            "method": self.command,
            "path": self.path,
            "headers": {k: v for k, v in self.headers.items()},
            "body": body.decode("utf-8", "replace"),
        }
        with open(LOG, "a", encoding="utf-8") as fh:
            fh.write(json.dumps(record, ensure_ascii=False) + "\n")
        self.send_response(self.mode)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(b"{}")

    def log_message(self, fmt, *args):
        return


class StubServer(socketserver.TCPServer):
    # Consecutive test runs reuse port 18080; avoid TIME_WAIT bind failures.
    allow_reuse_address = True


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", type=int, default=200)
    parser.add_argument("--port", type=int, default=18080)
    args = parser.parse_args()
    Handler.mode = args.mode
    with StubServer(("127.0.0.1", args.port), Handler) as httpd:
        print("stub listening mode=%d port=%d" % (args.mode, args.port), flush=True)
        httpd.serve_forever()


if __name__ == "__main__":
    main()
