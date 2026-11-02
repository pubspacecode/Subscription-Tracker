export const products = new Set([
 'com.mb.pm.subscriptiontracker.premium.monthly',
 'com.mb.pm.subscriptiontracker.premium.yearly',
 'com.mb.pm.subscriptiontracker.premium.lifetime',
]);
export const lifetimeProductId = 'com.mb.pm.subscriptiontracker.premium.lifetime';
export const bundleId = 'com.mb.pm.subscriptiontracker';
export function appleLifetimeEntitlement(transaction, productId=lifetimeProductId) {
 if(transaction.bundleId!==bundleId || transaction.productId!==productId) throw new Error('Product or app mismatch');
 const active = !transaction.revocationDate;
 return {active,productId,...(active ? {} : {expiresAt:new Date(0).toISOString()})};
}
export function googleEntitlement(purchase, productId, now=Date.now()) {
 const allowed = new Set(['SUBSCRIPTION_STATE_ACTIVE','SUBSCRIPTION_STATE_IN_GRACE_PERIOD','SUBSCRIPTION_STATE_CANCELED']);
 const line = purchase.lineItems?.filter(v=>v.productId===productId)
   .sort((a,b)=>Date.parse(b.expiryTime)-Date.parse(a.expiryTime))[0];
 const expiry = Date.parse(line?.expiryTime);
 return {active:allowed.has(purchase.subscriptionState) && Number.isFinite(expiry) && expiry>now,
   productId,expiresAt:Number.isFinite(expiry)?new Date(expiry).toISOString():new Date(0).toISOString()};
}
export function appleEntitlement(transaction, renewal, status, productId, now=Date.now()) {
 if(transaction.bundleId!==bundleId || transaction.productId!==productId) throw new Error('Product or app mismatch');
 let expiry=transaction.expiresDate;
 if(status===4 && renewal?.gracePeriodExpiresDate) expiry=renewal.gracePeriodExpiresDate;
 const active = !transaction.revocationDate && [1,4].includes(status) && Number.isFinite(expiry) && expiry>now;
 return {active,productId,expiresAt:Number.isFinite(expiry)?new Date(expiry).toISOString():new Date(0).toISOString()};
}
