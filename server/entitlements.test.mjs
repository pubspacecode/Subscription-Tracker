import test from 'node:test';
import assert from 'node:assert/strict';
import {appleEntitlement,appleLifetimeEntitlement,googleEntitlement,bundleId,lifetimeProductId} from './entitlements.mjs';
const now=Date.parse('2026-10-18T00:00:00Z');
const productId='com.mb.pm.subscriptiontracker.premium.monthly';
const future=now+86400000;
for(const state of ['SUBSCRIPTION_STATE_ACTIVE','SUBSCRIPTION_STATE_CANCELED','SUBSCRIPTION_STATE_IN_GRACE_PERIOD']) {
 test(`Google ${state} keeps paid/grace access until expiry`,()=>assert.equal(googleEntitlement({subscriptionState:state,lineItems:[{productId,expiryTime:new Date(future).toISOString()}]},productId,now).active,true));
}
for(const state of ['SUBSCRIPTION_STATE_EXPIRED','SUBSCRIPTION_STATE_ON_HOLD','SUBSCRIPTION_STATE_PAUSED','SUBSCRIPTION_STATE_PENDING']) {
 test(`Google ${state} grants no access`,()=>assert.equal(googleEntitlement({subscriptionState:state,lineItems:[{productId,expiryTime:new Date(future).toISOString()}]},productId,now).active,false));
}
test('Google cannot grant a different product',()=>assert.equal(googleEntitlement({subscriptionState:'SUBSCRIPTION_STATE_ACTIVE',lineItems:[{productId:'other',expiryTime:new Date(future).toISOString()}]},productId,now).active,false));
test('Google expiry boundary ends access',()=>assert.equal(googleEntitlement({subscriptionState:'SUBSCRIPTION_STATE_ACTIVE',lineItems:[{productId,expiryTime:new Date(now).toISOString()}]},productId,now).active,false));
test('Apple current subscription is active',()=>assert.equal(appleEntitlement({bundleId,productId,expiresDate:future},null,1,productId,now).active,true));
test('Apple refunds revoke access before expiry',()=>assert.equal(appleEntitlement({bundleId,productId,expiresDate:future,revocationDate:now-1},null,1,productId,now).active,false));
test('Apple grace period extends entitlement only until grace expiry',()=>assert.equal(appleEntitlement({bundleId,productId,expiresDate:now-1},{gracePeriodExpiresDate:future},4,productId,now).active,true));
for(const status of [2,3,5])test(`Apple status ${status} grants no access`,()=>assert.equal(appleEntitlement({bundleId,productId,expiresDate:future},null,status,productId,now).active,false));
test('Apple app identity mismatch is rejected',()=>assert.throws(()=>appleEntitlement({bundleId:'wrong',productId,expiresDate:future},null,1,productId,now)));
test('Apple lifetime non-consumable grants permanent access when not revoked',()=>{
 const result=appleLifetimeEntitlement({bundleId,productId:lifetimeProductId,transactionId:'123'});
 assert.deepEqual(result,{active:true,productId:lifetimeProductId});
});
test('Apple lifetime refunds/revocations remove access',()=>{
 const result=appleLifetimeEntitlement({bundleId,productId:lifetimeProductId,revocationDate:now});
 assert.equal(result.active,false);
});
test('Apple lifetime product or bundle mismatch is rejected',()=>{
 assert.throws(()=>appleLifetimeEntitlement({bundleId,productId:'wrong'}));
 assert.throws(()=>appleLifetimeEntitlement({bundleId:'wrong',productId:lifetimeProductId}));
});
