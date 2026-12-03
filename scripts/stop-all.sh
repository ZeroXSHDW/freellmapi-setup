#!/bin/bash
# Stop all freellmapi services

echo "Stopping FreeLLMAPI services..."

launchctl unload ~/freellmapi-system/launch-agents/com.freellmapi.warm.plist 2>/dev/null || true
launchctl unload ~/freellmapi-system/launch-agents/com.freellmapi.alert.plist 2>/dev/null || true
launchctl unload ~/freellmapi-system/launch-agents/com.freellmapi.health.plist 2>/dev/null || true
launchctl unload ~/freellmapi-system/launch-agents/com.freellmapi.metrics.plist 2>/dev/null || true
launchctl unload ~/freellmapi-system/launch-agents/com.freellmapi.plist 2>/dev/null || true

echo "All services stopped!"