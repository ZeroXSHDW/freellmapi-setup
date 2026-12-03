#!/bin/bash
# Unified Agent Registry - Single source of truth for agents across opencode and openbot

set -e

REGISTRY_DIR=~/freellmapi-system/openbot/Shared/registry
mkdir -p "$REGISTRY_DIR"/{agents,capabilities,templates}

# Agent definition schema (JSON Schema)
cat > "$REGISTRY_DIR/agent.schema.json" <<'SCHEMA'
{
  "$schema": "http://json-schema.org/draft-07/schema#",
  "title": "Unified Agent Definition",
  "type": "object",
  "required": ["name", "description", "type", "capabilities", "model_preferences", "tools"],
  "properties": {
    "name": {"type": "string", "pattern": "^[a-z-]+$"},
    "description": {"type": "string"},
    "type": {"type": "string", "enum": ["opencode", "openbot", "unified"]},
    "version": {"type": "string", "default": "1.0.0"},
    "author": {"type": "string"},
    "license": {"type": "string"},
    "tags": {"type": "array", "items": {"type": "string"}},
    "capabilities": {
      "type": "array",
      "items": {"type": "string"},
      "minItems": 1
    },
    "model_preferences": {
      "type": "object",
      "required": ["primary", "reasoning", "fallback"],
      "properties": {
        "primary": {"type": "string"},
        "reasoning": {"type": "string"},
        "fallback": {"type": "array", "items": {"type": "string"}}
      }
    },
    "tools": {
      "type": "array",
      "items": {"type": "string"}
    },
    "prompts": {
      "type": "object",
      "additionalProperties": {"type": "string"}
    },
    "parameters": {
      "type": "object",
      "additionalProperties": {
        "type": "object",
        "properties": {
          "type": {"type": "string"},
          "default": {},
          "description": {"type": "string"}
        }
      }
    },
    "opencode_config": {
      "type": "object",
      "properties": {
        "agent_name": {"type": "string"},
        "model": {"type": "string"},
        "tools": {"type": "array", "items": {"type": "string"}}
      }
    },
    "openbot_config": {
      "type": "object",
      "properties": {
        "agent_id": {"type": "string"},
        "system_prompt": {"type": "string"},
        "skills": {"type": "array", "items": {"type": "string"}}
      }
    }
  }
}
SCHEMA

echo "✅ Registry schema created"