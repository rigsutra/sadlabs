#!/usr/bin/env python3
"""SadLabs progress dashboard. Run via: ./sad ui [port]  (serves on 127.0.0.1 only)."""
import json, os, re, subprocess, sys, time, webbrowser
from datetime import datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SAD = os.path.join(ROOT, "sad")
STATE = os.path.join(ROOT, ".state")
UI = os.path.join(ROOT, "ui", "index.html")
LESSONS = os.path.join(ROOT, "lessons")
CURRICULUM = os.path.join(ROOT, "curriculum.txt")
LEVEL_RANK = {"easy": 1, "medium": 2, "hard": 3, "master": 4}
ANSI = re.compile(r"\x1b\[[0-9;]*m")
_meta = {"t": 0, "data": []}


def sad(*args, timeout=20):
    r = subprocess.run([SAD, *args], cwd=ROOT, capture_output=True, text=True, timeout=timeout)
    return ANSI.sub("", r.stdout + r.stderr).strip()


def scenarios():
    if time.time() - _meta["t"] > 30:
        out = subprocess.run([SAD, "meta"], cwd=ROOT, capture_output=True, text=True).stdout
        rows = []
        for rec in out.split("\x1e"):
            f = rec.split("\x1f")
            if len(f) >= 8:
                rows.append(dict(id=f[0], topic=f[1], level=f[2], type=f[3], time=int(f[4] or 0),
                                 title=f[5], desc=f[6], hints=int(f[7] or 0)))
        _meta.update(t=time.time(), data=rows)
    return _meta["data"]


def read(name):
    try:
        with open(os.path.join(STATE, name)) as fh:
            return fh.read()
    except FileNotFoundError:
        return ""


def curriculum():
    stages = []
    try:
        with open(CURRICULUM) as fh:
            for line in fh:
                if not line.strip() or line.startswith("#"):
                    continue
                n, title, skill, topics, blurb = (line.rstrip("\n").split("|") + [""] * 5)[:5]
                stages.append(dict(stage=int(n), title=title, skill=skill, topics=topics.split(), blurb=blurb))
    except FileNotFoundError:
        pass
    return stages


def lessons():
    out = {}
    if os.path.isdir(LESSONS):
        for f in sorted(os.listdir(LESSONS)):
            if f.endswith(".md"):
                with open(os.path.join(LESSONS, f)) as fh:
                    out[f[:-3]] = fh.readline().lstrip("# ").strip()
    return out


def state():
    if read("current").strip():
        subprocess.run([SAD, "sync"], cwd=ROOT, capture_output=True, timeout=10)
    progress = {}
    for line in read("progress").splitlines():
        p = line.split(" ", 1)
        if len(p) == 2:
            progress[p[0]] = p[1]
    stats = {}
    for line in read("events").splitlines():
        p = line.split()
        if len(p) < 3:
            continue
        ts, ev, sid = int(p[0]), p[1], p[2]
        s = stats.setdefault(sid, dict(attempts=0, hints=0, solution=False, first=None, solved_ts=None, help_before_solve=False))
        if ev == "start":
            s["attempts"] += 1
            s["first"] = s["first"] or ts
        elif ev == "hint":
            s["hints"] = max(s["hints"], int(p[3]) if len(p) > 3 else 1)
            if not s["solved_ts"]:
                s["help_before_solve"] = True
        elif ev == "solution":
            s["solution"] = True
            if not s["solved_ts"]:
                s["help_before_solve"] = True
        elif ev == "solved":
            s["solved_ts"] = s["solved_ts"] or ts
    rows = []
    for m in scenarios():
        s = stats.get(m["id"], {})
        solved_at = progress.get(m["id"])
        solved_ts = s.get("solved_ts")
        if solved_at and not solved_ts:
            try:
                solved_ts = int(datetime.strptime(solved_at, "%Y-%m-%d %H:%M").timestamp())
            except ValueError:
                pass
        sc = read(f"score.{m['id']}").split()
        rows.append(dict(m, solved=bool(solved_at), solved_ts=solved_ts,
                         score=[int(sc[0]), int(sc[1])] if len(sc) == 2 else None,
                         attempts=s.get("attempts", 0), hints_used=s.get("hints", 0),
                         solution_viewed=s.get("solution", False),
                         clean=bool(solved_at) and not s.get("help_before_solve", False),
                         first_start=s.get("first")))
    cur = read("current").strip()
    running = False
    try:
        r = subprocess.run(["docker", "inspect", "-f", "{{.State.Running}}", "sadlab"], capture_output=True, text=True, timeout=5)
        running = r.stdout.strip() == "true"
    except Exception:
        pass
    stages = curriculum()
    order = {t: s["stage"] * 100 + i for s in stages for i, t in enumerate(s["topics"])}
    rows.sort(key=lambda r: (order.get(r["topic"], 9999), LEVEL_RANK.get(r["level"], 9), r["id"]))
    nxt = next((r["id"] for r in rows if not r["solved"]), None)
    return dict(scenarios=rows, current=cur if running else None, now=int(time.time()),
                stages=stages, lessons=lessons(), next=nxt)


def open_terminal(cmd):
    script = f'tell application "Terminal"\n activate\n do script "cd {json.dumps(ROOT)[1:-1]} && {cmd}"\nend tell'
    subprocess.Popen(["osascript", "-e", script])


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def send(self, code, body, ctype="application/json"):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/" or self.path.startswith("/?"):
            with open(UI, "rb") as fh:
                return self.send(200, fh.read(), "text/html; charset=utf-8")
        if self.path == "/api/state":
            return self.send(200, state())
        if self.path.startswith("/api/lesson?topic="):
            topic = self.path.split("=", 1)[1]
            f = os.path.join(LESSONS, topic + ".md")
            if not re.fullmatch(r"[a-z0-9-]+", topic) or not os.path.isfile(f):
                return self.send(404, {"error": "no such lesson"})
            with open(f) as fh:
                return self.send(200, {"topic": topic, "markdown": fh.read()})
        self.send(404, {"error": "not found"})

    def do_POST(self):
        # only accept same-origin requests from the dashboard itself
        origin = self.headers.get("Origin", "")
        if origin and not re.match(r"^http://(127\.0\.0\.1|localhost):\d+$", origin):
            return self.send(403, {"error": "forbidden"})
        n = int(self.headers.get("Content-Length", 0) or 0)
        try:
            body = json.loads(self.rfile.read(n) or b"{}")
        except ValueError:
            body = {}
        sid = body.get("id", "")
        ids = {s["id"] for s in scenarios()}
        if self.path == "/api/stop":
            return self.send(200, {"output": sad("stop")})
        if sid not in ids:
            return self.send(400, {"error": "unknown scenario"})
        if self.path == "/api/start":
            open_terminal(f"./sad start {sid}")
            return self.send(200, {"output": f"Opening Terminal: ./sad start {sid}"})
        if self.path == "/api/hint":
            return self.send(200, {"output": sad("hint", sid)})
        if self.path == "/api/solution":
            return self.send(200, {"output": sad("solution", sid)})
        self.send(404, {"error": "not found"})


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
    os.makedirs(STATE, exist_ok=True)
    srv = ThreadingHTTPServer(("127.0.0.1", port), H)
    url = f"http://127.0.0.1:{port}/"
    print(f"SadLabs dashboard: {url}   (Ctrl+C to stop)")
    if not os.environ.get("SAD_NO_BROWSER"):
        webbrowser.open(url)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        print()


if __name__ == "__main__":
    main()
