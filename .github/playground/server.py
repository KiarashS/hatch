"""A page that reports every event it receives, written to events.txt."""
import http.server, socketserver, sys
PAGE = b"""<!doctype html><title>Event page</title><link rel="apple-touch-icon" href="/icon.png"><meta name=viewport content="width=device-width">
<body style="margin:0;height:3000px;background:linear-gradient(#fec,#8cf)"><input id=i style="position:fixed;top:62%;left:0;width:60%;font:20px sans-serif;z-index:2"><textarea id=t spellcheck=false autocorrect=off autocapitalize=off style="position:fixed;inset:0;width:100%;height:60%;font:24px sans-serif">box</textarea>
<a id=a href="#clicked" style="position:fixed;bottom:0;left:0;right:0;height:35%;background:#264;color:#fff;font:30px sans-serif;display:block">link</a><script>
let last={};function s(m){navigator.sendBeacon('/e',m)}
for(const n of ['mousedown','mouseup','click','keydown','input','copy','paste','focus','blur','wheel','mousemove','mouseover'])addEventListener(n,e=>{
 const now=Date.now();if(['mousemove','wheel','mouseover'].includes(n)&&now-(last[n]||0)<400)return;last[n]=now;
 s(n+' target='+(e.target.id||e.target.nodeName||'window')+' key='+(e.key||'')+' at='+(e.clientX??'')+','+(e.clientY??'')+' value='+t.value+'|'+i.value)},true);
let fr=0,n=0;(function r(){fr++;requestAnimationFrame(r)})();
setInterval(()=>{const a=document.activeElement;s('pulse focus='+document.hasFocus()+' active='+(a.id||a.nodeName)+' visible='+document.visibilityState+' frames='+fr);fr=0},2000);
addEventListener('input',()=>{n++;document.title='('+n+') Events '+n;history.replaceState(0,'','?n='+n)});
s('loaded '+innerWidth+'x'+innerHeight+' focus='+document.hasFocus())</script>"""
import struct, zlib
def chunk(k, d): return struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
ICON = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 180, 180, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(b"".join(b"\0" + bytes(c for x in range(180) for c in ((255, 200, 0) if (x // 45 + y // 45) % 2 else (0, 90, 200))) for y in range(180)))) + chunk(b"IEND", b"")
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        icon = self.path == "/icon.png"
        open(sys.argv[1], "a").write("GET " + self.path + " " + self.headers.get("Host", "") + "\n")
        self.send_response(200); self.send_header("Content-Type", "image/png" if icon else "text/html"); self.end_headers()
        self.wfile.write(ICON if icon else PAGE)
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode()
        open(sys.argv[1], "a").write(body + "\n"); self.send_response(204); self.end_headers()
    def log_message(self, *a): pass
class S(socketserver.ThreadingTCPServer):
    # HTTPServer looks its own name up, which makes macOS ask about the local network.
    allow_reuse_address = daemon_threads = True
S(("127.0.0.1", 8123), H).serve_forever()
