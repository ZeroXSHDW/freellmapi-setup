#!/usr/bin/env python3
"""
OpenBot Agents MCP Server
Provides tools for managing and running OpenBot agents
"""

import asyncio
import json
import os
import subprocess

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

OPENBOT_DIR = os.path.expanduser("~/freellmapi-system/openbot")
AGENTS_DIR = os.path.join(OPENBOT_DIR, "Agents")

TOOLS = [
    Tool(
        name="list_agents",
        description="List all available OpenBot agents",
        inputSchema={"type": "object", "properties": {}},
    ),
    Tool(
        name="get_agent_info",
        description="Get detailed information about a specific agent",
        inputSchema={
            "type": "object",
            "properties": {"agent_name": {"type": "string"}},
            "required": ["agent_name"],
        },
    ),
    Tool(
        name="run_agent",
        description="Run an OpenBot agent with a prompt",
        inputSchema={
            "type": "object",
            "properties": {
                "agent_name": {"type": "string"},
                "prompt": {"type": "string"},
                "model": {"type": "string", "default": "freellmapi/auto"},
            },
            "required": ["agent_name", "prompt"],
        },
    ),
    Tool(
        name="list_workflows",
        description="List available OpenBot workflows",
        inputSchema={"type": "object", "properties": {}},
    ),
    Tool(
        name="run_workflow",
        description="Run an OpenBot workflow",
        inputSchema={
            "type": "object",
            "properties": {
                "workflow_name": {"type": "string"},
                "inputs": {"type": "object", "default": {}},
            },
            "required": ["workflow_name"],
        },
    ),
    Tool(
        name="get_agent_memory",
        description="Get memory/context for an agent",
        inputSchema={
            "type": "object",
            "properties": {"agent_name": {"type": "string"}},
            "required": ["agent_name"],
        },
    ),
    Tool(
        name="list_templates",
        description="List available agent templates",
        inputSchema={"type": "object", "properties": {}},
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
        if name == "list_agents":
            agents = []
            if os.path.exists(AGENTS_DIR):
                for f in os.listdir(AGENTS_DIR):
                    if f.endswith(".json"):
                        with open(os.path.join(AGENTS_DIR, f)) as fp:
                            data = json.load(fp)
                        agents.append(
                            {
                                "name": data.get("name", f[:-5]),
                                "model": data.get("model", "unknown"),
                                "description": data.get("description", ""),
                                "tools": data.get("tools", []),
                            }
                        )
            return CallToolResult(
                content=[TextContent(type="text", text=json.dumps(agents, indent=2))]
            )

        elif name == "get_agent_info":
            agent_name = arguments["agent_name"]
            agent_file = os.path.join(AGENTS_DIR, f"{agent_name}.json")
            if os.path.exists(agent_file):
                with open(agent_file) as f:
                    data = json.load(f)
                return CallToolResult(
                    content=[TextContent(type="text", text=json.dumps(data, indent=2))]
                )
            return CallToolResult(
                content=[TextContent(type="text", text=f"Agent {agent_name} not found")]
            )

        elif name == "run_agent":
            agent_name = arguments["agent_name"]
            prompt = arguments["prompt"]
            model = arguments.get("model", "freellmapi/auto")

            cmd = ["opencode", "run", "--pure", "--agent", agent_name, "-m", model]
            result = subprocess.run(
                cmd, input=prompt, capture_output=True, text=True, timeout=120
            )

            return CallToolResult(
                content=[
                    TextContent(
                        type="text",
                        text=json.dumps(
                            {
                                "agent": agent_name,
                                "prompt": prompt[:100] + "..."
                                if len(prompt) > 100
                                else prompt,
                                "stdout": result.stdout[-2000:],
                                "stderr": result.stderr[-1000:]
                                if result.stderr
                                else "",
                                "returncode": result.returncode,
                            },
                            indent=2,
                        ),
                    )
                ]
            )

        elif name == "list_workflows":
            workflows_dir = os.path.join(OPENBOT_DIR, "Workflows")
            workflows = []
            if os.path.exists(workflows_dir):
                for f in os.listdir(workflows_dir):
                    if f.endswith(".yaml") or f.endswith(".json"):
                        workflows.append(f[:-5] if f.endswith(".yaml") else f[:-5])
            return CallToolResult(
                content=[TextContent(type="text", text=json.dumps(workflows, indent=2))]
            )

        elif name == "run_workflow":
            workflow_name = arguments["workflow_name"]
            inputs = arguments.get("inputs", {})

            cmd = ["opencode", "run", "--pure", "--workflow", workflow_name]
            for k, v in inputs.items():
                cmd.extend(["-p", f"{k}={v}"])

            result = subprocess.run(cmd, capture_output=True, text=True, timeout=300)

            return CallToolResult(
                content=[
                    TextContent(
                        type="text",
                        text=json.dumps(
                            {
                                "workflow": workflow_name,
                                "inputs": inputs,
                                "stdout": result.stdout[-3000:],
                                "stderr": result.stderr[-1000:]
                                if result.stderr
                                else "",
                                "returncode": result.returncode,
                            },
                            indent=2,
                        ),
                    )
                ]
            )

        elif name == "get_agent_memory":
            agent_name = arguments["agent_name"]
            memory_file = os.path.join(OPENBOT_DIR, "Memory", f"{agent_name}.json")
            if os.path.exists(memory_file):
                with open(memory_file) as f:
                    data = json.load(f)
                return CallToolResult(
                    content=[TextContent(type="text", text=json.dumps(data, indent=2))]
                )
            return CallToolResult(
                content=[
                    TextContent(type="text", text=f"No memory found for {agent_name}")
                ]
            )

        elif name == "list_templates":
            templates_dir = os.path.join(OPENBOT_DIR, "Templates")
            templates = []
            if os.path.exists(templates_dir):
                for f in os.listdir(templates_dir):
                    if f.endswith(".json"):
                        with open(os.path.join(templates_dir, f)) as fp:
                            data = json.load(fp)
                        templates.append(
                            {
                                "name": data.get("name", f[:-5]),
                                "description": data.get("description", ""),
                                "category": data.get("category", "general"),
                            }
                        )
            return CallToolResult(
                content=[TextContent(type="text", text=json.dumps(templates, indent=2))]
            )

        else:
            return CallToolResult(
                content=[TextContent(type="text", text=f"Unknown tool: {name}")]
            )

    except subprocess.TimeoutExpired:
        return CallToolResult(
            content=[TextContent(type="text", text="Operation timed out")]
        )
    except Exception as e:
        return CallToolResult(
            content=[TextContent(type="text", text=f"Error: {str(e)}")]
        )


server = Server(
    name="openbot-agents",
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
