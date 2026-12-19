#!/usr/bin/env python3
"""Interrupt downloads in a disposable Chrome context. No API keys or paid calls."""
import argparse
from collections import Counter
from pathlib import Path
from urllib.parse import urljoin, urlsplit

from playwright.sync_api import sync_playwright


def check(page, base):
    # A real purchase should survive an outage without charging the party twice.
    play = urljoin(base, "play/")
    page.goto(play, wait_until="domcontentloaded")
    page.locator('#sheet[open][data-kind="deploy"]').wait_for()
    assert page.inner_text("#wallet") == "5 Gold"
    for code in (8, 11, 19):
        page.locator(f'#sheet[open] button[data-code="{code}"]').click()
    page.locator("#authorize").click()
    assert page.inner_text("#wallet") == "3 Gold"
    saved = page.evaluate("JSON.stringify(localStorage)")
    assert saved != "{}"

    counts = Counter()
    failures = {}
    errors = []
    page.on("pageerror", lambda error: errors.append(str(error)))

    def intercept(route):
        name = urlsplit(route.request.url).path.split("/")[-1]
        if name in failures:
            counts[name] += 1
            if counts[name] <= failures[name]:
                route.abort("internetdisconnected")
                return
        route.continue_()

    page.route("**/*", intercept)
    failures.update({"edition.json": 1, "game.wasm": 1, "actors.bin": 1, "realm.png": 2})
    page.reload(wait_until="domcontentloaded")
    page.wait_for_function("document.querySelector('#loading').hidden")
    assert counts == {name: n + 1 for name, n in failures.items()}, counts
    assert page.inner_text("#wallet") == "3 Gold"
    assert page.evaluate("JSON.stringify(localStorage)") == saved
    print("Recovered the game, model bundle and artwork with the purchase intact")

    counts.clear()
    failures.clear()
    failures.update({"study.json": 1, "game.wasm": 1, "realm.png": 1})
    page.goto(urljoin(play, "networks/#turning-point"), wait_until="domcontentloaded")
    page.locator("body[data-cut][data-ready]").wait_for()
    assert "Lab result reproduced" in page.inner_text("#seed")
    assert page.get_attribute("#painted", "aria-pressed") == "true"
    assert all(counts[name] >= 2 for name in failures), counts
    print("Recovered the paired replay after interrupted data and image requests")

    counts.clear()
    failures.clear()
    failures["edition.json"] = 99
    page.goto(play, wait_until="domcontentloaded")
    page.wait_for_function("document.querySelector('#loading').textContent.includes('Refresh to retry')")
    assert counts == {"edition.json": 3}, counts
    assert page.evaluate("JSON.stringify(localStorage)") == saved
    print("A persistent outage stopped after three attempts without changing the save")

    counts.clear()
    failures.clear()
    failures.update({"motion.patch": 2, "text.js": 1})
    page.goto(urljoin(base, "#patch"), wait_until="domcontentloaded")
    page.locator("#apply").click()
    page.get_by_role("button", name="Reload example").wait_for()
    assert counts == {"motion.patch": 3, "text.js": 1}, counts
    with page.expect_navigation(wait_until="domcontentloaded"):
        page.get_by_role("button", name="Reload example").click()
    page.locator("#apply").click()
    page.locator("#status.ok").wait_for()
    assert "14/14" in page.inner_text("#status")
    assert page.evaluate("JSON.stringify(localStorage)") == saved
    assert not errors, errors
    print("Replayed all 14 hunks after an interrupted patch download and module import")

    counts.clear()
    failures.clear()
    ext = page.locator("#pair").get_attribute("data-src").rsplit(".", 1)[1]
    failures.update({f"spell.{ext}": 1, f"trailer.{ext}": 1, "trailer.vtt": 1})
    page.locator("#motion").click()
    page.wait_for_function("document.querySelector('#pair').currentTime > 0.05")
    page.locator('a[data-film="trailer"]').click()
    page.wait_for_function("document.querySelector('#player').currentTime > 0.05")
    page.locator("#player").evaluate("v => v.textTracks[0].mode = 'showing'")
    page.wait_for_function("document.querySelector('#player').textTracks[0]?.cues?.length > 0")
    assert all(counts[name] >= 2 for name in failures), counts
    page.locator("#close").click()
    page.wait_for_function("!document.querySelector('#player').hasAttribute('src')")
    print("Recovered the comparison, trailer and English captions after dropped requests")

    # Close during the backoff, then make sure the stale timer never restarts playback.
    failures[f"farewell.{ext}"] = 99
    page.locator('a[data-film="farewell"]').click()
    page.wait_for_function("!!document.querySelector('#player').error")
    page.locator("#close").click()
    page.wait_for_function("!document.querySelector('#player').hasAttribute('src')")
    requests = counts[f"farewell.{ext}"]
    page.wait_for_timeout(650)
    assert requests == counts[f"farewell.{ext}"], counts
    # currentSrc can still name the old film after the player releases it.
    assert page.locator("#player").evaluate(
        "v => v.paused && !v.hasAttribute('src') && v.networkState === v.NETWORK_EMPTY")
    assert not errors, errors
    print("Closing the film canceled the pending retry")

    # A movie outage must still leave the three matched close-ups usable.
    counts.clear()
    failures.clear()
    failures[f"spell.{ext}"] = 99
    page.reload(wait_until="domcontentloaded")
    page.locator("#motion").click()
    page.locator(".sal-readout").filter(has_text="Video unavailable").wait_for()
    assert counts == {f"spell.{ext}": 3}, counts
    for beat in ("flight", "impact", "release"):
        page.locator(f'[data-pose="{beat}"]').click()
        page.locator(f'[data-beat="{beat}"]:not([data-live])').wait_for()
    assert counts == {f"spell.{ext}": 3}, counts
    assert not errors, errors
    print("All three stills remained available during a persistent movie outage")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url", help="root URL of a local static build")
    args = parser.parse_args()
    target = urlsplit(args.url)
    if target.scheme != "http" or target.hostname not in ("localhost", "127.0.0.1", "::1"):
        parser.error("use the server on your own machine for fault injection")
    with sync_playwright() as api:
        browser = api.chromium.launch(
            channel="chrome" if Path("/opt/google/chrome/chrome").is_file() else None,
            chromium_sandbox=True, args=["--mute-audio", "--disable-background-networking"])
        context = browser.new_context(service_workers="block", reduced_motion="reduce")
        check(context.new_page(), args.url.rstrip("/") + "/")
        context.close()
        browser.close()
