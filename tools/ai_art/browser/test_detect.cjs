const assert=require("node:assert/strict");
const {chatKey,candidate}=require("./detect.js");
assert.equal(chatKey("https://chatgpt.com/c/abc-123"),"abc-123");
assert.equal(chatKey("https://chatgpt.com/g/g-abc/c/xyz"),"xyz");
assert.equal(chatKey("https://example.com/c/abc"),null);
function img({alt="Generated image",role="assistant",busy=false,width=1024,complete=true,src="https://chatgpt.com/backend-api/files?id=one&sig=2"}={}){
 const turn={getAttribute:n=>n==="data-message-id"?"m1":null};
 return {complete,naturalWidth:width,naturalHeight:1024,currentSrc:src,getAttribute:n=>n==="alt"?alt:null,closest:s=>s.includes("data-message-author-role")?(role==="assistant"?turn:null):s.includes("aria-busy")?(busy?{}:null):null};
}
assert.ok(candidate(img()));
assert.equal(candidate(img({role:"user"})),null);
assert.equal(candidate(img({alt:"Search result"})),null);
assert.equal(candidate(img({busy:true})),null);
assert.equal(candidate(img({width:200})),null);
assert.equal(candidate(img({complete:false})),null);
assert.equal(candidate(img()).key,candidate(img({src:"https://chatgpt.com/backend-api/files?id=one&sig=3"})).key);
assert.notEqual(candidate(img()).key,candidate(img({src:"https://chatgpt.com/backend-api/files?id=two"})).key);
console.log("Detection tests passed");
