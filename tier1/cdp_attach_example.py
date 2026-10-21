#!/usr/bin/env python3
"""CERBERUS HEAD 1 starter. Attach Playwright to the shared CDP substrate.

Copy this file per flow and commit the selectors once a flow is known.
Raise the substrate first with `cerberus up`.

usage: python3 tier1/cdp_attach_example.py https://example.com [--shot out.png]
"""
import argparse
import os
import sys

from playwright.sync_api import sync_playwright

CDP_URL = os.environ.get("CERBERUS_CDP_URL", f"http://127.0.0.1:{os.environ.get('CERBERUS_PORT', '9222')}")


def main() -> int:
    ap = argparse.ArgumentParser(prog="cdp_attach_example")
    ap.add_argument("url")
    ap.add_argument("--shot", help="save a screenshot to this path")
    args = ap.parse_args()

    with sync_playwright() as pw:
        try:
            browser = pw.chromium.connect_over_cdp(CDP_URL)
        except Exception as exc:
            print(f"[cerberus:t1] cdp not reachable at {CDP_URL}: {exc}. Run: cerberus up", file=sys.stderr)
            return 2
        ctx = browser.contexts[0] if browser.contexts else browser.new_context()
        page = ctx.new_page()
        page.goto(args.url, wait_until="domcontentloaded", timeout=60000)
        print(f"title: {page.title()}")
        print(f"url:   {page.url}")
        if args.shot:
            page.screenshot(path=args.shot, full_page=True)
            print(f"shot:  {args.shot}")
        page.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
