chrome.runtime.onMessage.addListener((message, sender, reply) => {
  if (message.type === "magicwar-status") {
    const box = document.createElement("div");
    box.textContent = message.message;
    Object.assign(box.style,{position:"fixed",right:"20px",bottom:"25px",zIndex:"2147483647",maxWidth:"420px",padding:"14px",background:message.error?"#9b2525":"#176c44",color:"#fff",borderRadius:"8px",font:"14px sans-serif",overflowWrap:"anywhere",boxShadow:"0 2px 12px #0005"});
    document.body.append(box);
    setTimeout(()=>box.remove(),12000);
    return;
  }
  if (message.type !== "magicwar-image") return;
  (async () => {
    try {
      const url = new URL(message.url,location.href);
      if (!["https:","blob:","data:"].includes(url.protocol)) throw new Error("Unsupported image URL");
      // Try the already-loaded image before making a network request.
      const existing = Array.from(document.images).find(img =>
        (img.currentSrc === url.href || img.src === url.href) && img.complete && img.naturalWidth > 0);
      const canvas = document.createElement("canvas");
      if (existing) {
        try {
          canvas.width=existing.naturalWidth; canvas.height=existing.naturalHeight;
          canvas.getContext("2d").drawImage(existing,0,0);
          reply({ok:true,data:canvas.toDataURL("image/png")});
          return;
        } catch { /* Cross-origin canvas; try fetch below. */ }
      }
      const response = await fetch(url.href);
      if (!response.ok) throw new Error("Image fetch failed: "+response.status);
      const blob = await response.blob();
      if (!blob.type.startsWith("image/")) throw new Error("Not an image");
      const bitmap = await createImageBitmap(blob);
      canvas.width=bitmap.width; canvas.height=bitmap.height;
      canvas.getContext("2d").drawImage(bitmap,0,0); bitmap.close();
      reply({ok:true,data:canvas.toDataURL("image/png")});
    } catch(e) { reply({ok:false,error:String(e)}); }
  })();
  return true;
});
