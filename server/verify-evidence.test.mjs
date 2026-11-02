import test from 'node:test';
import assert from 'node:assert/strict';
import {verifyEvidence} from './index.mjs';

const productId='com.mb.pm.subscriptiontracker.premium.monthly';
const proof={productId,packageName:'com.mb.pm.subscriptiontracker',source:'app_store',verificationData:'signed-data'};

test('verifyEvidence rejects malformed and unrecognized purchase evidence',async()=>{
 const result=await verifyEvidence({...proof,productId:'unknown'},()=>{throw new Error('must not run');});
 assert.equal(result.status,400);
});

test('verifyEvidence returns validated entitlement from the store verifier',async()=>{
 const entitlement={active:true,productId,expiresAt:'2026-12-01T00:00:00Z'};
 const result=await verifyEvidence(proof,async evidence=>{
  assert.equal(evidence.verificationData,'signed-data');
  return entitlement;
 });
 assert.equal(result.status,200);
 assert.deepEqual(result.body,entitlement);
});

test('verifyEvidence redacts upstream verification errors',async()=>{
 const result=await verifyEvidence(proof,async()=>{throw new Error('signed-data secret');});
 assert.equal(result.status,503);
 assert.doesNotMatch(JSON.stringify(result.body),/signed-data|secret/);
});
