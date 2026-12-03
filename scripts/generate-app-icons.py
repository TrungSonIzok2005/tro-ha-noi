"""Render the existing house brand as launcher assets. No online image service needed.

Run with Backend/.venv/Scripts/python scripts/generate-app-icons.py.
Requires requirements-dev.txt and an installed Chrome/Edge browser.
The editable master is Frontend/assets/branding/app-icon.svg.
"""
from io import BytesIO
import json
from pathlib import Path
import re

from PIL import Image, ImageDraw
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parent.parent
FRONTEND = ROOT / 'Frontend'
BRANDING = FRONTEND / 'assets' / 'branding'
RES = FRONTEND / 'android' / 'app' / 'src' / 'main' / 'res'
IOS = FRONTEND / 'ios' / 'Runner' / 'Assets.xcassets' / 'AppIcon.appiconset'


def main():
    browser_path = next((p for p in [
        Path(r'C:\Program Files\Google\Chrome\Application\chrome.exe'),
        Path(r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'),
    ] if p.is_file()), None)
    if browser_path is None:
        raise SystemExit('Install Chrome/Edge to render the SVG master.')
    svg = (BRANDING / 'app-icon.svg').read_text(encoding='utf-8')
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path=str(browser_path), headless=True)
        page = browser.new_page(viewport={'width': 1024, 'height': 1024}, device_scale_factor=2)
        page.set_content('<style>html,body{margin:0;width:100%;height:100%}svg{display:block;width:100%;height:100%}</style>' + svg)
        source = Image.open(BytesIO(page.screenshot())).convert('RGB')
        browser.close()
    master = source.resize((1024, 1024), Image.Resampling.LANCZOS)
    master.save(BRANDING / 'app-icon.png', optimize=True)
    mask = Image.new('L', source.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, source.width - 1, source.height - 1), radius=source.width * .24, fill=255)
    legacy = source.convert('RGBA')
    legacy.putalpha(mask)
    for density, size in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
        target = RES / ('mipmap-' + density) / 'ic_launcher.png'
        legacy.resize((size, size), Image.Resampling.LANCZOS).save(target, optimize=True)
    # iOS applies its own mask; every exported PNG is opaque RGB without rounded corners.
    for target in IOS.glob('Icon-App-*.png'):
        match = re.fullmatch(r'Icon-App-([\d.]+)x[\d.]+@(\d)x\.png', target.name)
        if match is None:
            raise SystemExit('Unexpected icon filename: ' + target.name)
        size = round(float(match[1]) * int(match[2]))
        source.resize((size, size), Image.Resampling.LANCZOS).save(target, optimize=True)
    entries = json.loads((IOS / 'Contents.json').read_text(encoding='utf-8'))['images']
    for entry in entries:
        size = round(float(entry['size'].split('x')[0]) * int(entry['scale'][0]))
        with Image.open(IOS / entry['filename']) as icon:
            assert icon.size == (size, size) and icon.mode == 'RGB', entry['filename']
    print('Updated 5 Android legacy PNGs, all iOS icon sizes, and the 1024 px master.')


if __name__ == '__main__':
    main()
