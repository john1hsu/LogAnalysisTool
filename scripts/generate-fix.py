#!/usr/bin/env python3
"""
Reads the Apex classes specified by CLASS_NAMES env var (JSON array), finds which ones
exist on disk, sends them all to Claude to identify the root cause and generate a fix,
writes the fixed code back in place, and writes a PR description to /tmp/pr-body.md.
"""

import json
import os
import sys

import anthropic

CLASS_NAMES_JSON = os.environ["CLASS_NAMES"]
ERROR_FINDING = os.environ["ERROR_FINDING"]

# Parse the JSON array from Bedrock; fall back to treating it as a single class name.
try:
    candidate_names = json.loads(CLASS_NAMES_JSON)
    if not isinstance(candidate_names, list):
        candidate_names = [str(candidate_names)]
except json.JSONDecodeError:
    candidate_names = [CLASS_NAMES_JSON.strip()]

print(f"Candidate classes from Bedrock: {candidate_names}")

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

FIX_TOOL = {
    "name": "submit_apex_fix",
    "description": "Submit the selected Apex class fix and PR metadata.",
    "input_schema": {
        "type": "object",
        "properties": {
            "fixed_class": {
                "type": "string",
                "description": "Class name without .cls extension.",
            },
            "pr_title": {
                "type": "string",
                "description": "Concise PR title, max 72 chars, formatted like fix(ClassName): short description.",
            },
            "fixed_code": {
                "type": "string",
                "description": "Complete fixed Apex class source.",
            },
            "explanation": {
                "type": "string",
                "description": "Root cause analysis and summary of the change.",
            },
            "pr_body": {
                "type": "string",
                "description": "Markdown PR description with root cause, fix summary, and before/after comparison.",
            },
        },
        "required": ["fixed_class", "pr_title", "fixed_code", "explanation", "pr_body"],
    },
}

system_prompt = (
    "You are a senior Salesforce Apex engineer conducting a code review and bug fix. "
    "You will receive raw factual observations extracted from a debug log by an automated tool, "
    "followed by the source code of every Apex class that appeared in that log. "
    "Treat the observations as an unverified starting point — they may be incomplete or point to the wrong class. "
    "Your job is to:\n"
    "  1. Read ALL provided class sources carefully.\n"
    "  2. Determine the true root cause by reasoning from the code and the observations together.\n"
    "  3. Identify the single class that needs to change to fix the problem.\n"
    "  4. Implement the correct, production-quality fix.\n"
    "Use the submit_apex_fix tool exactly once with the complete fixed Apex source and PR metadata."
)

user_prompt = (
    f"Raw observations from the debug log (reported by automated tool — treat as unverified):\n"
    f"{ERROR_FINDING}\n\n"
    f"Apex class sources from the same log run:\n\n{classes_section}\n\n"
    "Investigate the code, determine the actual root cause, and fix it. "
    "Submit the complete fixed class source in fixed_code and the class name (without .cls) in fixed_class."
)

print(f"Calling Claude with {len(found_classes)} class(es)...")
message = client.messages.create(
    model="claude-opus-4-5",
    max_tokens=8192,
    messages=[{"role": "user", "content": user_prompt}],
    system=system_prompt,
    tools=[FIX_TOOL],
    tool_choice={"type": "tool", "name": "submit_apex_fix"},
)

if message.stop_reason == "max_tokens":
    print(
        "Error: Claude response was truncated (hit max_tokens limit). "
        "The Apex class may be too large to fix in a single response.",
        file=sys.stderr,
    )
    sys.exit(1)

result = None
for block in message.content:
    if getattr(block, "type", None) == "tool_use" and getattr(block, "name", None) == "submit_apex_fix":
        result = block.input
        break

if not result:
    print("Claude did not call submit_apex_fix with the generated fix.", file=sys.stderr)
    print(f"Raw response:\n{message.content}", file=sys.stderr)
    sys.exit(1)

fixed_class = result.get("fixed_class", "").strip()
pr_title = result.get("pr_title", "").strip()
fixed_code = result.get("fixed_code", "")
explanation = result.get("explanation", "")
pr_body = result.get("pr_body", f"Claude-generated fix for: {ERROR_FINDING}\n\n{explanation}")

# Fall back to a safe generated title if Claude omitted it or it exceeds the limit.
if not pr_title:
    pr_title = f"fix({fixed_class}): AI-generated fix"
pr_title = pr_title[:72]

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

with open(fixed_path, "r") as f:
    original_fixed_code = f.read()

with open("/tmp/original-fixed-class.cls", "w") as f:
    f.write(original_fixed_code)

with open("/tmp/generated-fix.json", "w") as f:
    json.dump(
        {
            "fixed_class": fixed_class,
            "fixed_path": fixed_path,
            "pr_title": pr_title,
            "explanation": explanation,
            "pr_body": pr_body,
            "candidate_classes": candidate_names,
        },
        f,
        indent=2,
    )
    f.write("\n")

with open(fixed_path, "w") as f:
    f.write(fixed_code)

with open("/tmp/pr-body.md", "w") as f:
    f.write("## AI-Generated Fix\n\n")
    f.write(f"**Class:** `{fixed_class}.cls`  \n")
    f.write(f"**Error:** {ERROR_FINDING}\n\n")
    f.write(pr_body)
    f.write("\n\n---\n*This PR was generated automatically by the Log Analysis Tool. Review carefully before merging.*\n")

# Expose outputs for use in subsequent GitHub Actions steps.
github_output = os.environ.get("GITHUB_OUTPUT")
if github_output:
    with open(github_output, "a") as f:
        f.write(f"fixed_class={fixed_class}\n")
        f.write(f"pr_title={pr_title}\n")

print(f"Successfully wrote fix to {fixed_path}")
print(f"Explanation: {explanation}")

