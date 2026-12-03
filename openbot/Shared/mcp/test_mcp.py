#!/usr/bin/env python3
import asyncio
import json
import subprocess
import sys

async def test_mcp_server(script_path):
    # Start the server
    proc = await asyncio.create_subprocess_exec(
        sys.executable, script_path,
        stdin=asyncio.subprocess.PIPE,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE
    )
    
    # Send initialize
    init_msg = {
        "jsonrpc": "2.0",
        "id": 1,
        "method": "initialize",
        "params": {
            "protocolVersion": "2024-11-05",
            "capabilities": {},
            "clientInfo": {"name": "test", "version": "1.0"}
        }
    }
    proc.stdin.write((json.dumps(init_msg) + "\n").encode())
    await proc.stdin.drain()
    
    # Read response
    line = await proc.stdout.readline()
    print("Init response:", line.decode().strip())
    
    # Send tools/list
    list_msg = {
        "jsonrpc": "2.0",
        "id": 2,
        "method": "tools/list",
        "params": {}
    }
    proc.stdin.write((json.dumps(list_msg) + "\n").encode())
    await proc.stdin.drain()
    
    # Read response
    line = await proc.stdout.readline()
    print("List tools response:", line.decode().strip())
    
    # Cleanup
    proc.terminate()
    await proc.wait()

if __name__ == "__main__":
    asyncio.run(test_mcp_server("/Users/user/freellmapi-system/openbot/Shared/mcp/servers/freellmapi-gateway.py"))