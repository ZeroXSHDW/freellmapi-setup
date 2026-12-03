#!/bin/bash
# Start all freellmapi services

set -e

echo "Starting FreeLLMAPI services..."

# Gateway (Docker)
echo "Starting gateway..."
launchctl load ~/freellmapi-system/launch-agents/com.freellmapi.plist 2>/dev/null || true

# Metrics server
echo "Starting metrics server..."
launchctl load ~/freellmapi-system/launch-agents/com.freellmapi.metrics.plist 2>/dev/null || true

# Health endpoint
echo "Starting health endpoint..."
launchctl load ~/freellmapi-system/launch-agents/com.freellmapi.health.plist 2>/dev/null || true

# Alert daemon
echo "Starting alert daemon..."
launchctl load ~/freellmapi-system/launch-agents/com.freellmapi.alert.plist 2>/dev/null || true

# Model warmup
echo "Starting model warmup..."
launchctl load ~/freellmapi-system/launch-agents/com.freellmapi.warm.plist 2>/dev/null || true

echo "Waiting for services to start..."
sleep 3

# Verify
echo "Verifying services..."
freellmapi-verify

echo "All services started!"