#!/usr/bin/env python3
"""Generate matching iOS, Android, store and Flutter artwork from one vector source."""
import json, pathlib, subprocess
root = pathlib.Path(__file__).resolve().parents[1]
brand = root / 'assets/branding'
logo = json.loads((brand / 'logo.json').read_text())
res = root / 'android/app/src/main/res'

def resize(source, target, size):
    target.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(['sips', '-z', str(size), str(size), str(source), '--out', str(target)], check=True, stdout=subprocess.DEVNULL)

def render(target, mode, size=1024):
    subprocess.run(['swift', '-module-cache-path', '/tmp/subscription-logo-module-cache', str(root / 'scripts/render_app_icon.swift'), str(brand / 'logo.json'), str(target), str(size), mode], check=True)

render(brand / 'app-icon.png', 'default')
render(brand / 'app-icon-dark.png', 'dark')
render(brand / 'app-icon-tinted.png', 'tinted')
render(brand / 'logo-foreground.png', 'foreground')
render(brand / 'logo-badge.png', 'badge')
resize(brand / 'logo-badge.png', brand / 'logo-preview.png', 320)
launch = root / 'ios/Runner/Assets.xcassets/LaunchImage.imageset'
for entry in json.loads((launch / 'Contents.json').read_text())['images']:
    resize(brand / 'logo-badge.png', launch / entry['filename'], 96 * int(entry['scale'][0]))
paths = ''.join(f'<path d="{p["d"]}" fill="{"white" if p["style"] == "fill" else "none"}" stroke="{"white" if p["style"] == "stroke" else "none"}" stroke-width="48" stroke-linecap="round" stroke-linejoin="round"/>' for p in logo['paths'])
(brand / 'logo.svg').write_text(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024"><defs><linearGradient id="bg" gradientUnits="userSpaceOnUse" x1="60" y1="0" x2="960" y2="1024"><stop stop-color="#A99CFF"/><stop offset="1" stop-color="#6352D4"/></linearGradient></defs><path fill="url(#bg)" d="M0 0H1024V1024H0Z"/>{paths}</svg>\n')
assets = root / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
old = json.loads((assets / 'Contents.json').read_text())
# Retain the explicit legacy size slots for iPhone/iPad on older iOS releases.
for entry in old['images']:
    if 'appearances' in entry: continue
    size = round(float(entry['size'].split('x')[0]) * float(entry.get('scale', '1x').replace('x','')))
    resize(brand / 'app-icon.png', assets / entry['filename'], size)
entries = [e for e in old['images'] if 'appearances' not in e]
for variant in ['dark', 'tinted']:
    filename = f'Icon-App-{variant}-1024.png'
    resize(brand / f'app-icon-{variant}.png', assets / filename, 1024)
    entries.append({'idiom':'universal', 'platform':'ios', 'size':'1024x1024', 'filename':filename,
                    'appearances':[{'appearance':'luminosity','value':variant}]})
(assets / 'Contents.json').write_text(json.dumps({'images':entries,'info':{'version':1,'author':'xcode'}}, indent=2)+'\n')
for density, size in {'mdpi':48,'hdpi':72,'xhdpi':96,'xxhdpi':144,'xxxhdpi':192}.items():
    resize(brand / 'app-icon.png', res / f'mipmap-{density}/ic_launcher.png', size)
render(brand / 'google-play-icon.png', 'play', 512)
foreground = '<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="1024" android:viewportHeight="1024">\n'
for item in logo['paths']:
    foreground += f'  <path android:pathData="{item["d"]}" android:fillColor="{"#FFFFFFFF" if item["style"] == "fill" else "#00000000"}" android:strokeColor="{"#FFFFFFFF" if item["style"] == "stroke" else "#00000000"}" android:strokeWidth="48" android:strokeLineCap="round" android:strokeLineJoin="round"/>\n'
foreground += '</vector>\n'
(res / 'drawable/ic_launcher_foreground.xml').write_text(foreground)
(res / 'drawable/ic_launcher_background.xml').write_text('''<vector xmlns:android="http://schemas.android.com/apk/res/android" xmlns:aapt="http://schemas.android.com/aapt" android:width="108dp" android:height="108dp" android:viewportWidth="1024" android:viewportHeight="1024">
  <path android:pathData="M0 0H1024V1024H0Z"><aapt:attr name="android:fillColor"><gradient android:type="linear" android:startX="60" android:startY="0" android:endX="960" android:endY="1024" android:startColor="#A99CFF" android:endColor="#6352D4"/></aapt:attr></path>
</vector>
''')
for qualifier in ['mipmap-anydpi-v26', 'mipmap-anydpi-v33']:
    folder = res / qualifier; folder.mkdir(exist_ok=True)
    mono = '\n  <monochrome android:drawable="@drawable/ic_launcher_foreground"/>' if qualifier.endswith('33') else ''
    (folder / 'ic_launcher.xml').write_text(f'''<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
  <background android:drawable="@drawable/ic_launcher_background"/>
  <foreground android:drawable="@drawable/ic_launcher_foreground"/>{mono}
</adaptive-icon>
''')
print('Generated iOS catalogs, Android adaptive/themed icons, store PNGs and shared logo artwork.')
