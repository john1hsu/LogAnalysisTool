#!/usr/bin/env python3
"""
Reads the Apex classes specified by CLASS_NAMES env var (JSON array), finds which ones
exist on disk, sends them all to Claude to identify the root cause and generate a fix,
writes the fixed code back in place, and writes a PR description to /tmp/pr-body.md.
"""

import os
import sys
import json
import anthropic

CLASS_NAMES_JSON = os.environ["CLASS_NAMES"]
ERROR_FINDING = os.environ["ERROR_FINDING"]

# Parse the JSON array from Ollama; fall back to treating it as a single class name.
try:
    candidate_names = json.loads(CLASS_NAMES_JSON)
    if not isinstance(candidate_names, list):
        candidate_names = [str(candidate_names)]
except json.JSONDecodeError:
    candidate_names = [CLASS_NAMES_JSON.strip()]

print(f"Candidate classes from Ollama: {candidate_names}")

# Load every candidate class that actually exists on disk.
found_classes = {}
for name in candidate_names:
    path = f"force-app/main/default/classes/{name}.cls"
    if os.path.exists(path):
        with open(path, "r") as f:
            found_classes[name] = f.read()
        print(f"  Found: {path}")
    else:
        print(f"  Not found (skipping): {path}")

if not found_classes:
    print(
        f"Error: none of the candidate class files found on disk: {candidate_names}",
        file=sys.stderr,
    )
    sys.exit(1)

# Build a single prompt with all found classes so Claude can pick the right one.
classes_section = "\n\n".join(
    f"=== {name}.cls ===\n{code}" for name, code in found_classes.items()
)

client = anthropic.Anthropic()

system_prompt = (
    "You are a Salesforce Apex expert. "
    "You will receive one or more Apex class source files and a description of a bug or error found in a debug log. "
    "Identify which single class is the root cause and fix it. "
    "Respond ONLY with valid JSON, no markdown fences, no extra text, in this exact shape:\n"
    '{"fixed_class": "<class name without .cls>", "fixed_code": "<complete fixed Apex class source>", '
    '"explanation": "<what you changed and why>", "pr_body": "<markdown PR description with before/after explanation>"}'
)

user_prompt = (
    f"Error found in debug log:\n{ERROR_FINDING}\n\n"
    f"Apex class files to examine:\n\n{classes_section}\n\n"
    "Identify which class contains the bug and fix it. "
    "Return the complete fixed class source in fixed_code and the class name (without .cls) in fixed_class."
)

print(f"Calling Claude with {len(found_classes)} class(es)...")
message = client.messages.create(
    model="claude-opus-4-5",
    max_tokens=4096,
    messages=[{"role": "user", "content": user_prompt}],
    system=system_prompt,
)

raw = message.content[0].text.strip()

# Strip markdown fences if the model added them despite instructions.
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

fixed_class = result.get("fixed_class", "").strip()
fixed_code = result.get("fixed_code", "")
explanation = result.get("explanation", "")
pr_body = result.get("pr_body", f"Claude-generated fix for: {ERROR_FINDING}\n\n{explanation}")

if not fixed_class:
    print("Claude returned empty fixed_class", file=sys.stderr)
    sys.exit(1)
if not fixed_code.strip():
    print("Claude returned empty fixed_code", file=sys.stderr)
    sys.exit(1)

fixed_path = f"force-app/main/default/classes/{fixed_class}.cls"
if not os.path.exists(fixed_path):
    print(f"Error: Claude returned fixed_class '{fixed_class}' but {fixed_path} does not exist", file=sys.stderr)
    sys.exit(1)

with open(fixed_path, "w") as f:
    f.write(fixed_code)

with open("/tmp/pr-body.md", "w") as f:
    f.write("## AI-Generated Fix\n\n")
    f.write(f"**Class:** `{fixed_class}.cls`  \n")
    f.write(f"**Error:** {ERROR_FINDING}\n\n")
    f.write(pr_body)
    f.write("\n\n---\n*This PR was generated automatically by the Log Analysis Tool. Review carefully before merging.*\n")

# Expose the fixed class name as a GitHub Actions output.
github_output = os.environ.get("GITHUB_OUTPUT")
if github_output:
    with open(github_output, "a") as f:
        f.write(f"fixed_class={fixed_class}\n")

print(f"Successfully wrote fix to {fixed_path}")
print(f"Explanation: {explanation}")

