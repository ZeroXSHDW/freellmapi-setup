#!/bin/bash
# MCP Server Integration for FreeLLMAPI
# Sets up MCP servers accessible to both opencode and openbot

set -e

MCP_DIR=~/freellmapi-system/openbot/Shared/mcp
mkdir -p "$MCP_DIR"/{servers,configs,logs}

# Create FreeLLMAPI Gateway MCP Server
create_gateway_mcp() {
    cat > "$MCP_DIR/servers/freellmapi-gateway.py" <<'PYEOF'
#!/usr/bin/env python3
"""
FreeLLMAPI Gateway MCP Server
Provides tools for interacting with the FreeLLMAPI gateway
"""
import json
import os
import requests
import sqlite3
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional
from mcp.server import Server
from mcp.server.stdio import stdio_server
from mcp.types import Tool, TextContent, CallToolResult

server = Server("freellmapi-gateway")

GATEWAY_URL = "http://localhost:3001/v1"
API_KEY = "freellmapi-d515b375e095973ed2fc259150d6858c7dccff944b5774d0"
DB_DIR = os.path.expanduser("~/.freellmapi")

def get_headers():
    return {"Authorization": f"Bearer {API_KEY}", "Content-Type": "application/json"}

@server.list_tools()
async def list_tools() -> List[Tool]:
    return [
        Tool(
            name="list_models",
            description="List all available models from the FreeLLMAPI gateway",
            inputSchema={"type": "object", "properties": {}}
        ),
        Tool(
            name="get_model_info",
            description="Get detailed information about a specific model",
            inputSchema={"type": "object", "properties": {"model_id": {"type": "string"}}, "required": ["model_id"]}
        ),
        Tool(
            name="chat_completion",
            description="Send a chat completion request through the gateway",
            inputSchema={
                "type": "object",
                "properties": {
                    "model": {"type": "string"},
                    "messages": {"type": "array", "items": {"type": "object"}},
                    "temperature": {"type": "number", "default": 0.7},
                    "max_tokens": {"type": "number", "default": 4096},
                    "stream": {"type": "boolean", "default": False}
                },
                "required": ["model", "messages"]
            }
        ),
        Tool(
            name="get_routing_recommendation",
            description="Get model routing recommendation for a task type",
            inputSchema={"type": "object", "properties": {"task_type": {"type": "string", "enum": ["coding", "reasoning", "fast", "vision", "analysis"]}}, "required": ["task_type"]}
        ),
        Tool(
            name="get_system_metrics",
            description="Get system metrics from the gateway",
            inputSchema={"type": "object", "properties": {}}
        ),
        Tool(
            name="get_provider_health",
            description="Get health status of all providers",
            inputSchema={"type": "object", "properties": {}}
        ),
        Tool(
            name="search_request_logs",
            description="Search request logs with filters",
            inputSchema={
                "type": "object",
                "properties": {
                    "model": {"type": "string"},
                    "status": {"type": "string"},
                    "since_hours": {"type": "number", "default": 24},
                    "limit": {"type": "number", "default": 50}
                }
            }
        ),
        Tool(
            name="get_cost_estimate",
            description="Estimate cost for a request based on token usage",
            inputSchema={
                "type": "object",
                "properties": {
                    "model": {"type": "string"},
                    "input_tokens": {"type": "number"},
                    "output_tokens": {"type": "number"}
                },
                "required": ["model", "input_tokens", "output_tokens"]
            }
        ),
    ]

@server.call_tool()
async def call_tool(name: str, arguments: Dict[str, Any]) -> CallToolResult:
    try:
        if name == "list_models":
            resp = requests.get(f"{GATEWAY_URL}/models", headers=get_headers(), timeout=10)
            data = resp.json()
            models = [m["id"] for m in data.get("data", [])]
            return CallToolResult(content=[TextContent(type="text", text=f"Available models ({len(models)}):\n" + "\n".join(models))])

        elif name == "get_model_info":
            model_id = arguments["model_id"]
            resp = requests.get(f"{GATEWAY_URL}/models", headers=get_headers(), timeout=10)
            data = resp.json()
            for m in data.get("data", []):
                if m["id"] == model_id:
                    return CallToolResult(content=[TextContent(type="text", text=json.dumps(m, indent=2))])
            return CallToolResult(content=[TextContent(type="text", text=f"Model {model_id} not found")])

        elif name == "chat_completion":
            model = arguments["model"]
            messages = arguments["messages"]
            temperature = arguments.get("temperature", 0.7)
            max_tokens = arguments.get("max_tokens", 4096)
            stream = arguments.get("stream", False)
            
            payload = {
                "model": model,
                "messages": messages,
                "temperature": temperature,
                "max_tokens": max_tokens,
                "stream": stream
            }
            resp = requests.post(f"{GATEWAY_URL}/chat/completions", headers=get_headers(), json=payload, timeout=60)
            return CallToolResult(content=[TextContent(type="text", text=resp.text)])

        elif name == "get_routing_recommendation":
            task_type = arguments["task_type"]
            # Route based on task type
            routes = {
                "coding": "qwen3-coder-30b-a3b-instruct",
                "reasoning": "glm-5.3",
                "fast": "glm-5.3-flash",
                "vision": "gemini-3.8-flash",
                "analysis": "gpt-4.1"
            }
            model = routes.get(task_type, "auto")
            return CallToolResult(content=[TextContent(type="text", text=f"Recommended model for {task_type}: {model}")])

        elif name == "get_system_metrics":
            conn = sqlite3.connect(os.path.join(DB_DIR, "metrics.db"))
            cursor = conn.cursor()
            since = (datetime.now() - timedelta(hours=24)).isoformat()
            cursor.execute("SELECT COUNT(*) FROM request_logs WHERE timestamp > ?", (since,))
            total = cursor.fetchone()[0]
            cursor.execute("SELECT COUNT(*) FROM request_logs WHERE timestamp > ? AND status = 'success'", (since,))
            success = cursor.fetchone()[0]
            cursor.execute("SELECT AVG(latency_ms) FROM request_logs WHERE timestamp > ? AND latency_ms IS NOT NULL", (since,))
            avg_lat = cursor.fetchone()[0] or 0
            conn.close()
            
            metrics = {
                "total_requests_24h": total,
                "success_rate": f"{(success/total*100):.1f}%" if total > 0 else "0%",
                "avg_latency_ms": round(avg_lat, 1),
                "error_rate": f"{((total-success)/total*100):.1f}%" if total > 0 else "0%"
            }
            return CallToolResult(content=[TextContent(type="text", text=json.dumps(metrics, indent=2))])

        elif name == "get_provider_health":
            # This would query the gateway's provider health endpoint
            return CallToolResult(content=[TextContent(type="text", text="Provider health endpoint not yet implemented")])

        elif name == "search_request_logs":
            model = arguments.get("model")
            status = arguments.get("status")
            since_hours = arguments.get("since_hours", 24)
            limit = arguments.get("limit", 50)
            
            conn = sqlite3.connect(os.path.join(DB_DIR, "metrics.db"))
            cursor = conn.cursor()
            since = (datetime.now() - timedelta(hours=since_hours)).isoformat()
            
            query = "SELECT * FROM request_logs WHERE timestamp > ?"
            params = [since]
            
            if model:
                query += " AND model = ?"
                params.append(model)
            if status:
                query += " AND status = ?"
                params.append(status)
            
            query += " ORDER BY timestamp DESC LIMIT ?"
            params.append(limit)
            
            cursor.execute(query, params)
            rows = cursor.fetchall()
            conn.close()
            
            logs = []
            for row in rows:
                logs.append({
                    "id": row[0],
                    "timestamp": row[1],
                    "model": row[2],
                    "provider": row[3],
                    "input_tokens": row[4],
                    "output_tokens": row[5],
                    "latency_ms": row[6],
                    "status": row[7]
                })
            
            return CallToolResult(content=[TextContent(type="text", text=json.dumps(logs, indent=2))])

        elif name == "get_cost_estimate":
            model = arguments["model"]
            input_tokens = arguments["input_tokens"]
            output_tokens = arguments["output_tokens"]
            
            # Rough cost estimates per 1k tokens (model-specific would be better)
            cost_per_1k = {
                "gpt-4.1": {"input": 0.015, "output": 0.06},
                "gpt-4o": {"input": 0.005, "output": 0.015},
                "gemini-3.8-flash": {"input": 0.0001, "output": 0.0004},
                "qwen3-coder-30b-a3b-instruct": {"input": 0.0002, "output": 0.0006},
                "glm-5.3": {"input": 0.0005, "output": 0.001},
                "glm-5.3-flash": {"input": 0.0001, "output": 0.0003},
            }
            
            default = {"input": 0.001, "output": 0.003}
            rates = cost_per_1k.get(model, default)
            
            input_cost = (input_tokens / 1000) * rates["input"]
            output_cost = (output_tokens / 1000) * rates["output"]
            total = input_cost + output_cost
            
            return CallToolResult(content=[TextContent(type="text", text=json.dumps({
                "model": model,
                "input_tokens": input_tokens,
                "output_tokens": output_tokens,
                "estimated_cost_usd": round(total, 6),
                "input_cost_usd": round(input_cost, 6),
                "output_cost_usd": round(output_cost, 6)
            }, indent=2))])

        else:
            return CallToolResult(content=[TextContent(type="text", text=f"Unknown tool: {name}")])
    
    except Exception as e:
        return CallToolResult(content=[TextContent(type="text", text=f"Error: {str(e)}")])

async def main():
    async with stdio_server() as (read_stream, write_stream):
        await server.run(read_stream, write_stream, server.create_initialization_options())

if __name__ == "__main__":
    import asyncio
    asyncio.run(main())
PYEOF
    chmod +x "$MCP_DIR/servers/freellmapi-gateway.py"
    echo "✅ Created FreeLLMAPI Gateway MCP server"
}

# Create OpenBot Agent MCP Server
create_openbot_mcp() {
    cat > "$MCP_DIR/servers/openbot-agents.py" <<'PYEOF'
#!/usr/bin/env python3
"""
OpenBot Agents MCP Server
Provides tools for managing and running OpenBot agents
"""
import json
import os
import subprocess
from typing import Any, Dict, List
from mcp.server import Server
from mcp.server.stdio import stdio_server
from mcp.types import Tool, TextContent, CallToolResult

server = Server("openbot-agents")

OPENBOT_DIR = os.path.expanduser("~/freellmapi-system/openbot")
AGENTS_DIR = os.path.join(OPENBOT_DIR, "Agents")

@server.list_tools()
async def list_tools() -> List[Tool]:
    return [
        Tool(
            name="list_agents",
            description="List all available OpenBot agents",
            inputSchema={"type": "object", "properties": {}}
        ),
        Tool(
            name="get_agent_info",
            description="Get detailed information about a specific agent",
            inputSchema={"type": "object", "properties": {"agent_name": {"type": "string"}}, "required": ["agent_name"]}
        ),
        Tool(
            name="run_agent",
            description="Run an OpenBot agent with a prompt",
            inputSchema={
                "type": "object",
                "properties": {
                    "agent_name": {"type": "string"},
                    "prompt": {"type": "string"},
                    "model": {"type": "string", "default": "freellmapi/auto"}
                },
                "required": ["agent_name", "prompt"]
            }
        ),
        Tool(
            name="list_workflows",
            description="List available OpenBot workflows",
            inputSchema={"type": "object", "properties": {}}
        ),
        Tool(
            name="run_workflow",
            description="Run an OpenBot workflow",
            inputSchema={
                "type": "object",
                "properties": {
                    "workflow_name": {"type": "string"},
                    "inputs": {"type": "object", "default": {}}
                },
                "required": ["workflow_name"]
            }
        ),
        Tool(
            name="get_agent_memory",
            description="Get memory/context for an agent",
            inputSchema={"type": "object", "properties": {"agent_name": {"type": "string"}}, "required": ["agent_name"]}
        ),
        Tool(
            name="list_templates",
            description="List available agent templates",
            inputSchema={"type": "object", "properties": {}}
        ),
    ]

@server.call_tool()
async def call_tool(name: str, arguments: Dict[str, Any]) -> CallToolResult:
    try:
        if name == "list_agents":
            agents = []
            if os.path.exists(AGENTS_DIR):
                for f in os.listdir(AGENTS_DIR):
                    if f.endswith(".json"):
                        with open(os.path.join(AGENTS_DIR, f)) as fp:
                            data = json.load(fp)
                        agents.append({
                            "name": data.get("name", f[:-5]),
                            "model": data.get("model", "unknown"),
                            "description": data.get("description", ""),
                            "tools": data.get("tools", [])
                        })
            return CallToolResult(content=[TextContent(type="text", text=json.dumps(agents, indent=2))])

        elif name == "get_agent_info":
            agent_name = arguments["agent_name"]
            agent_file = os.path.join(AGENTS_DIR, f"{agent_name}.json")
            if os.path.exists(agent_file):
                with open(agent_file) as f:
                    data = json.load(f)
                return CallToolResult(content=[TextContent(type="text", text=json.dumps(data, indent=2))])
            return CallToolResult(content=[TextContent(type="text", text=f"Agent {agent_name} not found")])

        elif name == "run_agent":
            agent_name = arguments["agent_name"]
            prompt = arguments["prompt"]
            model = arguments.get("model", "freellmapi/auto")
            
            # Run via opencode
            cmd = ["opencode", "run", "--pure", "--agent", agent_name, "-m", model]
            result = subprocess.run(cmd, input=prompt, capture_output=True, text=True, timeout=120)
            
            return CallToolResult(content=[TextContent(type="text", text=json.dumps({
                "agent": agent_name,
                "prompt": prompt[:100] + "..." if len(prompt) > 100 else prompt,
                "stdout": result.stdout[-2000:],
                "stderr": result.stderr[-1000:] if result.stderr else "",
                "returncode": result.returncode
            }, indent=2))])

        elif name == "list_workflows":
            workflows_dir = os.path.join(OPENBOT_DIR, "Workflows")
            workflows = []
            if os.path.exists(workflows_dir):
                for f in os.listdir(workflows_dir):
                    if f.endswith(".yaml") or f.endswith(".json"):
                        workflows.append(f[:-5] if f.endswith(".yaml") else f[:-5])
            return CallToolResult(content=[TextContent(type="text", text=json.dumps(workflows, indent=2))])

        elif name == "run_workflow":
            workflow_name = arguments["workflow_name"]
            inputs = arguments.get("inputs", {})
            
            cmd = ["opencode", "run", "--pure", "--workflow", workflow_name]
            for k, v in inputs.items():
                cmd.extend(["-p", f"{k}={v}"])
            
            result = subprocess.run(cmd, capture_output=True, text=True, timeout=300)
            
            return CallToolResult(content=[TextContent(type="text", text=json.dumps({
                "workflow": workflow_name,
                "inputs": inputs,
                "stdout": result.stdout[-3000:],
                "stderr": result.stderr[-1000:] if result.stderr else "",
                "returncode": result.returncode
            }, indent=2))])

        elif name == "get_agent_memory":
            agent_name = arguments["agent_name"]
            memory_file = os.path.join(OPENBOT_DIR, "Memory", f"{agent_name}.json")
            if os.path.exists(memory_file):
                with open(memory_file) as f:
                    data = json.load(f)
                return CallToolResult(content=[TextContent(type="text", text=json.dumps(data, indent=2))])
            return CallToolResult(content=[TextContent(type="text", text=f"No memory found for {agent_name}")])

        elif name == "list_templates":
            templates_dir = os.path.join(OPENBOT_DIR, "Templates")
            templates = []
            if os.path.exists(templates_dir):
                for f in os.listdir(templates_dir):
                    if f.endswith(".json"):
                        with open(os.path.join(templates_dir, f)) as fp:
                            data = json.load(fp)
                        templates.append({
                            "name": data.get("name", f[:-5]),
                            "description": data.get("description", ""),
                            "category": data.get("category", "general")
                        })
            return CallToolResult(content=[TextContent(type="text", text=json.dumps(templates, indent=2))])

        else:
            return CallToolResult(content=[TextContent(type="text", text=f"Unknown tool: {name}")])
    
    except subprocess.TimeoutExpired:
        return CallToolResult(content=[TextContent(type="text", text="Operation timed out")])
    except Exception as e:
        return CallToolResult(content=[TextContent(type="text", text=f"Error: {str(e)}")])

async def main():
    async with stdio_server() as (read_stream, write_stream):
        await server.run(read_stream, write_stream, server.create_initialization_options())

if __name__ == "__main__":
    import asyncio
    asyncio.run(main())
PYEOF
    chmod +x "$MCP_DIR/servers/openbot-agents.py"
    echo "✅ Created OpenBot Agents MCP server"
}

# Create Unified Router MCP Server
create_router_mcp() {
    cat > "$MCP_DIR/servers/unified-router.py" <<'PYEOF'
#!/usr/bin/env python3
"""
Unified Model Router MCP Server
Provides intelligent model routing for both opencode and openbot
"""
import json
import os
import sqlite3
from datetime import datetime, timedelta
from typing import Any, Dict, List
from mcp.server import Server
from mcp.server.stdio import stdio_server
from mcp.types import Tool, TextContent, CallToolResult

server = Server("unified-router")

ROUTER_DIR = os.path.expanduser("~/freellmapi-system")
CAPS_FILE = os.path.join(ROUTER_DIR, "config/model-capabilities.json")
DB_DIR = os.path.expanduser("~/.freellmapi")

@server.list_tools()
async def list_tools() -> List[Tool]:
    return [
        Tool(
            name="route_task",
            description="Get the best model for a task type",
            inputSchema={
                "type": "object",
                "properties": {
                    "task_type": {"type": "string", "enum": ["coding", "reasoning", "fast", "vision", "analysis", "creative", "debugging", "planning"]},
                    "require_tools": {"type": "boolean", "default": False},
                    "require_vision": {"type": "boolean", "default": False},
                    "max_latency_ms": {"type": "number"},
                    "prefer_free": {"type": "boolean", "default": True}
                },
                "required": ["task_type"]
            }
        ),
        Tool(
            name="compare_models",
            description="Compare models for a specific task",
            inputSchema={
                "type": "object",
                "properties": {
                    "task_type": {"type": "string"},
                    "models": {"type": "array", "items": {"type": "string"}}
                },
                "required": ["task_type"]
            }
        ),
        Tool(
            name="get_model_capabilities",
            description="Get capabilities for a model",
            inputSchema={"type": "object", "properties": {"model_id": {"type": "string"}}, "required": ["model_id"]}
        ),
        Tool(
            name="list_models_by_capability",
            description="List models filtered by capabilities",
            inputSchema={
                "type": "object",
                "properties": {
                    "tools": {"type": "boolean"},
                    "vision": {"type": "boolean"},
                    "min_context": {"type": "number"}
                }
            }
        ),
        Tool(
            name="get_routing_history",
            description="Get recent routing decisions",
            inputSchema={"type": "object", "properties": {"limit": {"type": "number", "default": 20}}}
        ),
    ]

@server.call_tool()
async def call_tool(name: str, arguments: Dict[str, Any]) -> CallToolResult:
    try:
        # Load capabilities
        with open(CAPS_FILE) as f:
            caps = json.load(f)
        
        if name == "route_task":
            task_type = arguments["task_type"]
            require_tools = arguments.get("require_tools", False)
            require_vision = arguments.get("require_vision", False)
            max_latency = arguments.get("max_latency_ms")
            prefer_free = arguments.get("prefer_free", True)
            
            # Filter models
            candidates = []
            for mid, data in caps.items():
                if require_tools and not data.get("supports_tools", False):
                    continue
                if require_vision and not data.get("supports_vision", False):
                    continue
                if max_latency and data.get("avg_latency_ms", 0) > max_latency:
                    continue
                if prefer_free and data.get("cost_per_1k", 0) > 0.01:
                    continue
                
                # Score based on task type
                score = data.get(f"{task_type}_score", 0)
                candidates.append((mid, score, data))
            
            candidates.sort(key=lambda x: x[1], reverse=True)
            top = candidates[:5]
            
            result = {
                "task_type": task_type,
                "recommended": top[0][0] if top else "auto",
                "alternatives": [{"model": m, "score": s, "tools": d.get("supports_tools"), "vision": d.get("supports_vision")} for m, s, d in top]
            }
            return CallToolResult(content=[TextContent(type="text", text=json.dumps(result, indent=2))])

        elif name == "compare_models":
            task_type = arguments["task_type"]
            models = arguments.get("models", [])
            
            if not models:
                # Get top 5 for task type
                candidates = [(mid, data.get(f"{task_type}_score", 0), data) for mid, data in caps.items()]
                candidates.sort(key=lambda x: x[1], reverse=True)
                models = [m for m, _, _ in candidates[:5]]
            
            comparison = []
            for mid in models:
                if mid in caps:
                    d = caps[mid]
                    comparison.append({
                        "model": mid,
                        "score": d.get(f"{task_type}_score", 0),
                        "tools": d.get("supports_tools", False),
                        "vision": d.get("supports_vision", False),
                        "context": d.get("context_limit", 0),
                        "avg_latency_ms": d.get("avg_latency_ms", 0),
                        "cost_per_1k": d.get("cost_per_1k", 0)
                    })
            
            return CallToolResult(content=[TextContent(type="text", text=json.dumps(comparison, indent=2))])

        elif name == "get_model_capabilities":
            model_id = arguments["model_id"]
            if model_id in caps:
                return CallToolResult(content=[TextContent(type="text", text=json.dumps(caps[model_id], indent=2))])
            return CallToolResult(content=[TextContent(type="text", text=f"Model {model_id} not found")])

        elif name == "list_models_by_capability":
            tools = arguments.get("tools")
            vision = arguments.get("vision")
            min_context = arguments.get("min_context", 0)
            
            filtered = []
            for mid, data in caps.items():
                if tools is not None and data.get("supports_tools") != tools:
                    continue
                if vision is not None and data.get("supports_vision") != vision:
                    continue
                if data.get("context_limit", 0) < min_context:
                    continue
                filtered.append(mid)
            
            return CallToolResult(content=[TextContent(type="text", text=json.dumps(filtered, indent=2))])

        elif name == "get_routing_history":
            limit = arguments.get("limit", 20)
            conn = sqlite3.connect(os.path.join(DB_DIR, "metrics.db"))
            cursor = conn.cursor()
            since = (datetime.now() - timedelta(days=7)).isoformat()
            cursor.execute('''
                SELECT model, COUNT(*) as cnt, 
                       CASE 
                         WHEN model LIKE "%coder%" OR model LIKE "%code%" THEN "coding"
                         WHEN model LIKE "%reasoning%" OR model LIKE "%glm-5.3%" THEN "reasoning"
                         WHEN model LIKE "%flash%" THEN "fast"
                         WHEN model LIKE "%vision%" OR model LIKE "%gemini%" THEN "vision"
                         ELSE "general"
                       END as inferred_task
                FROM request_logs 
                WHERE timestamp > ? 
                GROUP BY model, inferred_task
                ORDER BY cnt DESC
                LIMIT ?
            ''', (since, limit))
            rows = cursor.fetchall()
            conn.close()
            
            history = [{"model": r[0], "requests": r[1], "inferred_task": r[2]} for r in rows]
            return CallToolResult(content=[TextContent(type="text", text=json.dumps(history, indent=2))])

        else:
            return CallToolResult(content=[TextContent(type="text", text=f"Unknown tool: {name}")])
    
    except Exception as e:
        return CallToolResult(content=[TextContent(type="text", text=f"Error: {str(e)}")])

async def main():
    async with stdio_server() as (read_stream, write_stream):
        await server.run(read_stream, write_stream, server.create_initialization_options())

if __name__ == "__main__":
    import asyncio
    asyncio.run(main())
PYEOF
    chmod +x "$MCP_DIR/servers/unified-router.py"
    echo "✅ Created Unified Router MCP server"
}

# Create MCP configuration for opencode
create_opencode_mcp_config() {
    cat > "$MCP_DIR/configs/opencode-mcp.json" <<'JSON'
{
  "mcpServers": {
    "freellmapi-gateway": {
      "command": "python3",
      "args": ["/Users/user/freellmapi-system/openbot/Shared/mcp/servers/freellmapi-gateway.py"],
      "env": {}
    },
    "openbot-agents": {
      "command": "python3",
      "args": ["/Users/user/freellmapi-system/openbot/Shared/mcp/servers/openbot-agents.py"],
      "env": {}
    },
    "unified-router": {
      "command": "python3",
      "args": ["/Users/user/freellmapi-system/openbot/Shared/mcp/servers/unified-router.py"],
      "env": {}
    }
  }
}
JSON
    echo "✅ Created opencode MCP config"
}

# Create MCP configuration for openbot (Claude Code format)
create_openbot_mcp_config() {
    cat > "$MCP_DIR/configs/openbot-mcp.json" <<'JSON'
{
  "mcpServers": {
    "freellmapi-gateway": {
      "command": "python3",
      "args": ["/Users/user/freellmapi-system/openbot/Shared/mcp/servers/freellmapi-gateway.py"]
    },
    "openbot-agents": {
      "command": "python3",
      "args": ["/Users/user/freellmapi-system/openbot/Shared/mcp/servers/openbot-agents.py"]
    },
    "unified-router": {
      "command": "python3",
      "args": ["/Users/user/freellmapi-system/openbot/Shared/mcp/servers/unified-router.py"]
    }
  }
}
JSON
    echo "✅ Created openbot MCP config"
}

# Install MCP dependencies
install_mcp_deps() {
    echo "📦 Installing MCP dependencies..."
    pip3 install mcp --quiet 2>/dev/null || echo "MCP already installed or failed"
    pip3 install requests --quiet 2>/dev/null
}

# Test MCP servers
test_mcp_servers() {
    echo "🧪 Testing MCP servers..."
    
    # Test gateway server
    echo "Testing freellmapi-gateway..."
    echo '{"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {}}' | python3 "$MCP_DIR/servers/freellmapi-gateway.py" 2>&1 | head -20
    
    echo "Testing openbot-agents..."
    echo '{"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {}}' | python3 "$MCP_DIR/servers/openbot-agents.py" 2>&1 | head -20
    
    echo "Testing unified-router..."
    echo '{"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {}}' | python3 "$MCP_DIR/servers/unified-router.py" 2>&1 | head -20
}

usage() {
    cat <<EOF
MCP Server Integration for FreeLLMAPI

Usage: $0 <command>

Commands:
  create          - Create all MCP servers and configs
  install         - Install MCP dependencies
  test            - Test MCP servers
  opencode-config - Output opencode MCP config
  openbot-config  - Output openbot MCP config

Examples:
  $0 create
  $0 install
  $0 test
EOF
}

case "${1:-}" in
    create)
        create_gateway_mcp
        create_openbot_mcp
        create_router_mcp
        create_opencode_mcp_config
        create_openbot_mcp_config
        echo "✅ All MCP servers and configs created"
        ;;
    install)
        install_mcp_deps
        ;;
    test)
        test_mcp_servers
        ;;
    opencode-config)
        cat "$MCP_DIR/configs/opencode-mcp.json"
        ;;
    openbot-config)
        cat "$MCP_DIR/configs/openbot-mcp.json"
        ;;
    *)
        usage
        exit 1
        ;;
esac