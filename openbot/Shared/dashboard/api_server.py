#!/usr/bin/env python3
import http.server
import json
import os
import sqlite3
from datetime import datetime, timedelta
from urllib.parse import parse_qs, urlparse

DASHBOARD_DIR = os.path.expanduser("~/freellmapi-system/openbot/Shared/dashboard")
DB_DIR = os.path.expanduser("~/.freellmapi")


class DashboardAPI(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        parsed = urlparse(self.path)
        path = parsed.path
        query = parse_qs(parsed.query)

        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()

        try:
            if path == "/api/metrics/system":
                self.wfile.write(json.dumps(self.get_system_metrics()).encode())
            elif path == "/api/metrics/volume":
                self.wfile.write(json.dumps(self.get_volume_metrics()).encode())
            elif path == "/api/metrics/latency":
                self.wfile.write(json.dumps(self.get_latency_metrics()).encode())
            elif path == "/api/metrics/model-usage":
                self.wfile.write(json.dumps(self.get_model_usage()).encode())
            elif path == "/api/metrics/cost-by-model":
                self.wfile.write(json.dumps(self.get_cost_by_model()).encode())
            elif path == "/api/metrics/cost-trend":
                self.wfile.write(json.dumps(self.get_cost_trend()).encode())
            elif path == "/api/agents/opencode":
                self.wfile.write(json.dumps(self.get_opencode_agents()).encode())
            elif path == "/api/agents/openbot":
                self.wfile.write(json.dumps(self.get_openbot_agents()).encode())
            elif path == "/api/workflows/hybrid":
                self.wfile.write(json.dumps(self.get_hybrid_workflows()).encode())
            elif path == "/api/models/registry":
                self.wfile.write(json.dumps(self.get_model_registry()).encode())
            elif path == "/api/models/routing":
                self.wfile.write(json.dumps(self.get_routing_decisions()).encode())
            elif path == "/api/costs/summary":
                self.wfile.write(json.dumps(self.get_cost_summary()).encode())
            elif path == "/api/costs/trend":
                self.wfile.write(json.dumps(self.get_cost_trend()).encode())
            elif path == "/api/logs":
                self.wfile.write(json.dumps(self.get_logs(query)).encode())
            elif path == "/api/workflows/active":
                self.wfile.write(json.dumps(self.get_active_workflows()).encode())
            elif path == "/api/workflows/history":
                self.wfile.write(json.dumps(self.get_workflow_history()).encode())
            else:
                self.send_response(404)
                self.wfile.write(json.dumps({"error": "Not found"}).encode())
        except Exception as e:
            self.send_response(500)
            self.wfile.write(json.dumps({"error": str(e)}).encode())

    def get_system_metrics(self):
        try:
            conn = sqlite3.connect(os.path.join(DB_DIR, "metrics.db"))
            cursor = conn.cursor()

            # Last 24 hours - use correct table name
            since = (datetime.now() - timedelta(hours=24)).isoformat()
            cursor.execute(
                "SELECT COUNT(*) FROM request_logs WHERE timestamp > ?", (since,)
            )
            total = cursor.fetchone()[0]

            # Status column has 'success', 'error', 'rate_limit' - not error column
            cursor.execute(
                'SELECT COUNT(*) FROM request_logs WHERE timestamp > ? AND status = "success"',
                (since,),
            )
            success = cursor.fetchone()[0]

            cursor.execute(
                "SELECT AVG(latency_ms) FROM request_logs WHERE timestamp > ? AND latency_ms IS NOT NULL",
                (since,),
            )
            avg_lat = cursor.fetchone()[0] or 0

            conn.close()

            # Models available
            try:
                import requests

                resp = requests.get(
                    "http://localhost:3001/v1/models",
                    headers={
                        "Authorization": "Bearer ${FREELLMAPI_API_KEY}"
                    },
                    timeout=2,
                )
                models = len(resp.json().get("data", []))
            except:
                models = 0

            return {
                "total_requests": total,
                "success_rate": (success / total * 100) if total > 0 else 0,
                "avg_latency": avg_lat,
                "error_rate": ((total - success) / total * 100) if total > 0 else 0,
                "active_agents": 5,
                "models_available": models,
            }
        except Exception:
            return {
                "total_requests": 0,
                "success_rate": 0,
                "avg_latency": 0,
                "error_rate": 0,
                "active_agents": 0,
                "models_available": 0,
            }

    def get_volume_metrics(self):
        try:
            conn = sqlite3.connect(os.path.join(DB_DIR, "metrics.db"))
            cursor = conn.cursor()

            labels = []
            data = []
            for i in range(23, -1, -1):
                hour_start = (datetime.now() - timedelta(hours=i)).replace(
                    minute=0, second=0, microsecond=0
                )
                hour_end = hour_start + timedelta(hours=1)
                labels.append(hour_start.strftime("%H:00"))
                cursor.execute(
                    "SELECT COUNT(*) FROM request_logs WHERE timestamp >= ? AND timestamp < ?",
                    (hour_start.isoformat(), hour_end.isoformat()),
                )
                data.append(cursor.fetchone()[0])

            conn.close()
            return {"labels": labels, "data": data}
        except:
            return {"labels": [], "data": []}

    def get_latency_metrics(self):
        try:
            conn = sqlite3.connect(os.path.join(DB_DIR, "metrics.db"))
            cursor = conn.cursor()
            since = (datetime.now() - timedelta(hours=24)).isoformat()
            cursor.execute(
                "SELECT latency_ms FROM request_logs WHERE timestamp > ? AND latency_ms IS NOT NULL",
                (since,),
            )
            latencies = [r[0] for r in cursor.fetchall()]
            conn.close()

            if not latencies:
                return {"buckets": [], "counts": []}

            # Create buckets
            max_lat = max(latencies)
            buckets = []
            counts = []
            step = max(1, max_lat // 10)
            for i in range(0, max_lat + step, step):
                buckets.append(f"{i}-{i + step}ms")
                counts.append(sum(1 for l in latencies if i <= l < i + step))

            return {"buckets": buckets, "counts": counts}
        except:
            return {"buckets": [], "counts": []}

    def get_model_usage(self):
        try:
            conn = sqlite3.connect(os.path.join(DB_DIR, "metrics.db"))
            cursor = conn.cursor()
            since = (datetime.now() - timedelta(hours=24)).isoformat()
            cursor.execute(
                """
                SELECT model, COUNT(*) as cnt FROM request_logs 
                WHERE timestamp > ? AND model IS NOT NULL
                GROUP BY model ORDER BY cnt DESC LIMIT 10
            """,
                (since,),
            )
            rows = cursor.fetchall()
            conn.close()
            return {"models": [r[0] for r in rows], "counts": [r[1] for r in rows]}
        except:
            return {"models": [], "counts": []}

    def get_cost_by_model(self):
        try:
            # Calculate cost from request_logs using token counts
            conn = sqlite3.connect(os.path.join(DB_DIR, "metrics.db"))
            cursor = conn.cursor()
            since = (datetime.now() - timedelta(hours=24)).isoformat()
            cursor.execute(
                """
                SELECT model, SUM(input_tokens + output_tokens) as total_tokens FROM request_logs 
                WHERE timestamp > ? AND model IS NOT NULL
                GROUP BY model ORDER BY total_tokens DESC LIMIT 10
            """,
                (since,),
            )
            rows = cursor.fetchall()
            conn.close()

            # Rough cost estimate: $0.001 per 1k tokens (average across models)
            models = [r[0] for r in rows]
            costs = [(r[1] / 1000) * 0.001 for r in rows]
            return {"models": models, "costs": costs}
        except:
            return {"models": [], "costs": []}

    def get_cost_trend(self):
        try:
            conn = sqlite3.connect(os.path.join(DB_DIR, "metrics.db"))
            cursor = conn.cursor()
            labels = []
            data = []
            for i in range(6, -1, -1):
                day = (datetime.now() - timedelta(days=i)).date()
                labels.append(day.strftime("%m/%d"))
                day_start = day.isoformat()
                day_end = (day + timedelta(days=1)).isoformat()
                cursor.execute(
                    """
                    SELECT SUM(input_tokens + output_tokens) FROM request_logs 
                    WHERE timestamp >= ? AND timestamp < ?
                """,
                    (day_start, day_end),
                )
                tokens = cursor.fetchone()[0] or 0
                cost = (tokens / 1000) * 0.001
                data.append(cost)
            conn.close()
            return {"labels": labels, "data": data}
        except:
            return {"labels": [], "data": []}

    def get_cost_summary(self):
        try:
            conn = sqlite3.connect(os.path.join(DB_DIR, "metrics.db"))
            cursor = conn.cursor()

            now = datetime.now()
            day_ago = (now - timedelta(days=1)).isoformat()
            week_ago = (now - timedelta(days=7)).isoformat()
            month_ago = (now - timedelta(days=30)).isoformat()

            cursor.execute(
                "SELECT SUM(input_tokens + output_tokens) FROM request_logs WHERE timestamp > ?",
                (day_ago,),
            )
            tokens_24h = cursor.fetchone()[0] or 0
            cost_24h = (tokens_24h / 1000) * 0.001

            cursor.execute(
                "SELECT SUM(input_tokens + output_tokens) FROM request_logs WHERE timestamp > ?",
                (week_ago,),
            )
            tokens_7d = cursor.fetchone()[0] or 0
            cost_7d = (tokens_7d / 1000) * 0.001

            cursor.execute(
                "SELECT SUM(input_tokens + output_tokens) FROM request_logs WHERE timestamp > ?",
                (month_ago,),
            )
            tokens_30d = cursor.fetchone()[0] or 0
            cost_30d = (tokens_30d / 1000) * 0.001

            conn.close()

            daily_budget = 10.0  # Default
            return {
                "cost_24h": cost_24h,
                "cost_7d": cost_7d,
                "cost_30d": cost_30d,
                "daily_budget": daily_budget,
                "budget_used": (cost_24h / daily_budget * 100)
                if daily_budget > 0
                else 0,
            }
        except:
            return {
                "cost_24h": 0,
                "cost_7d": 0,
                "cost_30d": 0,
                "daily_budget": 10,
                "budget_used": 0,
            }

    def get_opencode_agents(self):
        try:
            import json

            with open(os.path.expanduser("~/.config/opencode/opencode.json")) as f:
                config = json.load(f)
            agents = []
            for name, cfg in config.get("agents", {}).items():
                agents.append(
                    {
                        "name": name,
                        "model": cfg.get("model", "unknown"),
                        "type": "opencode",
                        "status": "idle",
                    }
                )
            return agents
        except:
            return []

    def get_openbot_agents(self):
        try:
            import json

            agents_dir = os.path.expanduser("~/freellmapi-system/openbot/Agents")
            agents = []
            for f in os.listdir(agents_dir):
                if f.endswith(".json"):
                    with open(os.path.join(agents_dir, f)) as fp:
                        data = json.load(fp)
                    agents.append(
                        {
                            "name": data.get("name", f[:-5]),
                            "model": data.get("model", "unknown"),
                            "type": "openbot",
                            "status": "idle",
                        }
                    )
            return agents
        except:
            return []

    def get_hybrid_workflows(self):
        try:
            bridge_dir = os.path.expanduser(
                "~/freellmapi-system/openbot/Shared/bridge/workflows"
            )
            workflows = []
            for f in os.listdir(bridge_dir):
                if f.endswith(".yaml") or f.endswith(".json"):
                    workflows.append(
                        {
                            "name": f[:-5] if f.endswith(".yaml") else f[:-5],
                            "type": "hybrid",
                            "steps": 5,
                            "status": "idle",
                        }
                    )
            return workflows
        except:
            return []

    def get_model_registry(self):
        try:
            caps_file = os.path.join(DASHBOARD_DIR, "config/model-capabilities.json")
            with open(caps_file) as f:
                caps = json.load(f)
            models = []
            for mid, data in caps.items():
                models.append(
                    {
                        "id": mid,
                        "tools": data.get("supports_tools", False),
                        "vision": data.get("supports_vision", False),
                        "context": data.get("context_limit", 0),
                        "available": True,
                    }
                )
            return models
        except:
            return []

    def get_routing_decisions(self):
        # This would come from router logs
        return [
            {
                "task_type": "coding",
                "model": "qwen3-coder-30b-a3b-instruct",
                "reason": "Best for coding tasks",
                "score": 170,
            },
            {
                "task_type": "reasoning",
                "model": "glm-5.3",
                "reason": "Best for complex reasoning",
                "score": 140,
            },
            {
                "task_type": "fast",
                "model": "glm-5.3-flash",
                "reason": "Optimized for speed",
                "score": 100,
            },
            {
                "task_type": "vision",
                "model": "gemini-3.8-flash",
                "reason": "Best vision capabilities",
                "score": 120,
            },
        ]

    def get_logs(self, query):
        try:
            limit = int(query.get("limit", [100])[0])
            system = query.get("system", ["all"])[0]
            level = query.get("level", ["all"])[0]
            search = query.get("search", [""])[0]

            # Read from log files
            log_dir = os.path.join(DASHBOARD_DIR, "../logs")
            logs = []

            for log_file in [
                "opencode.log",
                "openbot.log",
                "gateway.log",
                "router.log",
            ]:
                log_path = os.path.join(log_dir, log_file)
                if os.path.exists(log_path):
                    with open(log_path) as f:
                        for line in f:
                            if system != "all" and system not in line:
                                continue
                            if level != "all" and level.upper() not in line:
                                continue
                            if search and search.lower() not in line.lower():
                                continue
                            logs.append(
                                {
                                    "timestamp": datetime.now().strftime("%H:%M:%S"),
                                    "system": log_file.replace(".log", ""),
                                    "level": "ERROR"
                                    if "ERROR" in line
                                    else "WARN"
                                    if "WARN" in line
                                    else "INFO",
                                    "message": line.strip()[:200],
                                }
                            )

            return logs[-limit:]
        except:
            return []

    def get_active_workflows(self):
        return []

    def get_workflow_history(self):
        try:
            checkpoint_dir = os.path.expanduser("~/.freellmapi/workflow_checkpoints")
            workflows = []
            for f in sorted(os.listdir(checkpoint_dir), reverse=True)[:20]:
                if f.endswith("_final.json"):
                    with open(os.path.join(checkpoint_dir, f)) as fp:
                        data = json.load(fp)
                    workflows.append(
                        {
                            "name": data.get("workflow", "unknown"),
                            "type": "workflow",
                            "steps": len(data.get("step_results", {})),
                            "status": "completed",
                            "duration": f"{data.get('duration', 0):.1f}s",
                            "completed": data.get("completed_at", ""),
                        }
                    )
            return workflows
        except:
            return []


if __name__ == "__main__":
    port = 9092
    server = http.server.HTTPServer(("", port), DashboardAPI)
    print(f"Dashboard API server running on port {port}")
    server.serve_forever()
