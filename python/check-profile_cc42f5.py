#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "59ae6883b53103c0ff5c0d3a3f8b7a7a2a3ebcebadc1f636dca8ec5434cefdf4", "source_sha256": "cc42f5ac5bb81f85f36374ef4f2b53d7c2f9837b601cde5059849a307c543c5b", "target_language": "python"}
# check-profile.js — portiert nach python
# Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-profile.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import sys
import json
import asyncio
from datetime import datetime
from playwright.async_api import async_playwright

# LEGACY PROTOTYPE: broad visual selectors may produce false positives.
# Use tiktok-monitor/tiktok_dispatch.py for account-scoped classification.

async def main():
    if len(sys.argv) < 2:
        print('Usage: python check-profile.py <username>', file=sys.stderr)
        sys.exit(1)

    username = sys.argv[1]

    async with async_playwright() as p:
        browser = await p.chromium.launch(headless=True)
        context = await browser.new_context(
            user_agent='Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
            viewport={'width': 1920, 'height': 1080}
        )
        page = await context.new_page()

        try:
            await page.goto(f'https://www.tiktok.com/@{username}', wait_until='domcontentloaded', timeout=30000)
            await page.wait_for_timeout(2000)

            # DSGVO-Banner schließen
            consent_selectors = [
                'button:has-text("Verstanden")',
                '[data-e2e="cookie-banner-accept"]',
                'button:has-text("Accept")',
                'button:has-text("Akzeptieren")',
                'button:has-text("Alle akzeptieren")',
                'button:has-text("Allow all")',
                'button:has-text("Accept all")'
            ]

            for selector in consent_selectors:
                btn = await page.query_selector(selector)
                if btn:
                    try:
                        await btn.click()
                        await page.wait_for_timeout(1000)
                        break
                    except:
                        pass

            # Warte auf vollständiges Laden
            await page.wait_for_timeout(3000)
            try:
                await page.wait_for_load_state('networkidle', timeout=5000)
            except:
                pass
            await page.wait_for_timeout(2000)

            # Check 1: data-e2e="live-icon"
            live_icon = await page.query_selector('[data-e2e="live-icon"]')

            # Check 2: LIVE Badge (exakter Text-Match, nicht substring)
            live_badge = await page.locator('text=/^LIVE$/i').first
            try:
                live_badge_visible = await live_badge.is_visible()
            except:
                live_badge_visible = False

            # Check 3: Roter Rahmen um Profilbild
            has_live_border = False
            profile_selectors = [
                'img[data-e2e="avatar"]',
                'div[data-e2e="profile-avatar"] img',
                '[class*="avatar"] img'
            ]

            for selector in profile_selectors:
                profile_img = await page.query_selector(selector)
                if profile_img:
                    styles = await profile_img.evaluate('''el => {
                        const computed = window.getComputedStyle(el);
                        const parent = el.parentElement;
                        const parentComputed = parent ? window.getComputedStyle(parent) : null;
                        return {
                            borderColor: computed.borderColor,
                            outlineColor: computed.outlineColor,
                            boxShadow: computed.boxShadow,
                            parentBorderColor: parentComputed ? parentComputed.borderColor : null
                        };
                    }''')

                    red_indicators = [styles.get('borderColor'), styles.get('outlineColor'), styles.get('parentBorderColor')]
                    for color in red_indicators:
                        if color and ('255' in color or 'fe2c55' in color or '#fe2c' in color):
                            has_live_border = True
                            break
                    if styles.get('boxShadow') and ('255' in styles['boxShadow'] or '254' in styles['boxShadow']):
                        has_live_border = True
                    if has_live_border:
                        break

            # Check 4: Live-Link
            live_link = await page.query_selector('a[href*="/live"]')
            has_live_link = live_link is not None

            # Check 5: Live-Indikator Klasse
            live_indicator = await page.query_selector('[class*="live-indicator"], div[class*="LiveBadge"]')

            is_live = any([live_icon, live_badge_visible, has_live_border, has_live_link, live_indicator])

            url = page.url

            result = {
                'username': username,
                'isLive': is_live,
                'url': url,
                'timestamp': datetime.utcnow().isoformat() + 'Z',
                'indicators': {
                    'liveIcon': live_icon is not None,
                    'liveBadge': live_badge_visible,
                    'liveBorder': has_live_border,
                    'liveLink': has_live_link,
                    'liveIndicator': live_indicator is not None
                }
            }

            print(json.dumps(result, indent=2))
            await browser.close()
            sys.exit(0 if is_live else 1)

        except Exception as e:
            await browser.close()
            error_result = {
                'error': True,
                'message': str(e)
            }
            print(json.dumps(error_result), file=sys.stderr)
            sys.exit(1)

if __name__ == '__main__':
    asyncio.run(main())
