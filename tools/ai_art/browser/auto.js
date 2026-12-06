// Existing images are baselined; only newly completed candidates are submitted.
(() => {
 const {chatKey,candidate}=MagicWarDetect;
 let room=null, enabled=false, baseline=new Set(), submitted=new Set(), pending=new Map(), epoch=0;
 const scan=()=> {
   if(chatKey(location.href)!==room){void reset();return;}
   if(!enabled)return;
   for(const img of document.images){
     const c=candidate(img); if(!c||baseline.has(c.key)||submitted.has(c.key)||pending.has(c.key))continue;
     const token=epoch;
     const timer=setTimeout(async()=>{
       pending.delete(c.key);
       if(token!==epoch||!enabled||chatKey(location.href)!==room)return;
       const fresh=candidate(img);
       if(!fresh||fresh.key!==c.key||fresh.src!==c.src)return;
       submitted.add(c.key);
       try {
         const r=await chrome.runtime.sendMessage({type:"magicwar-auto",room,key:c.key,url:c.src});
         if(!r?.ok) console.warn("MagicWar auto:",r?.error||"Request rejected");
       }catch(e){console.warn("MagicWar auto:",e.message);}
     },1800);
     pending.set(c.key,timer);
   }
 };
 async function reset(){
   const token=++epoch; enabled=false;
   for(const t of pending.values())clearTimeout(t);pending.clear();
   room=chatKey(location.href);baseline=new Set();submitted=new Set();
   // Capture old URLs even if not yet loaded, using element identity for unloaded images.
   const oldImages=Array.from(document.images);
   for(const img of oldImages){const c=candidate(img);if(c)baseline.add(c.key);}
   const current=room;
   if(!current)return;
   const data=await chrome.storage.local.get("rooms");
   if(token!==epoch)return;
   enabled=!!data.rooms?.[current];
   // A page-load grace period prevents historical messages from being downloaded.
   if(enabled){
     await new Promise(r=>setTimeout(r,2000));
     if(token!==epoch)return;
     for(const img of document.images){const c=candidate(img);if(c)baseline.add(c.key);}
     for(const img of oldImages) if(!img.complete) img.addEventListener("load",()=>{if(token===epoch){const c=candidate(img);if(c)baseline.add(c.key);}},{once:true});
     scan();
   }
 }
 let scheduled=false;
 function schedule(){if(scheduled)return;scheduled=true;setTimeout(()=>{scheduled=false;scan();},250);}
 new MutationObserver(schedule).observe(document.documentElement,{subtree:true,childList:true,attributes:true,attributeFilter:["src","alt","aria-busy","data-state"]});
 document.addEventListener("load",schedule,true);
 chrome.storage.onChanged.addListener((changes,area)=>{if(area==="local"&&changes.rooms)void reset();});
 setInterval(()=>{if(chatKey(location.href)!==room)void reset();else if(enabled)schedule();},1500);
 void reset();
})();
