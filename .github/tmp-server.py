import json, time, socketserver, http.server
B = 'http://127.0.0.1:8099'
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        p = self.path.split('?')[0].strip('/').split('/'); case = p[0]
        if p[1] == 'releases':
            if case == 'limit': return self.out(403, b'{"message":"API rate limit exceeded"}')
            if case == 'badjson': return self.out(200, b'<html>login to wifi</html>')
            if case == 'stallapi': time.sleep(300); return
            a = {'name': 'thorium_AVX2_mini_installer.exe', 'browser_download_url': f'{B}/{case}/file.exe', 'digest': None if case == 'nodigest' else 'sha256:' + 'a' * 64}
            r = {'tag_name': 'M999.0.1.2', 'draft': False, 'prerelease': case == 'prerelease', 'assets': [] if case == 'noassets' else [a]}
            return self.out(200, json.dumps([r]).encode())
        if case == 'missing': return self.out(404, b'no')
        if case == 'err500': return self.out(500, b'no')
        if case == 'corrupt': return self.out(200, b'MZ' + b'x' * 3000000)
        self.send_response(200); self.send_header('Content-Length', '50000000'); self.end_headers()
        self.wfile.write(b'x' * 1000000); self.wfile.flush()
        if case.startswith('stall'): time.sleep(300)
    def out(self, c, b):
        self.send_response(c); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
class S(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True
S(('127.0.0.1', 8099), H).serve_forever()
