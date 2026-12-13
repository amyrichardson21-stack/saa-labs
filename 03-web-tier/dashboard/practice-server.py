# A free practice copy of the Project 03 web servers, running on your own Mac.
# It answers /whoami like the real servers do, taking turns between pretend
# servers in two AZs, so you can build and test app.js without touching AWS.
#
# Run it from this folder:   python3 practice-server.py
# Then open:                 http://localhost:8000
# Stop it with Control + C.
import itertools, json, random, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HERE = Path(__file__).parent

def new_server(az):
    return {"instance": "i-0" + "".join(random.choice("0123456789abcdef") for _ in range(16)), "az": az}

servers = [new_server("us-east-2a"), new_server("us-east-2b")]
turn = itertools.count()
last_swap = time.time()

def whoami():
    # Every 45 seconds one pretend server "dies" and Auto Scaling "replaces" it,
    # just like when you terminate one in the real project.
    global last_swap
    if time.time() - last_swap > 45:
        dead = random.randrange(len(servers))
        print("Practice server: replacing", servers[dead]["instance"])
        servers[dead] = new_server(servers[dead]["az"])
        last_swap = time.time()
    return servers[next(turn) % len(servers)]

PAGE = ("<!doctype html><title>saa-labs practice</title>"
        "<body style='font-family:system-ui;max-width:40rem;margin:3rem auto'>"
        "<h1>Practice page (on your Mac)</h1>"
        "<p>This stands in for the real load balancer page.</p>"
        "<div id='dashboard'></div><script src='/app.js'></script></body>")

class Handler(BaseHTTPRequestHandler):
    def send(self, body, content_type):
        self.send_response(200)
        self.send_header("Content-Type", content_type)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/whoami":
            self.send(json.dumps(whoami()).encode(), "application/json")
        elif self.path == "/app.js":
            self.send((HERE / "app.js").read_bytes(), "application/javascript")  # re-read every time, so just save and refresh
        else:
            self.send(PAGE.encode(), "text/html")

    def log_message(self, *args):
        pass

print("Practice server running: open http://localhost:8000  (Control + C to stop)")
ThreadingHTTPServer(("127.0.0.1", 8000), Handler).serve_forever()
