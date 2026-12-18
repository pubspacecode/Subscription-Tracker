import test from 'node:test';
import assert from 'node:assert/strict';
import {googleAuthOptions} from './index.mjs';

const scope='https://www.googleapis.com/auth/androidpublisher';

test('without a key setting, Google auth uses the default credentials', () => {
 assert.deepEqual(googleAuthOptions({}), {scopes:[scope]});
});

test('a service account key in the setting is used, with escaped newlines restored', () => {
 const key={type:'service_account',client_email:'verifier@example.iam.gserviceaccount.com',private_key:'-----BEGIN PRIVATE KEY-----\\nabc\\n-----END PRIVATE KEY-----\\n'};
 const options=googleAuthOptions({GOOGLE_SERVICE_ACCOUNT_JSON:JSON.stringify(key)});
 assert.deepEqual(options.scopes,[scope]);
 assert.equal(options.credentials.client_email,key.client_email);
 assert.equal(options.credentials.private_key,'-----BEGIN PRIVATE KEY-----\nabc\n-----END PRIVATE KEY-----\n');
});

test('an incomplete or malformed key is rejected', () => {
 assert.throws(() => googleAuthOptions({GOOGLE_SERVICE_ACCOUNT_JSON:'{"client_email":"x"}'}));
 assert.throws(() => googleAuthOptions({GOOGLE_SERVICE_ACCOUNT_JSON:'not json'}));
});
