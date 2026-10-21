#!/usr/bin/env python3
"""Create a private upload key once; never overwrite an existing signing identity."""
import os, pathlib, secrets, subprocess
root = pathlib.Path(__file__).resolve().parents[1] / 'android'
properties, key = root / 'key.properties', root / 'upload-keystore.jks'
if properties.exists() or key.exists():
    raise SystemExit('Signing files already exist; preserving them.')
password = secrets.token_urlsafe(36)
env = dict(os.environ, SUBSCRIPTION_UPLOAD_PASSWORD=password)
subprocess.run(['keytool','-genkeypair','-v','-keystore',str(key),'-storetype','JKS',
    '-alias','upload','-keyalg','RSA','-keysize','3072','-validity','10000',
    '-dname','CN=Subscription Tracker Upload',
    '-storepass:env','SUBSCRIPTION_UPLOAD_PASSWORD','-keypass:env','SUBSCRIPTION_UPLOAD_PASSWORD'],
    env=env, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
properties.write_text(f'storeFile=upload-keystore.jks\nkeyAlias=upload\nstorePassword={password}\nkeyPassword={password}\n')
for item in (key,properties): item.chmod(0o600)
print('Upload key created. Back up android/upload-keystore.jks and android/key.properties securely. No credentials printed.')
