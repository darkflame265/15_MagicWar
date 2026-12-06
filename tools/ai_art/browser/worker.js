const MENU = "magicwar-save";
const PREFIX = "MagicWarInbox/";
const active = new Map();
const pendingKeys = new Set();
let updates = Promise.resolve();
function serialized(fn){const next=updates.then(fn,fn);updates=next.catch(()=>{});return next;}
async function record(job,ok,name){
  await serialized(async()=>{const d=await chrome.storage.local.get(["history","savedKeys"]);const history=[{ok,name,time:Date.now()},...(d.history||[])].slice(0,100);const savedKeys=d.savedKeys||{};if(ok&&job.key){savedKeys[job.room+"|"+job.key]=Date.now();}await chrome.storage.local.set({history,savedKeys});});
  if(job.key)pendingKeys.delete(job.room+"|"+job.key);
}

chrome.runtime.onInstalled.addListener(async () => {
  await chrome.contextMenus.removeAll();
  chrome.contextMenus.create({id: MENU, title: "Save image to MagicWar inbox", contexts: ["image"], documentUrlPatterns: ["https://chatgpt.com/*"]});
});

function extension(url) {
  try {
    const match = new URL(url).pathname.match(/\.(png|jpe?g|webp|gif|avif)$/i);
    return match ? match[1].toLowerCase() : "image";
  } catch { return "image"; }
}

async function status(tabId, message, error = false) {
  await chrome.action.setBadgeText({text: error ? "ERR" : "OK", tabId}).catch(() => {});
  await chrome.action.setBadgeBackgroundColor({color: error ? "#b42318" : "#16794b", tabId}).catch(() => {});
  await chrome.tabs.sendMessage(tabId, {type:"magicwar-status", message, error}).catch(() => {});
}

async function start(job, url, ext) {
  const id = await chrome.downloads.download({
    url, filename: PREFIX + job.name + "." + ext,
    conflictAction: "uniquify", saveAs: false
  });
  active.set(id, job);
  // A tiny data URL can finish before the event listener sees it.
  const [item] = await chrome.downloads.search({id});
  if (item && item.state !== "in_progress") await finish(id, item);
}

async function fallback(job, reason) {
  if (job.fallback) {
    await record(job,false,reason);
    await status(job.tabId, "MagicWar download failed: " + reason + ". Use the official image download button.", true);
    return;
  }
  job.fallback = true;
  try {
    const result = await chrome.tabs.sendMessage(job.tabId, {type:"magicwar-image", url:job.url});
    if (!result?.ok) throw new Error(result?.error || "Image capture failed");
    await start(job, result.data, "png");
  } catch (e) {
    await record(job,false,e.message);
    await status(job.tabId, "MagicWar download failed: " + e.message + ". Use the official image download button.", true);
  }
}

async function finish(id, item) {
  const job = active.get(id);
  if (!job) return;
  active.delete(id);
  if (item.state === "complete" && item.fileSize > 0 && !/^(text\/|application\/(json|xml))/i.test(item.mime || "")) {
    await record(job,true,item.filename);
    await status(job.tabId, "MagicWar saved: " + item.filename);
  } else {
    await fallback(job, item.error || "Invalid or interrupted download");
  }
}
chrome.downloads.onChanged.addListener(async delta => {
  if (!delta.state || delta.state.current === "in_progress" || !active.has(delta.id)) return;
  const [item] = await chrome.downloads.search({id:delta.id});
  if (item) await finish(delta.id, item);
});

async function runJob(job) {
  const url=job.url;
  const tab={id:job.tabId};
  await chrome.action.setBadgeText({text:"...",tabId:tab.id}).catch(() => {});
  try {
    if (!/^(https:|data:image\/)/i.test(url)) throw new Error("Direct download unavailable for this URL");
    await start(job, url, extension(url));
  } catch (e) { await fallback(job, e.message); }
}
chrome.contextMenus.onClicked.addListener((info,tab)=> {
 if(info.menuItemId===MENU&&tab?.id)void runJob({tabId:tab.id,url:info.srcUrl||"",name:Date.now()+"-"+crypto.randomUUID().slice(0,8),fallback:false});
});
chrome.runtime.onMessage.addListener((message,sender,reply)=>{
 if(message.type!=="magicwar-auto")return;
 (async()=>{
  const url=new URL(sender.url||"https://invalid.invalid");
  const room=url.pathname.match(/(?:^|\/)c\/([a-z0-9-]+)\/?$/i)?.[1];
  if(url.origin!=="https://chatgpt.com"||!room||room!==message.room||!sender.tab?.id||typeof message.key!=="string"||message.key.length>8192)throw new Error("Invalid source");
  const d=await chrome.storage.local.get(["rooms","savedKeys"]);
  if(!d.rooms?.[room])throw new Error("Auto-save disabled");
  const key=room+"|"+message.key;
  if(d.savedKeys?.[key]||pendingKeys.has(key)){reply({ok:true,duplicate:true});return;}
  pendingKeys.add(key);
  reply({ok:true});
  await runJob({tabId:sender.tab.id,url:message.url,room,key:message.key,name:Date.now()+"-"+crypto.randomUUID().slice(0,8),fallback:false});
 })().catch(e=>{try{reply({ok:false,error:e.message});}catch{}});
 return true;
});
