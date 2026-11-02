#!/usr/bin/env python3
"""Generate matching iOS, Android, store and Flutter artwork from one vector source."""
import json, pathlib, shutil, subprocess
root = pathlib.Path(__file__).resolve().parents[1]
brand = root / 'assets/branding'
res = root / 'android/app/src/main/res'

def resize(source, target, size):
    target.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(['sips', '-z', str(size), str(size), str(source), '--out', str(target)], check=True, stdout=subprocess.DEVNULL)

# app-icon.png and logo-foreground.png are the approved artwork masters.
# Keep generated platform sizes derived from them; do not reconstruct the mark
# from the retired calendar paths in logo.json.
for variant in ['dark', 'tinted']:
    shutil.copyfile(brand / 'app-icon.png', brand / f'app-icon-{variant}.png')
shutil.copyfile(brand / 'app-icon.png', brand / 'logo-badge.png')
resize(brand / 'logo-badge.png', brand / 'logo-preview.png', 320)
launch = root / 'ios/Runner/Assets.xcassets/LaunchImage.imageset'
for entry in json.loads((launch / 'Contents.json').read_text())['images']:
    resize(brand / 'logo-badge.png', launch / entry['filename'], 96 * int(entry['scale'][0]))
(brand / 'logo.svg').write_text('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024"><image href="app-icon.png" width="1024" height="1024"/></svg>\n')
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
resize(brand / 'app-icon.png', brand / 'google-play-icon.png', 512)
(res / 'drawable-nodpi').mkdir(exist_ok=True)
shutil.copyfile(brand / 'logo-foreground.png', res / 'drawable-nodpi/renewlia_foreground.png')
for qualifier in ['mipmap-anydpi-v26', 'mipmap-anydpi-v33']:
    folder = res / qualifier; folder.mkdir(exist_ok=True)
    mono = '\n  <monochrome android:drawable="@drawable/renewlia_foreground"/>' if qualifier.endswith('33') else ''
    (folder / 'ic_launcher.xml').write_text(f'''<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
  <background android:drawable="@drawable/ic_launcher_background"/>
  <foreground android:drawable="@drawable/renewlia_foreground"/>{mono}
</adaptive-icon>
''')
print('Generated iOS catalogs, Android adaptive/themed icons, store PNGs and shared logo artwork.')
