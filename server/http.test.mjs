import test from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from './index.mjs';
const productId='com.mb.pm.subscriptiontracker.premium.monthly';
const proof={productId,packageName:'com.mb.pm.subscriptiontracker',source:'google_play',verificationData:'private-proof'};
async function withServer(verify,run){const server=createServer(verify);await new Promise(r=>server.listen(0,'127.0.0.1',r));try{await run(`http://127.0.0.1:${server.address().port}`);}finally{await new Promise(r=>server.close(r));}}
test('unrecognized package and product cannot reach store APIs',async()=>{
 await withServer(()=>{throw new Error('should not be called');},async url=>{
 for(const body of [{...proof,packageName:'wrong'},{...proof,productId:'other'},{...proof,source:'untrusted'}]){
 const response=await fetch(`${url}/verify`,{method:'POST',body:JSON.stringify(body)});assert.equal(response.status,400);}
 });
});
test('valid evidence returns no-store entitlement response',async()=>{
 await withServer(async body=>{assert.equal(body.verificationData,'private-proof');return {active:true,productId,expiresAt:'2026-12-01T00:00:00Z'};},async url=>{
 const response=await fetch(`${url}/verify`,{method:'POST',body:JSON.stringify(proof)});
 assert.equal(response.status,200);assert.equal(response.headers.get('cache-control'),'no-store');assert.equal((await response.json()).active,true);
 });
});
test('upstream exceptions never leak purchase evidence or credentials',async()=>{
 await withServer(async()=>{throw new Error('private-proof secret');},async url=>{
 const response=await fetch(`${url}/verify`,{method:'POST',body:JSON.stringify(proof)});
 assert.equal(response.status,503);assert.doesNotMatch(await response.text(),/private-proof|secret/);
 });
});
test('malformed or oversized JSON is rejected',async()=>{
 await withServer(async()=>({}),async url=>{
 assert.equal((await fetch(`${url}/verify`,{method:'POST',body:'bad'})).status,400);
 assert.equal((await fetch(`${url}/verify`,{method:'POST',body:'x'.repeat(300000)})).status,413);
 });
});
