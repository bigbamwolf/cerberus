#!/usr/bin/env python3
"""CERBERUS HEAD 4. browser-use autonomous runner on the shared CDP substrate.

Last resort only. Heads 1, 2 and 3 come first.
"""
import argparse
import asyncio
import json
import os
import sys
from datetime import datetime
from pathlib import Path

CDP_URL = os.environ.get("CERBERUS_CDP_URL", f"http://127.0.0.1:{os.environ.get('CERBERUS_PORT', '9222')}")
STATE = Path(os.environ.get("CERBERUS_STATE_DIR", Path(__file__).resolve().parent.parent / "state"))
LEDGER = STATE / "tier4_runs.jsonl"

BLOCKED = (
    "transfer", "disburse", "send money", "pay now", "checkout",
    "place order", "confirm payment", "delete account", "close account",
    "withdraw", "wire", "publish", "post to",
)


def guard(task: str) -> None:
    hit = [w for w in BLOCKED if w in task.lower()]
    if hit:
        sys.exit(
            f"[cerberus:t4] REFUSED. Task contains a gated action: {', '.join(hit)}.\n"
            "              Money, outward sends, and destructive actions never run "
            "autonomously. Do it by hand."
        )


def build_llm():
    if os.getenv("ANTHROPIC_API_KEY"):
        from browser_use.llm import ChatAnthropic
        return ChatAnthropic(model=os.getenv("CERBERUS_T4_MODEL", "claude-sonnet-5"))
    if os.getenv("OPENAI_API_KEY"):
        from browser_use.llm import ChatOpenAI
        return ChatOpenAI(model=os.getenv("CERBERUS_T4_MODEL", "gpt-4.1"))
    if os.getenv("GOOGLE_API_KEY"):
        from browser_use.llm import ChatGoogle
        return ChatGoogle(model=os.getenv("CERBERUS_T4_MODEL", "gemini-2.5-flash"))
    sys.exit("[cerberus:t4] DORMANT. No llm api key in env. export ANTHROPIC_API_KEY=sk-ant-...")


async def main() -> int:
    ap = argparse.ArgumentParser(prog="cerberus t4")
    ap.add_argument("task", help="goal in natural language")
    ap.add_argument("--max-steps", type=int, default=25, help="hard step cap (default 25)")
    ap.add_argument("--cdp", default=CDP_URL, help="cdp endpoint of the shared substrate")
    args = ap.parse_args()

    guard(args.task)

    from browser_use import Agent, Browser

    browser = Browser(cdp_url=args.cdp)
    agent = Agent(task=args.task, llm=build_llm(), browser=browser)

    started = datetime.now().isoformat(timespec="seconds")
    print(f"[cerberus:t4] substrate={args.cdp} cap={args.max_steps} steps", file=sys.stderr)
    history = await agent.run(max_steps=args.max_steps)

    result = history.final_result()
    record = {
        "started": started,
        "finished": datetime.now().isoformat(timespec="seconds"),
        "task": args.task,
        "steps": len(history.history),
        "done": history.is_done(),
        "result": result,
    }
    STATE.mkdir(parents=True, exist_ok=True)
    with LEDGER.open("a") as fh:
        fh.write(json.dumps(record) + "\n")

    print(result if result else "[cerberus:t4] no final result")
    print(
        f"[cerberus:t4] {record['steps']} steps, done={record['done']}. "
        "Now WRITE THIS BACK DOWN to a Head 1 playwright script.",
        file=sys.stderr,
    )
    return 0 if history.is_done() else 1


if __name__ == "__main__":
    raise SystemExit(asyncio.run(main()))
