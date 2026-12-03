#!/usr/bin/env python3
"""
FreeLLMAPI Gateway MCP Server
Provides tools for interacting with the FreeLLMAPI gateway
"""

import asyncio
import json
import os
import sqlite3
from datetime import datetime, timedelta

import requests
from mcp.server import Server
from mcp.server.stdio import stdio_server
from mcp.types import (
    CallToolRequestParams,
    CallToolResult,
    ListToolsResult,
    PaginatedRequestParams,
    TextContent,
    Tool,
)

GATEWAY_URL = "http://localhost:3001/v1"
API_KEY = "${FREELLMAPI_API_KEY}"
DB_DIR = os.path.expanduser("~/.freellmapi")


def get_headers():
    return {"Authorization": f"Bearer {API_KEY}", "Content-Type": "application/json"}


# Define tools
TOOLS = [
    Tool(
        name="list_models",
        description="List all available models from the FreeLLMAPI gateway",
        inputSchema={"type": "object", "properties": {}},
    ),
    Tool(
        name="get_model_info",
        description="Get detailed information about a specific model",
        inputSchema={
            "type": "object",
            "properties": {"model_id": {"type": "string"}},
            "required": ["model_id"],
        },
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
                "stream": {"type": "boolean", "default": False},
            },
            "required": ["model", "messages"],
        },
    ),
    Tool(
        name="get_routing_recommendation",
        description="Get model routing recommendation for a task type",
        inputSchema={
            "type": "object",
            "properties": {
                "task_type": {
                    "type": "string",
                    "enum": ["coding", "reasoning", "fast", "vision", "analysis"],
                }
            },
            "required": ["task_type"],
        },
    ),
    Tool(
        name="get_system_metrics",
        description="Get system metrics from the gateway",
        inputSchema={"type": "object", "properties": {}},
    ),
    Tool(
        name="get_provider_health",
        description="Get health status of all providers",
        inputSchema={"type": "object", "properties": {}},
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
                "limit": {"type": "number", "default": 50},
            },
        },
    ),
    Tool(
        name="get_cost_estimate",
        description="Estimate cost for a request based on token usage",
        inputSchema={
            "type": "object",
            "properties": {
                "model": {"type": "string"},
                "input_tokens": {"type": "number"},
                "output_tokens": {"type": "number"},
            },
            "required": ["model", "input_tokens", "output_tokens"],
        },
    ),
]


async def list_tools(
    request_context, params: PaginatedRequestParams | None
) -> ListToolsResult:
    return ListToolsResult(tools=TOOLS)


async def call_tool(request_context, params: CallToolRequestParams) -> CallToolResult:
    name = params.name
    arguments = params.arguments or {}

    try:
        if name == "list_models":
            resp = requests.get(
                f"{GATEWAY_URL}/models", headers=get_headers(), timeout=10
            )
            data = resp.json()
            models = [m["id"] for m in data.get("data", [])]
            return CallToolResult(
                content=[
                    TextContent(
                        type="text",
                        text=f"Available models ({len(models)}):\n" + "\n".join(models),
                    )
                ]
            )

        elif name == "get_model_info":
            model_id = arguments["model_id"]
            resp = requests.get(
                f"{GATEWAY_URL}/models", headers=get_headers(), timeout=10
            )
            data = resp.json()
            for m in data.get("data", []):
                if m["id"] == model_id:
                    return CallToolResult(
                        content=[TextContent(type="text", text=json.dumps(m, indent=2))]
                    )
            return CallToolResult(
                content=[TextContent(type="text", text=f"Model {model_id} not found")]
            )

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
                "stream": stream,
            }
            resp = requests.post(
                f"{GATEWAY_URL}/chat/completions",
                headers=get_headers(),
                json=payload,
                timeout=60,
            )
            return CallToolResult(content=[TextContent(type="text", text=resp.text)])

        elif name == "get_routing_recommendation":
            task_type = arguments["task_type"]
            routes = {
                "coding": "qwen3-coder-30b-a3b-instruct",
                "reasoning": "glm-5.3",
                "fast": "glm-5.3-flash",
                "vision": "gemini-3.8-flash",
                "analysis": "gpt-4.1",
            }
            model = routes.get(task_type, "auto")
            return CallToolResult(
                content=[
                    TextContent(
                        type="text", text=f"Recommended model for {task_type}: {model}"
                    )
                ]
            )

        elif name == "get_system_metrics":
            conn = sqlite3.connect(os.path.join(DB_DIR, "metrics.db"))
            cursor = conn.cursor()
            since = (datetime.now() - timedelta(hours=24)).isoformat()
            cursor.execute(
                "SELECT COUNT(*) FROM request_logs WHERE timestamp > ?", (since,)
            )
            total = cursor.fetchone()[0]
            cursor.execute(
                "SELECT COUNT(*) FROM request_logs WHERE timestamp > ? AND status = 'success'",
                (since,),
            )
            success = cursor.fetchone()[0]
            cursor.execute(
                "SELECT AVG(latency_ms) FROM request_logs WHERE timestamp > ? AND latency_ms IS NOT NULL",
                (since,),
            )
            avg_lat = cursor.fetchone()[0] or 0
            conn.close()

            metrics = {
                "total_requests_24h": total,
                "success_rate": f"{(success / total * 100):.1f}%"
                if total > 0
                else "0%",
                "avg_latency_ms": round(avg_lat, 1),
                "error_rate": f"{((total - success) / total * 100):.1f}%"
                if total > 0
                else "0%",
            }
            return CallToolResult(
                content=[TextContent(type="text", text=json.dumps(metrics, indent=2))]
            )

        elif name == "get_provider_health":
            return CallToolResult(
                content=[
                    TextContent(
                        type="text", text="Provider health endpoint not yet implemented"
                    )
                ]
            )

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
                logs.append(
                    {
                        "id": row[0],
                        "timestamp": row[1],
                        "model": row[2],
                        "provider": row[3],
                        "input_tokens": row[4],
                        "output_tokens": row[5],
                        "latency_ms": row[6],
                        "status": row[7],
                    }
                )

            return CallToolResult(
                content=[TextContent(type="text", text=json.dumps(logs, indent=2))]
            )

        elif name == "get_cost_estimate":
            model = arguments["model"]
            input_tokens = arguments["input_tokens"]
            output_tokens = arguments["output_tokens"]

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

            return CallToolResult(
                content=[
                    TextContent(
                        type="text",
                        text=json.dumps(
                            {
                                "model": model,
                                "input_tokens": input_tokens,
                                "output_tokens": output_tokens,
                                "estimated_cost_usd": round(total, 6),
                                "input_cost_usd": round(input_cost, 6),
                                "output_cost_usd": round(output_cost, 6),
                            },
                            indent=2,
                        ),
                    )
                ]
            )

        else:
            return CallToolResult(
                content=[TextContent(type="text", text=f"Unknown tool: {name}")]
            )

    except Exception as e:
        return CallToolResult(
            content=[TextContent(type="text", text=f"Error: {str(e)}")]
        )


# Create server with callbacks
server = Server(
    name="freellmapi-gateway",
    version="1.0.0",
    on_list_tools=list_tools,
    on_call_tool=call_tool,
)


async def main():
    async with stdio_server() as (read_stream, write_stream):
        await server.run(
            read_stream, write_stream, server.create_initialization_options()
        )


if __name__ == "__main__":
    asyncio.run(main())
