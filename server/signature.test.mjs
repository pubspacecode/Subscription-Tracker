import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {Environment,SignedDataVerifier} from '@apple/app-store-server-library';
const roots=fs.readdirSync(new URL('./certs',import.meta.url)).map(n=>fs.readFileSync(new URL(`./certs/${n}`,import.meta.url)));
test('official Apple verifier rejects malformed or forged signed transactions',async()=>{
 const verifier=new SignedDataVerifier(roots,false,Environment.SANDBOX,'com.mb.pm.subscriptiontracker');
 for(const value of ['not-a-jws','eyJhbGciOiJFUzI1NiJ9.eyJleHBpcmVzRGF0ZSI6OTk5OTk5OTk5OTk5OX0.fake']) {
 await assert.rejects(verifier.verifyAndDecodeTransaction(value));
 }
});
