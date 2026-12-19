#!/usr/bin/env python3
"""Browser smoke test for a served copy of the static release. No generation."""
import argparse
from pathlib import Path
from urllib.parse import urljoin, urlsplit
from playwright.sync_api import sync_playwright


def validate(page, root, phone):
    def go(path=""):
        page.goto(urljoin(root, path), wait_until="domcontentloaded", timeout=90000)

    def press(selector):
        target = page.locator(selector)
        target.tap() if phone else target.click()

    def fits():
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth + 1"), page.url

    go()
    page.wait_for_function("!document.getElementById('apply').disabled")
    fits()
    assert page.evaluate("document.querySelectorAll('[id]').length===new Set(Array.from(document.querySelectorAll('[id]'), n=>n.id)).size")
    snapshot = page.evaluate("JSON.stringify(localStorage)")
    if phone:
        press("#navToggle")
        assert page.get_attribute("#navToggle", "aria-expanded") == "true"
        assert page.evaluate("document.activeElement.getAttribute('href')") == "#company"
        page.keyboard.press("Escape")
        assert page.evaluate("document.activeElement.id") == "navToggle"
        press("#navToggle")
    press('#menu a[href="#company"]')
    assert page.get_attribute("#navToggle", "aria-expanded") == "false"
    for captain, move, first, second in (
        ("bram", "Shield Leap", "Griffin Rider", "Siege Guard"),
        ("linn", "Fire Arrow", "Falconer", "Wind Archer"),
        ("odo", "Fireball", "Dragon Rider", "Storm Caller"),
        ("maud", "Mend", "Abbess", "Swan Rider"),
    ):
        press(f'[data-captain="{captain}"]')
        assert page.inner_text("#clashTitle") == move
        assert first in page.inner_text("#later")
        press("#paths button:last-child")
        assert second in page.inner_text("#later")
        assert page.locator("#clash").evaluate("v=>v.paused")  # Reduced motion.
        press("#watchScene")
        page.wait_for_function('document.querySelector("#clash").currentTime>0.05')
        assert f"/scenes/{captain}." in page.locator("#clash").evaluate("v=>v.currentSrc")
        press("#watchScene")
        fits()
    assert snapshot == page.evaluate("JSON.stringify(localStorage)")
    page.locator("#how picture img").scroll_into_view_if_needed()
    page.locator("#how picture img").evaluate("img=>img.decode()")
    assert page.locator("#how picture img").evaluate("img=>img.currentSrc").endswith(
        "loop-mobile.svg" if phone else "loop.svg")
    print("  Commander clips, promotions, no-save preview and loop diagram passed")
    assert "burning_core" in page.inner_text("#sample")
    viewer = page.locator("[data-compare]")
    assert viewer.locator(".sal-heading b").all_text_contents() == ["Before", "After"]
    before, after = [pane.bounding_box() for pane in viewer.locator(".sal-crop").all()]
    assert all(abs(before[key] - after[key]) < 0.1 for key in ("width", "height"))
    assert after["y" if phone else "x"] > before["y" if phone else "x"]
    for beat, frame in (("release", 26), ("impact", 49), ("flight", 34)):
        press(f'[data-pose="{beat}"]')
        assert page.input_value("#seek") == str(frame)
        assert viewer.get_attribute("data-beat") == beat
        assert viewer.get_attribute("data-live") is None
        assert page.locator("#pair").evaluate("v => v.paused")
        fits()
    assert "sparks" in viewer.inner_text().lower()
    assert page.inner_text("#motion") == "Play both"
    assert page.locator("#pair").get_attribute("src") is None
    press(".sal-scale")
    page.locator("[data-wide][data-live]").wait_for()
    # A decoder can report success while returning empty frames.
    assert viewer.locator("canvas").evaluate_all("""panes => {
        const [before, after] = panes.map(c => c.getContext('2d').getImageData(0, 0, 900, 400).data);
        return before[3] === 255 && after[3] === 255 && before.some((v, i) => Math.abs(v - after[i]) > 30);
    }""")
    press(".sal-scale")
    assert viewer.get_attribute("data-live") is None
    page.locator("#seek").press("ArrowRight")
    page.locator("[data-compare][data-live]").wait_for()
    assert page.input_value("#seek") == "35"
    press("#apply")
    page.locator("#status.ok").wait_for()
    assert page.inner_text("#status") == "14/14 hunks · both files match"
    assert page.locator("#digests li").count() == 2
    assert page.locator("#pair").evaluate("v => v.paused")
    assert page.input_value("#seek") == "35"
    press('[data-pose="release"]')
    press("#motion")
    page.wait_for_function("document.querySelector('[data-playing][data-live]') && document.querySelector('#seek').value > 27")
    press("#motion")
    assert page.locator("#pair").evaluate("v => v.paused && v.playbackRate === 0.5")
    press("#apply")
    assert not page.locator("#digests li").count()
    assert viewer.locator(".sal-crop").nth(1).is_visible()
    print("  Matched close-ups, full view, playback, Patchling replay and reset passed")
    fits()

    for key, duration in (("trailer", 30), ("gameplay", 123.6), ("director", 14.6), ("farewell", 25.33)):
        press(f'a[data-film="{key}"]')
        page.wait_for_function('document.querySelector("#player").currentTime>0.05')
        player = page.locator("#player")
        assert abs(player.evaluate("v=>v.duration") - duration) < 0.15
        player.evaluate("v=>v.textTracks[0].mode='showing'")
        page.wait_for_function('document.querySelector("#player").textTracks[0]?.cues?.length>0')
        assert page.get_attribute("#download", "href").endswith(f"/media/{key}.mp4")
        press("#close")
        page.locator("#cinema").wait_for(state="hidden")
        page.wait_for_function('document.querySelector("#player").paused && !document.querySelector("#player").hasAttribute("src")')
    print("  All films and caption tracks played")

    press(".intro a[href='play/']")
    page.locator('#sheet[open][data-kind="deploy"]').wait_for()
    assert "Bell Bridge" in page.inner_text("#sheettitle")
    assert "5 Gold" in page.inner_text("#wallet")
    fits()
    snapshot = page.evaluate("JSON.stringify(localStorage)")
    press("#lookAhead")
    press("#trialOff")
    assert page.get_attribute("#trialOff", "aria-pressed") == "true"
    press("#trialOn")
    press("#visionExit")
    assert snapshot == page.evaluate("JSON.stringify(localStorage)")
    print("  Deployment and no-save tactics preview passed")

    go("play/networks/#teams")
    page.locator("#surveyRows tr").first.wait_for()
    assert page.locator("#surveyRows tr").count() == 4
    press("#trialButton")
    page.locator("#impactRows tr").first.wait_for()
    assert page.locator("#impactRows tr").count() == 4
    print("  Four-way comparison completed")
    # Hash navigation within an open study is interactive. Open a new
    # document as a visitor following the reversal link would do.
    go()
    press('a[href="play/networks/#turning-point"]')
    page.locator("body[data-cut][data-ready]").wait_for()
    assert "Lab result reproduced" in page.inner_text("#seed")
    assert page.get_attribute("#painted", "aria-pressed") == "true"
    fits()
    press("#closeCut")
    page.locator("body:not([data-cut])").wait_for()
    assert snapshot == page.evaluate("JSON.stringify(localStorage)")
    print("  Paired battle replay passed")
    # A visible button is not necessarily ready. Click as soon as possible
    # to cover the first load on a small screen with a cold Wasm cache.
    for model in ("flight", "director"):
        go()
        go("play/networks/#" + model)
        press("#compareArt")
        page.wait_for_function("document.getElementById('artCheck').textContent.length > 0")
        result = page.inner_text("#artCheck")
        if model == "director":
            assert "Reduced motion" in result, result
        else:
            assert "13 frames" in result, result
    print("  Flight and reduced-motion director comparison passed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url", help="base URL of the exported site")
    args = parser.parse_args()
    root = args.url.rstrip("/") + "/"
    assert urlsplit(root).scheme in ("https", "http")
    with sync_playwright() as api:
        browser = api.chromium.launch(
            channel="chrome" if Path("/opt/google/chrome/chrome").is_file() else None,
            chromium_sandbox=True, args=["--mute-audio", "--disable-background-networking"])
        for width, height in ((1366, 768), (390, 844)):
            print(f"Testing {width} × {height}")
            mobile = width < 500
            context = browser.new_context(
                viewport={"width": width, "height": height}, has_touch=mobile,
                is_mobile=mobile, reduced_motion="reduce", service_workers="block")
            page = context.new_page()
            page.set_default_timeout(60000)
            errors = []
            page.on("pageerror", lambda e: errors.append(str(e)))
            page.on("response", lambda r: errors.append(f"{r.status} {r.url}") if r.status >= 400 else None)
            validate(page, root, mobile)
            assert not errors, errors
            context.close()
        browser.close()
