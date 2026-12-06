const toggle=document.getElementById("enable"),state=document.getElementById("state"),history=document.getElementById("history");
let room=null;
async function render(){
 const data=await chrome.storage.local.get(["rooms","history"]);
 toggle.checked=!!data.rooms?.[room];toggle.disabled=!room;
 state.textContent=!room?"Open an existing ChatGPT conversation first.":toggle.checked?"Enabled for this conversation.":"Disabled for this conversation.";
 history.replaceChildren();
 for(const item of (data.history||[]).slice(0,8)){
   const li=document.createElement("li");li.textContent=(item.ok?"Saved: ":"Failed: ")+item.name;history.append(li);
 }
}
(async()=>{const [tab]=await chrome.tabs.query({active:true,currentWindow:true});room=MagicWarDetect.chatKey(tab?.url||"");await render();})();
toggle.addEventListener("change",async()=>{if(!room)return;const {rooms={}}=await chrome.storage.local.get("rooms");rooms[room]=toggle.checked;await chrome.storage.local.set({rooms});await render();});
document.getElementById("clear").addEventListener("click",async()=>{await chrome.storage.local.set({history:[]});await render();});
chrome.storage.onChanged.addListener(()=>void render());
