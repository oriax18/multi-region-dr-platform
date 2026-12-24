#!/usr/bin/env python3
import base64
import json
import os
import subprocess
import urllib.parse
import urllib.request
from http.server import HTTPServer, SimpleHTTPRequestHandler

PORT = int(os.getenv("STATUS_PORT", "8090"))
JENKINS_URL = os.getenv("JENKINS_URL", "http://127.0.0.1:8080")
JENKINS_JOB = os.getenv("JENKINS_JOB", "multi-region-dr-platform")
JENKINS_USER = os.getenv("JENKINS_USER", "")
JENKINS_TOKEN = os.getenv("JENKINS_TOKEN", "")
ECR_MODE = os.getenv("ECR_MODE", "local").lower()  # "local" (default) or "aws"
AWS_ENDPOINT_URL = os.getenv("AWS_ENDPOINT_URL", "http://localhost:4566")
AWS_PROFILE = os.getenv("AWS_PROFILE", "")
PROM_URL = os.getenv("PROM_URL", "http://localhost:9090")
GRAFANA_URL = os.getenv("GRAFANA_URL", "http://localhost:3000")
RPS_QUERY = os.getenv("PROM_RPS_QUERY", "sum(rate(http_requests_total[1m]))")
REGION_RPS_QUERY = os.getenv("PROM_REGION_RPS_QUERY", "sum by (region) (rate(http_requests_total[1m]))")


def http_get_json(url, headers=None, timeout=3):
    req = urllib.request.Request(url, headers=headers or {})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return {"ok": True, "data": json.loads(resp.read().decode("utf-8"))}
    except Exception as exc:
        return {"ok": False, "error": str(exc)}


def get_jenkins_status():
    headers = {}
    if JENKINS_USER and JENKINS_TOKEN:
        token = base64.b64encode(f"{JENKINS_USER}:{JENKINS_TOKEN}".encode()).decode()
        headers["Authorization"] = f"Basic {token}"

    api = f"{JENKINS_URL}/job/{JENKINS_JOB}/lastBuild/api/json"
    res = http_get_json(api, headers=headers)
    if not res["ok"]:
        return {"online": False, "url": f"{JENKINS_URL}/job/{JENKINS_JOB}", "error": res["error"]}

    d = res["data"]
    return {
        "online": True,
        "url": d.get("url", f"{JENKINS_URL}/job/{JENKINS_JOB}"),
        "number": d.get("number"),
        "building": d.get("building", False),
        "result": d.get("result") or ("BUILDING" if d.get("building") else "UNKNOWN"),
        "duration_ms": d.get("duration", 0),
    }


def get_ecr_region(region):
    cmd = ["aws"]
    if ECR_MODE == "local" and AWS_ENDPOINT_URL:
        cmd.extend(["--endpoint-url", AWS_ENDPOINT_URL])
    cmd.extend([
        "--region", region,
        "ecr", "describe-repositories",
        "--repository-names", "orders-api",
    ])

    env = os.environ.copy()
    if AWS_PROFILE:
        env["AWS_PROFILE"] = AWS_PROFILE
    if ECR_MODE == "local":
        env.setdefault("AWS_ACCESS_KEY_ID", "test")
        env.setdefault("AWS_SECRET_ACCESS_KEY", "test")

    try:
        out = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=5)
        if out.returncode != 0:
            err_lines = [line.strip() for line in out.stderr.splitlines() if line.strip()]
            return {"ok": False, "error": err_lines[-1] if err_lines else "AWS CLI error"}
        repos = json.loads(out.stdout).get("repositories", [])
        if not repos:
            return {"ok": False, "error": "orders-api not found"}
        r = repos[0]
        return {
            "ok": True,
            "uri": r.get("repositoryUri"),
            "mutability": r.get("imageTagMutability"),
            "scan_on_push": r.get("imageScanningConfiguration", {}).get("scanOnPush", False),
        }
    except Exception as exc:
        return {"ok": False, "error": str(exc)}


def query_prom(expr):
    q = urllib.parse.urlencode({"query": expr})
    return http_get_json(f"{PROM_URL}/api/v1/query?{q}")


def get_prometheus_status():
    up_res = query_prom("up")
    if not up_res["ok"]:
        return {
            "online": False,
            "url": PROM_URL,
            "error": up_res["error"],
            "targets_up": 0,
            "targets_total": 0,
            "total_rps": None,
            "by_region": {},
        }

    up_items = up_res["data"].get("data", {}).get("result", [])
    up_count = sum(1 for item in up_items if item.get("value", [None, "0"])[1] == "1")

    total_rps = None
    rps_res = query_prom(RPS_QUERY)
    if rps_res["ok"]:
        vals = rps_res["data"].get("data", {}).get("result", [])
        if vals:
            total_rps = round(float(vals[0]["value"][1]), 3)

    by_region = {}
    reg_res = query_prom(REGION_RPS_QUERY)
    if reg_res["ok"]:
        for item in reg_res["data"].get("data", {}).get("result", []):
            reg = item.get("metric", {}).get("region", "unknown")
            by_region[reg] = round(float(item["value"][1]), 3)

    return {
        "online": True,
        "url": PROM_URL,
        "targets_up": up_count,
        "targets_total": len(up_items),
        "total_rps": total_rps,
        "by_region": by_region,
    }


class Handler(SimpleHTTPRequestHandler):
    def do_GET(self):
        path = urllib.parse.urlparse(self.path).path
        if path == "/favicon.ico":
            self.send_response(204)
            self.end_headers()
            return
        if path == "/api/status":
            primary = get_ecr_region("us-east-1")
            secondary = get_ecr_region("us-west-2")
            prom = get_prometheus_status()

            reg_rps = prom.get("by_region") or {}
            if reg_rps:
                active_region = max(reg_rps, key=reg_rps.get)
            elif primary["ok"]:
                active_region = "us-east-1"
            elif secondary["ok"]:
                active_region = "us-west-2"
            else:
                active_region = "offline"

            payload = {
                "active_region": active_region,
                "ecr_mode": ECR_MODE,
                "jenkins": get_jenkins_status(),
                "ecr": {"us-east-1": primary, "us-west-2": secondary},
                "kubernetes": {"status": "PLANNED", "note": "Future phase (not yet wired to this repo)"},
                "prometheus": prom,
                "grafana_url": GRAFANA_URL,
            }
            body = json.dumps(payload).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(body)
            return
        super().do_GET()


if __name__ == "__main__":
    print(f"DR Dashboard (mode={ECR_MODE}) running at http://127.0.0.1:{PORT}")
    HTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
