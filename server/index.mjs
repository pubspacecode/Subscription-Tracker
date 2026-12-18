import http from 'node:http';
import fs from 'node:fs';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import {AppStoreServerAPIClient,Environment,SignedDataVerifier} from '@apple/app-store-server-library';
import {google} from 'googleapis';
import {products,bundleId,lifetimeProductId,appleLifetimeEntitlement,appleEntitlement,googleEntitlement} from './entitlements.mjs';

const root=path.dirname(fileURLToPath(import.meta.url));
let android;
export function googleAuthOptions(env=process.env) {
 // Hosts without a credentials file (such as Vercel) pass the service
 // account key JSON in GOOGLE_SERVICE_ACCOUNT_JSON.
 const options={scopes:['https://www.googleapis.com/auth/androidpublisher']};
 const json=env.GOOGLE_SERVICE_ACCOUNT_JSON;
 if(json) {
  const credentials=JSON.parse(json);
  if(!credentials.client_email || !credentials.private_key) throw new Error('Google service account key is incomplete');
  options.credentials={...credentials,private_key:credentials.private_key.replace(/\\n/g,'\n')};
 }
 return options;
}
function googleClient() {
 android ??= google.androidpublisher({version:'v3',auth:new google.auth.GoogleAuth(googleAuthOptions())});
 return android;
}
function appleClients(environment) {
 const appAppleId=Number(process.env.APPLE_APP_ID);
 const privateKey=process.env.APPLE_PRIVATE_KEY?.replace(/\\n/g,'\n') ??
  (process.env.APPLE_PRIVATE_KEY_PATH ? fs.readFileSync(process.env.APPLE_PRIVATE_KEY_PATH,'utf8') : null);
 if(!process.env.APPLE_KEY_ID || !process.env.APPLE_ISSUER_ID || !privateKey || !appAppleId) throw new Error('Apple credentials not configured');
 const roots=fs.readdirSync(path.join(root,'certs')).filter(n=>n.endsWith('.cer')).map(n=>fs.readFileSync(path.join(root,'certs',n)));
 const verifier=new SignedDataVerifier(roots,true,environment,bundleId,appAppleId);
 const client=new AppStoreServerAPIClient(privateKey,process.env.APPLE_KEY_ID,process.env.APPLE_ISSUER_ID,bundleId,environment);
 return {verifier,client};
}
async function verifyApple(body) {
 const environments=process.env.ALLOW_APPLE_SANDBOX==='true' ? [Environment.PRODUCTION,Environment.SANDBOX] : [Environment.PRODUCTION];
 let lastError;
 for(const environment of environments) {
  try {
   const {verifier,client}=appleClients(environment);
   // iOS 16+ uses StoreKit 2. An ID parsed from an unsigned legacy receipt
   // is not proof that the caller owns the transaction.
   if(body.verificationData.split('.').length!==3) throw new Error('Signed StoreKit 2 transaction required');
   const original=await verifier.verifyAndDecodeTransaction(body.verificationData);
   if(original.productId!==body.productId || original.bundleId!==bundleId) throw new Error('Product mismatch');
   if(body.productId===lifetimeProductId) {
    // Non-consumables don't have subscription status. Ask Apple for the
    // current signed transaction so refunds/revocations are reflected too.
    if(!original.transactionId) throw new Error('Missing transaction');
    const current=await client.getTransactionInfo(original.transactionId);
    if(typeof current.signedTransactionInfo!=='string') throw new Error('Missing signed transaction');
    const transaction=await verifier.verifyAndDecodeTransaction(current.signedTransactionInfo);
    if(transaction.transactionId!==original.transactionId) throw new Error('Transaction mismatch');
    return appleLifetimeEntitlement(transaction,body.productId);
   }
   const transactionId=original.originalTransactionId ?? original.transactionId;
   if(!transactionId) throw new Error('Missing transaction');
   const statuses=await client.getAllSubscriptionStatuses(transactionId);
   let best={active:false,productId:body.productId,expiresAt:new Date(0).toISOString()};
   for(const group of statuses.data ?? []) for(const state of group.lastTransactions ?? []) {
    const tx=await verifier.verifyAndDecodeTransaction(state.signedTransactionInfo);
    if(tx.productId!==body.productId) continue;
    const renewal=state.signedRenewalInfo?await verifier.verifyAndDecodeRenewalInfo(state.signedRenewalInfo):null;
    const entitlement=appleEntitlement(tx,renewal,state.status,body.productId);
    if(entitlement.active && Date.parse(entitlement.expiresAt)>Date.parse(best.expiresAt)) best=entitlement;
   }
   return best;
  } catch(error) { lastError=error; }
 }
 throw lastError;
}
async function verifyGoogle(body) {
 const api=googleClient();
 const {data}=await api.purchases.subscriptionsv2.get({packageName:bundleId,token:body.verificationData});
 // Test purchases are rejected in production unless explicitly enabled for testing/review.
 if(data.testPurchase && process.env.ALLOW_GOOGLE_TEST_PURCHASES!=='true') throw new Error('Test purchase not enabled');
 const entitlement=googleEntitlement(data,body.productId);
 if(entitlement.active && data.acknowledgementState==='ACKNOWLEDGEMENT_STATE_PENDING') {
  await api.purchases.subscriptions.acknowledge({packageName:bundleId,subscriptionId:body.productId,token:body.verificationData,requestBody:{}});
 }
 return entitlement;
}
const buckets=new Map();
export async function verifyEvidence(body,verify=async value=>value.source==='google_play'?verifyGoogle(value):verifyApple(value)) {
 if(!body || !products.has(body.productId) || body.packageName!==bundleId ||
    !['google_play','app_store'].includes(body.source) || typeof body.verificationData!=='string' || !body.verificationData.length) {
  return {status:400,body:{error:'Invalid purchase evidence'}};
 }
 if(body.source==='google_play' && body.productId===lifetimeProductId) {
  return {status:400,body:{error:'Product unavailable for this store'}};
 }
 try {
  const entitlement=await Promise.race([verify(body),new Promise((_,reject)=>{const timer=setTimeout(()=>reject(new Error('Timeout')),12000);timer.unref();})]);
  return {status:200,body:entitlement};
 } catch {
  return {status:503,body:{error:'Verification unavailable. Try again later.'}};
 }
}
export function createServer(verify=async body=>body.source==='google_play'?verifyGoogle(body):verifyApple(body)) {
 return http.createServer(async(req,res)=>{
  const send=(status,data)=>{res.writeHead(status,{'Content-Type':'application/json','Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});res.end(JSON.stringify(data));};
  const pages={'/privacy.html':'privacy.html','/terms.html':'terms.html','/support.html':'support.html'};
  if(req.method==='GET' && pages[req.url]) {
    res.writeHead(200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'public, max-age=300','X-Content-Type-Options':'nosniff','Content-Security-Policy':"default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'"});
    res.end(fs.readFileSync(path.join(root,'public',pages[req.url])));return;
  }
  if(req.method==='GET' && req.url==='/health') return send(200,{ok:true});
  if(req.method!=='POST' || req.url!=='/verify') return send(404,{error:'Not found'});
  // Deploy behind HTTPS ingress and a shared edge rate limiter; this is per-instance defense.
  const ip=req.socket.remoteAddress ?? 'unknown';const now=Date.now();
  if(buckets.size>10000) for(const [key,bucket] of buckets) if(bucket.until<now)buckets.delete(key);
  const bucket=buckets.get(ip);const current=!bucket || bucket.until<now?{count:0,until:now+60000}:bucket;
  if(buckets.size>=10000 && !buckets.has(ip))return send(429,{error:'Try again later'});
  buckets.set(ip,current);if(++current.count>60)return send(429,{error:'Try again later'});
  try {
   let length=0;const chunks=[];
   for await(const chunk of req){length+=chunk.length;if(length>256*1024){send(413,{error:'Request too large'});return;}chunks.push(chunk);}
   let body;try{body=JSON.parse(Buffer.concat(chunks).toString('utf8'));}catch{return send(400,{error:'Invalid JSON'});}
   const result=await verifyEvidence(body,verify);
   return send(result.status,result.body);
  } catch { return send(503,{error:'Verification unavailable. Try again later.'}); }
 });
}
if(process.argv[1]===fileURLToPath(import.meta.url)) {
 const server=createServer();server.requestTimeout=15000;server.headersTimeout=10000;
 server.listen(Number(process.env.PORT ?? 8080),'0.0.0.0');
}
