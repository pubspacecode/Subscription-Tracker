#!/usr/bin/env python3
"""Read-only structural checks on locally built release artifacts."""
import argparse, hashlib, json, pathlib, plistlib, struct, subprocess, zipfile
root = pathlib.Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--ios-app', type=pathlib.Path, help='Exact Runner.app from the archive being submitted')
args = parser.parse_args()
aab = root / 'build/app/outputs/bundle/release/app-release.aab'
app = args.ios_app or root / 'build/ios/iphoneos/Runner.app'
manifest = root / 'build/app/intermediates/merged_manifests/release/processReleaseManifest/AndroidManifest.xml'
text = manifest.read_text()
assert 'android:targetSdkVersion="36"' in text, 'Target API is not 36'
restricted = ['USE_EXACT_ALARM','SCHEDULE_EXACT_ALARM','READ_MEDIA_IMAGES','READ_MEDIA_VIDEO','READ_EXTERNAL_STORAGE','WRITE_EXTERNAL_STORAGE']
assert all(name not in text for name in restricted), 'Unexpected sensitive permission'
assert 'com.android.vending.BILLING' in text and 'android:value="8.0.0"' in text
libraries = []
with zipfile.ZipFile(aab) as archive:
    proto = archive.read('base/manifest/AndroidManifest.xml')
    assert all(name.encode() not in proto for name in restricted), 'Packaged permission differs from expected manifest'
    for name in archive.namelist():
        if not name.startswith(('base/lib/arm64-v8a/','base/lib/x86_64/')) or not name.endswith('.so'):
            continue
        data = archive.read(name)
        assert data[:5] == b'\x7fELF\x02', name
        endian = '<' if data[5] == 1 else '>'
        offset = struct.unpack_from(endian+'Q',data,32)[0]
        size,count = struct.unpack_from(endian+'HH',data,54)
        for index in range(count):
            cursor=offset+size*index
            if struct.unpack_from(endian+'I',data,cursor)[0] != 1:
                continue
            file_offset,vaddr = struct.unpack_from(endian+'QQ',data,cursor+8)
            alignment=struct.unpack_from(endian+'Q',data,cursor+48)[0]
            assert alignment >= 16384 and file_offset % 16384 == vaddr % 16384, f'16 KB ELF mismatch: {name}'
        libraries.append(name)
    assert libraries, 'No 64-bit libraries checked'
    assert any('libflutter.so.sym' in name for name in archive.namelist()), 'Flutter symbol metadata missing'
subprocess.run(['jarsigner','-verify',str(aab)],check=True,stdout=subprocess.DEVNULL)
info=plistlib.loads((app/'Info.plist').read_bytes())
assert info['MinimumOSVersion']=='16.0', info.get('MinimumOSVersion')
assert info['CFBundleIdentifier']=='com.mb.pm.subscriptiontracker'
assert 'UIApplicationSceneManifest' in info
assert (app/'PrivacyInfo.xcprivacy').exists(), 'App privacy manifest missing'
signature = subprocess.run(['codesign','--verify','--deep','--strict',str(app)],capture_output=True)
result={'android':{'path':str(aab.relative_to(root)),'bytes':aab.stat().st_size,
 'sha256':hashlib.file_digest(aab.open('rb'),'sha256').hexdigest(),'targetApi':36,'billing':'8.0.0','signature':'verified','elf16kLibraries':libraries},
 'ios':{'path':str(app),'minimumOS':info['MinimumOSVersion'],'version':info['CFBundleShortVersionString'],'build':info['CFBundleVersion'],'signatureVerified':signature.returncode == 0},
 'configuration':'Structural checks only. Independently confirm the live verification URL, distribution provisioning and real store transactions before submission.'}
(root/'build/release-verification.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(result,indent=2))
