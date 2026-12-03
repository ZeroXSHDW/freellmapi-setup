#!/usr/bin/env python3
"""
Unified Model Router MCP Server
Provides intelligent model routing for both opencode and openbot
"""

import asyncio
import json
import os
import sqlite3
from datetime import datetime, timedelta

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

ROUTER_DIR = os.path.expanduser("~/freellmapi-system")
CAPS_FILE = os.path.join(
    ROUTER_DIR, "openbot/Shared/router/config/model-capabilities.json"
)
DB_DIR = os.path.expanduser("~/.freellmapi")

# Load capabilities once
with open(CAPS_FILE) as f:
    CAPS = json.load(f)

TOOLS = [
    Tool(
        name="route_task",
        description="Get the best model for a task type",
        inputSchema={
            "type": "object",
            "properties": {
                "task_type": {
                    "type": "string",
                    "enum": [
                        "coding",
                        "reasoning",
                        "fast",
                        "vision",
                        "analysis",
                        "creative",
                        "debugging",
                        "planning",
                    ],
                },
                "require_tools": {"type": "boolean", "default": False},
                "require_vision": {"type": "boolean", "default": False},
                "max_latency_ms": {"type": "number"},
                "prefer_free": {"type": "boolean", "default": True},
            },
            "required": ["task_type"],
        },
    ),
    Tool(
        name="compare_models",
        description="Compare models for a specific task",
        inputSchema={
            "type": "object",
            "properties": {
                "task_type": {"type": "string"},
                "models": {"type": "array", "items": {"type": "string"}},
            },
            "required": ["task_type"],
        },
    ),
    Tool(
        name="get_model_capabilities",
        description="Get capabilities for a model",
        inputSchema={
            "type": "object",
            "properties": {"model_id": {"type": "string"}},
            "required": ["model_id"],
        },
    ),
    Tool(
        name="list_models_by_capability",
        description="List models filtered by capabilities",
        inputSchema={
            "type": "object",
            "properties": {
                "tools": {"type": "boolean"},
                "vision": {"type": "boolean"},
                "min_context": {"type": "number"},
            },
        },
    ),
    Tool(
        name="get_routing_history",
        description="Get recent routing decisions",
        inputSchema={
            "type": "object",
            "properties": {"limit": {"type": "number", "default": 20}},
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
        if name == "route_task":
            task_type = arguments["task_type"]
            require_tools = arguments.get("require_tools", False)
            require_vision = arguments.get("require_vision", False)
            max_latency = arguments.get("max_latency_ms")
            prefer_free = arguments.get("prefer_free", True)

            candidates = []
            for mid, data in CAPS.items():
                if require_tools and not data.get("supports_tools", False):
                    continue
                if require_vision and not data.get("supports_vision", False):
                    continue
                if max_latency and data.get("avg_latency_ms", 0) > max_latency:
                    continue
                if prefer_free and data.get("cost_per_1k", 0) > 0.01:
                    continue

                score = data.get(f"{task_type}_score", 0)
                candidates.append((mid, score, data))

            candidates.sort(key=lambda x: x[1], reverse=True)
            top = candidates[:5]

            result = {
                "task_type": task_type,
                "recommended": top[0][0] if top else "auto",
                "alternatives": [
                    {
                        "model": m,
                        "score": s,
                        "tools": d.get("supports_tools"),
                        "vision": d.get("supports_vision"),
                    }
                    for m, s, d in top
                ],
            }
            return CallToolResult(
                content=[TextContent(type="text", text=json.dumps(result, indent=2))]
            )

        elif name == "compare_models":
            task_type = arguments["task_type"]
            models = arguments.get("models", [])

            if not models:
                candidates = [
                    (mid, data.get(f"{task_type}_score", 0), data)
                    for mid, data in CAPS.items()
                ]
                candidates.sort(key=lambda x: x[1], reverse=True)
                models = [m for m, _, _ in candidates[:5]]

            comparison = []
            for mid in models:
                if mid in CAPS:
                    d = CAPS[mid]
                    comparison.append(
                        {
                            "model": mid,
                            "score": d.get(f"{task_type}_score", 0),
                            "tools": d.get("supports_tools", False),
                            "vision": d.get("supports_vision", False),
                            "context": d.get("context_limit", 0),
                            "avg_latency_ms": d.get("avg_latency_ms", 0),
                            "cost_per_1k": d.get("cost_per_1k", 0),
                        }
                    )

            return CallToolResult(
                content=[
                    TextContent(type="text", text=json.dumps(comparison, indent=2))
                ]
            )

        elif name == "get_model_capabilities":
            model_id = arguments["model_id"]
            if model_id in CAPS:
                return CallToolResult(
                    content=[
                        TextContent(
                            type="text", text=json.dumps(CAPS[model_id], indent=2)
                        )
                    ]
                )
            return CallToolResult(
                content=[TextContent(type="text", text=f"Model {model_id} not found")]
            )

        elif name == "list_models_by_capability":
            tools = arguments.get("tools")
            vision = arguments.get("vision")
            min_context = arguments.get("min_context", 0)

            filtered = []
            for mid, data in CAPS.items():
                if tools is not None and data.get("supports_tools") != tools:
                    continue
                if vision is not None and data.get("supports_vision") != vision:
                    continue
                if data.get("context_limit", 0) < min_context:
                    continue
                filtered.append(mid)

            return CallToolResult(
                content=[TextContent(type="text", text=json.dumps(filtered, indent=2))]
            )

        elif name == "get_routing_history":
            limit = arguments.get("limit", 20)
            conn = sqlite3.connect(os.path.join(DB_DIR, "metrics.db"))
            cursor = conn.cursor()
            since = (datetime.now() - timedelta(days=7)).isoformat()
            cursor.execute(
                """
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
            """,
                (since, limit),
            )
            rows = cursor.fetchall()
            conn.close()

            history = [
                {"model": r[0], "requests": r[1], "inferred_task": r[2]} for r in rows
            ]
            return CallToolResult(
                content=[TextContent(type="text", text=json.dumps(history, indent=2))]
            )

        else:
            return CallToolResult(
                content=[TextContent(type="text", text=f"Unknown tool: {name}")]
            )

    except Exception as e:
        return CallToolResult(
            content=[TextContent(type="text", text=f"Error: {str(e)}")]
        )


server = Server(
    name="unified-router",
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
