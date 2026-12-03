#!/usr/bin/env python3
# freellmapi-metrics-server - Enhanced Prometheus metrics HTTP server
import http.server
import json
import mimetypes
import os
import socketserver
import sqlite3
import subprocess
import time
from urllib.parse import urlparse

PORT = int(os.environ.get("METRICS_PORT", "9090"))
DB = "/tmp/freeapi.db"


class MetricsHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        parsed = urlparse(self.path)
        path = parsed.path

        if path == "/metrics":
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; version=0.0.4")
            self.end_headers()
            result = subprocess.run(
                [os.path.expanduser("~/.local/bin/freellmapi-metrics")],
                capture_output=True,
                text=True,
                shell=True,
            )
            self.wfile.write(result.stdout.encode())

        elif path == "/metrics/models":
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; version=0.0.4")
            self.end_headers()
            self.wfile.write(self.get_model_metrics().encode())

        elif path == "/metrics/providers":
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; version=0.0.4")
            self.end_headers()
            self.wfile.write(self.get_provider_metrics().encode())

        elif path == "/metrics/costs":
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; version=0.0.4")
            self.end_headers()
            self.wfile.write(self.get_cost_metrics().encode())

        elif path == "/metrics/streaming":
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; version=0.0.4")
            self.end_headers()
            self.wfile.write(self.get_streaming_metrics().encode())

        elif path == "/health":
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(b'{"status": "ok"}')

        elif path == "/api/status":
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(json.dumps(self.get_full_status()).encode())

        elif path == "/" or path == "/dashboard":
            self.serve_dashboard()

        else:
            # Try to serve static files
            self.serve_static(path)

    def serve_dashboard(self):
        try:
            dashboard_path = os.path.expanduser("~/freellmapi/metrics-dashboard.html")
            with open(dashboard_path) as f:
                content = f.read()
            self.send_response(200)
            self.send_header("Content-Type", "text/html")
            self.end_headers()
            self.wfile.write(content.encode())
        except Exception as e:
            self.send_response(404)
            self.end_headers()
            self.wfile.write(f"Dashboard not found: {e}".encode())

    def serve_static(self, path):
        # Remove leading slash
        if path.startswith("/"):
            path = path[1:]

        # Only allow files in the freellmapi directory
        base_dir = os.path.expanduser("~/freellmapi")
        file_path = os.path.join(base_dir, path)

        # Security: prevent directory traversal
        if not os.path.normpath(file_path).startswith(os.path.normpath(base_dir)):
            self.send_response(403)
            self.end_headers()
            return

        if os.path.isfile(file_path):
            try:
                mime_type, _ = mimetypes.guess_type(file_path)
                if not mime_type:
                    mime_type = "application/octet-stream"

                with open(file_path, "rb") as f:
                    content = f.read()

                self.send_response(200)
                self.send_header("Content-Type", mime_type)
                self.send_header("Content-Length", str(len(content)))
                self.end_headers()
                self.wfile.write(content)
            except Exception as e:
                self.send_response(500)
                self.end_headers()
                self.wfile.write(f"Error: {e}".encode())
        else:
            self.send_response(404)
            self.end_headers()

    def get_model_metrics(self):
        try:
            conn = sqlite3.connect(DB)
            c = conn.cursor()
            c.execute("""
                SELECT 
                    requested_model,
                    COUNT(*) as total,
                    SUM(CASE WHEN status='success' THEN 1 ELSE 0 END) as success,
                    SUM(CASE WHEN status!='success' THEN 1 ELSE 0 END) as failed,
                    SUM(CASE WHEN error_type='rate_limit' THEN 1 ELSE 0 END) as rate_limited,
                    ROUND(AVG(CASE WHEN status='success' THEN latency_ms END)) as avg_latency,
                    ROUND(MIN(CASE WHEN status='success' THEN latency_ms END)) as min_latency,
                    ROUND(MAX(CASE WHEN status='success' THEN latency_ms END)) as max_latency,
                    SUM(input_tokens) as total_input_tokens,
                    SUM(output_tokens) as total_output_tokens
                FROM requests 
                WHERE created_at > datetime('now', '-1 day')
                AND requested_model IS NOT NULL
                GROUP BY requested_model
                HAVING total >= 2
            """)
            rows = c.fetchall()
            conn.close()

            output = []
            output.append(
                "# HELP freellmapi_model_requests_total Total requests per model"
            )
            output.append("# TYPE freellmapi_model_requests_total counter")
            output.append("# HELP freellmapi_model_success_rate Success rate per model")
            output.append("# TYPE freellmapi_model_success_rate gauge")
            output.append(
                "# HELP freellmapi_model_latency_avg Average latency per model (ms)"
            )
            output.append("# TYPE freellmapi_model_latency_avg gauge")
            output.append("# HELP freellmapi_model_tokens_total Total tokens per model")
            output.append("# TYPE freellmapi_model_tokens_total counter")

            for row in rows:
                (
                    model,
                    total,
                    success,
                    failed,
                    rate_limited,
                    avg_lat,
                    min_lat,
                    max_lat,
                    in_tok,
                    out_tok,
                ) = row
                sanitized = model.replace("-", "_").replace(".", "_").replace("/", "_")
                rate = round(success * 100.0 / total, 2) if total > 0 else 0
                output.append(
                    f'freellmapi_model_requests_total{{model="{sanitized}"}} {total}'
                )
                output.append(
                    f'freellmapi_model_success_rate{{model="{sanitized}"}} {rate}'
                )
                output.append(
                    f'freellmapi_model_latency_avg{{model="{sanitized}"}} {avg_lat or 0}'
                )
                output.append(
                    f'freellmapi_model_tokens_total{{model="{sanitized}",type="input"}} {in_tok or 0}'
                )
                output.append(
                    f'freellmapi_model_tokens_total{{model="{sanitized}",type="output"}} {out_tok or 0}'
                )

            return "\n".join(output) + "\n"
        except Exception as e:
            return f"# Error: {e}\n"

    def get_provider_metrics(self):
        try:
            conn = sqlite3.connect(DB)
            c = conn.cursor()
            c.execute("""
                SELECT 
                    platform,
                    COUNT(*) as total,
                    SUM(CASE WHEN status='success' THEN 1 ELSE 0 END) as success,
                    SUM(CASE WHEN status!='success' THEN 1 ELSE 0 END) as failed,
                    SUM(CASE WHEN error_type='rate_limit' THEN 1 ELSE 0 END) as rate_limited,
                    ROUND(AVG(CASE WHEN status='success' THEN latency_ms END)) as avg_latency
                FROM requests 
                WHERE created_at > datetime('now', '-1 day')
                AND platform IS NOT NULL
                GROUP BY platform
                HAVING total >= 2
            """)
            rows = c.fetchall()
            conn.close()

            output = []
            output.append(
                "# HELP freellmapi_provider_requests_total Total requests per provider"
            )
            output.append("# TYPE freellmapi_provider_requests_total counter")
            output.append(
                "# HELP freellmapi_provider_success_rate Success rate per provider"
            )
            output.append("# TYPE freellmapi_provider_success_rate gauge")
            output.append(
                "# HELP freellmapi_provider_latency_avg Average latency per provider (ms)"
            )
            output.append("# TYPE freellmapi_provider_latency_avg gauge")

            for row in rows:
                provider, total, success, failed, rate_limited, avg_lat = row
                rate = round(success * 100.0 / total, 2) if total > 0 else 0
                output.append(
                    f'freellmapi_provider_requests_total{{provider="{provider}"}} {total}'
                )
                output.append(
                    f'freellmapi_provider_success_rate{{provider="{provider}"}} {rate}'
                )
                output.append(
                    f'freellmapi_provider_latency_avg{{provider="{provider}"}} {avg_lat or 0}'
                )

            return "\n".join(output) + "\n"
        except Exception as e:
            return f"# Error: {e}\n"

    def get_cost_metrics(self):
        try:
            conn = sqlite3.connect(DB)
            c = conn.cursor()
            c.execute("""
                SELECT 
                    requested_model,
                    platform,
                    SUM(input_tokens) as input_tokens,
                    SUM(output_tokens) as output_tokens,
                    COUNT(*) as requests
                FROM requests 
                WHERE created_at > datetime('now', '-1 day')
                AND status = 'success'
                AND requested_model IS NOT NULL
                GROUP BY requested_model, platform
            """)
            rows = c.fetchall()
            conn.close()

            # Cost per 1M tokens (USD) - from cost-config.json
            costs = {
                "gpt-4o": {"input": 2.50, "output": 10.00},
                "gpt-4o-mini": {"input": 0.15, "output": 0.60},
                "claude-sonnet-4-5": {"input": 3.00, "output": 15.00},
                "claude-haiku-4-5": {"input": 0.25, "output": 1.25},
                "gemini-2.5-flash": {"input": 0.00, "output": 0.00},
                "gemini-3.5-flash": {"input": 0.00, "output": 0.00},
                "nemotron-3.5-lightning": {"input": 0.00, "output": 0.00},
                "qwen3.8-27b": {"input": 0.00, "output": 0.00},
                "llama-3.3-70b": {"input": 0.00, "output": 0.00},
                "glm-5.3": {"input": 0.00, "output": 0.00},
                "gpt-oss-20b": {"input": 0.00, "output": 0.00},
                "mistral-small-3.2-24b": {"input": 0.00, "output": 0.00},
            }

            output = []
            output.append("# HELP freellmapi_cost_estimated_usd Estimated cost in USD")
            output.append("# TYPE freellmapi_cost_estimated_usd gauge")
            output.append("# HELP freellmapi_tokens_total Total tokens processed")
            output.append("# TYPE freellmapi_tokens_total counter")

            for model, provider, in_tok, out_tok, reqs in rows:
                sanitized = model.replace("-", "_").replace(".", "_").replace("/", "_")
                cost_config = costs.get(model, {"input": 0, "output": 0})
                est_cost = (
                    in_tok * cost_config["input"] + out_tok * cost_config["output"]
                ) / 1_000_000
                output.append(
                    f'freellmapi_tokens_total{{model="{sanitized}",provider="{provider}",type="input"}} {in_tok}'
                )
                output.append(
                    f'freellmapi_tokens_total{{model="{sanitized}",provider="{provider}",type="output"}} {out_tok}'
                )
                output.append(
                    f'freellmapi_cost_estimated_usd{{model="{sanitized}",provider="{provider}"}} {est_cost:.6f}'
                )

            return "\n".join(output) + "\n"
        except Exception as e:
            return f"# Error: {e}\n"

    def get_streaming_metrics(self):
        try:
            conn = sqlite3.connect(DB)
            c = conn.cursor()
            c.execute("""
                SELECT 
                    requested_model,
                    COUNT(*) as total,
                    SUM(CASE WHEN request_type='stream' THEN 1 ELSE 0 END) as streaming,
                    SUM(CASE WHEN request_type='chat' THEN 1 ELSE 0 END) as chat,
                    ROUND(AVG(CASE WHEN status='success' THEN ttfb_ms END)) as avg_ttfb
                FROM requests 
                WHERE created_at > datetime('now', '-1 day')
                AND requested_model IS NOT NULL
                GROUP BY requested_model
            """)
            rows = c.fetchall()
            conn.close()

            output = []
            output.append(
                "# HELP freellmapi_streaming_requests_total Streaming requests per model"
            )
            output.append("# TYPE freellmapi_streaming_requests_total counter")
            output.append("# HELP freellmapi_ttfb_avg Average time to first byte (ms)")
            output.append("# TYPE freellmapi_ttfb_avg gauge")

            for model, total, streaming, chat, avg_ttfb in rows:
                sanitized = model.replace("-", "_").replace(".", "_").replace("/", "_")
                output.append(
                    f'freellmapi_streaming_requests_total{{model="{sanitized}",type="stream"}} {streaming}'
                )
                output.append(
                    f'freellmapi_streaming_requests_total{{model="{sanitized}",type="chat"}} {chat}'
                )
                if avg_ttfb:
                    output.append(
                        f'freellmapi_ttfb_avg{{model="{sanitized}"}} {avg_ttfb}'
                    )

            return "\n".join(output) + "\n"
        except Exception as e:
            return f"# Error: {e}\n"

    def get_full_status(self):
        try:
            conn = sqlite3.connect(DB)
            c = conn.cursor()

            # Gateway health
            import urllib.request

            gateway_ok = False
            try:
                req = urllib.request.Request("http://localhost:3001/health")
                resp = urllib.request.urlopen(req, timeout=5)
                gateway_ok = resp.status == 200
            except:
                pass

            # Docker
            docker_ok = False
            try:
                result = subprocess.run(
                    ["docker", "ps", "--format", "{{.Names}}"],
                    capture_output=True,
                    text=True,
                    timeout=5,
                )
                docker_ok = "freellmapi" in result.stdout
            except:
                pass

            # Models
            models_total = 0
            models_available = 0
            try:
                req = urllib.request.Request(
                    "http://localhost:3001/v1/models",
                    headers={
                        "Authorization": "Bearer ${FREELLMAPI_API_KEY}"
                    },
                )
                resp = urllib.request.urlopen(req, timeout=10)
                data = json.loads(resp.read())
                models_total = len(data.get("data", []))
                models_available = sum(
                    1 for m in data.get("data", []) if m.get("available")
                )
            except:
                pass

            # Keys
            c.execute("SELECT COUNT(*) FROM api_keys WHERE status='healthy'")
            keys_healthy = c.fetchone()[0]
            c.execute("SELECT COUNT(*) FROM api_keys WHERE status='invalid'")
            keys_invalid = c.fetchone()[0]

            # Recent stats
            c.execute(
                """SELECT status, error_type FROM requests ORDER BY id DESC LIMIT 100"""
            )
            rows = c.fetchall()
            conn.close()

            total_req = len(rows)
            errors = sum(1 for s, e in rows if s != "success" and e != "rate_limit")
            rate_limited = sum(1 for s, e in rows if e == "rate_limit")
            error_rate = round(errors * 100.0 / total_req, 1) if total_req > 0 else 0
            rate_limit_rate = (
                round(rate_limited * 100.0 / total_req, 1) if total_req > 0 else 0
            )

            return {
                "gateway": "healthy" if gateway_ok else "unhealthy",
                "docker": "healthy" if docker_ok else "unhealthy",
                "models": {"total": models_total, "available": models_available},
                "keys": {"healthy": keys_healthy, "invalid": keys_invalid},
                "recent": {
                    "requests": total_req,
                    "errors": errors,
                    "rate_limited": rate_limited,
                    "error_rate": error_rate,
                    "rate_limit_rate": rate_limit_rate,
                },
                "timestamp": time.time(),
            }
        except Exception as e:
            return {"error": str(e)}

    def log_message(self, format, *args):
        pass


if __name__ == "__main__":
    with socketserver.TCPServer(("", PORT), MetricsHandler) as httpd:
        print(f"Enhanced metrics server running on http://localhost:{PORT}")
        print("  /metrics          - Core metrics")
        print("  /metrics/models   - Per-model metrics")
        print("  /metrics/providers - Per-provider metrics")
        print("  /metrics/costs    - Estimated cost metrics")
        print("  /metrics/streaming - Streaming/TTFB metrics")
        print("  /api/status       - Full JSON status")
        print("  /health           - Health check")
        httpd.serve_forever()
