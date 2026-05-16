#!/usr/bin/env python3
"""
Reads the Apex class specified by CLASS_NAME env var, calls Claude to generate
a fix for the error described in ERROR_FINDING, writes the fixed code back in place,
and writes a PR description to /tmp/pr-body.md for the create-pull-request action.
"""

import os
import sys
import json
import anthropic

CLASS_NAME = os.environ["CLASS_NAME"]
ERROR_FINDING = os.environ["ERROR_FINDING"]
CLASS_PATH = f"force-app/main/default/classes/{CLASS_NAME}.cls"

if not os.path.exists(CLASS_PATH):
    print(f"Error: class file not found at {CLASS_PATH}", file=sys.stderr)
    sys.exit(1)

with open(CLASS_PATH, "r") as f:
    source_code = f.read()

client = anthropic.Anthropic()

system_prompt = (
    "You are a Salesforce Apex expert. "
    "You will receive an Apex class source file and a description of a bug or error found in a debug log. "
    "Respond ONLY with valid JSON in this exact shape, no markdown fences, no extra text:\n"
    '{"fixed_code": "<complete fixed Apex class source>", "explanation": "<what you changed and why>", "pr_body": "<markdown PR description with before/after explanation>"}'
)

user_prompt = (
    f"Error found in debug log:\n{ERROR_FINDING}\n\n"
    f"Apex class source ({CLASS_NAME}.cls):\n```apex\n{source_code}\n```\n\n"
    "Fix the error. Return the complete fixed class source in the fixed_code field."
)

print(f"Calling Claude to fix {CLASS_NAME}.cls...")
message = client.messages.create(
    model="claude-opus-4-5",
    max_tokens=4096,
    messages=[
        {"role": "user", "content": user_prompt}
    ],
    system=system_prompt,
)

raw = message.content[0].text.strip()

# Strip markdown fences if the model added them despite instructions
if raw.startswith("```"):
    raw = raw.split("```", 2)[1]
    if raw.startswith("json"):
        raw = raw[4:]
    if "```" in raw:
        raw = raw[:raw.rfind("```")]
    raw = raw.strip()

try:
    result = json.loads(raw)
except json.JSONDecodeError as e:
    print(f"Failed to parse Claude response as JSON: {e}", file=sys.stderr)
    print(f"Raw response:\n{raw}", file=sys.stderr)
    sys.exit(1)

fixed_code = result.get("fixed_code", "")
explanation = result.get("explanation", "")
pr_body = result.get("pr_body", f"Claude-generated fix for: {ERROR_FINDING}\n\n{explanation}")

if not fixed_code.strip():
    print("Claude returned empty fixed_code", file=sys.stderr)
    sys.exit(1)

with open(CLASS_PATH, "w") as f:
    f.write(fixed_code)

with open("/tmp/pr-body.md", "w") as f:
    f.write(f"## AI-Generated Fix\n\n")
    f.write(f"**Class:** `{CLASS_NAME}.cls`  \n")
    f.write(f"**Error:** {ERROR_FINDING}\n\n")
    f.write(pr_body)
    f.write("\n\n---\n*This PR was generated automatically by the Log Analysis Tool. Review carefully before merging.*\n")

print(f"Successfully wrote fix to {CLASS_PATH}")
print(f"Explanation: {explanation}")
