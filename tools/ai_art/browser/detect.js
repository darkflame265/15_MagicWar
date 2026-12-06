// Conservative detection: only completed generated images in assistant messages.
(function(root){
  function chatKey(url) {
    try { const u=new URL(url); const m=u.pathname.match(/(?:^|\/)c\/([a-z0-9-]+)\/?$/i); return u.origin==="https://chatgpt.com"&&m?m[1]:null; } catch {return null;}
  }
  function candidate(img) {
    const turn=img.closest('[data-message-author-role="assistant"]');
    if(!turn || !img.complete || img.naturalWidth<512 || img.naturalHeight<512) return null;
    const src=img.currentSrc||img.src;
    if(!src || !/^(https:|blob:|data:image\/)/i.test(src)) return null;
    const alt=(img.getAttribute("alt")||"").trim();
    const explicit=/^(?:(?:generated image|image generated|ai generated image)(?:\b|$|[:\uff1a])|(?:\uc0dd\uc131\ub41c \uc774\ubbf8\uc9c0|\uc0dd\uc131 \uc774\ubbf8\uc9c0|\uc774\ubbf8\uc9c0 \uc0dd\uc131\ub428)(?:$|[:\uff1a\s]))/i.test(alt)
      || !!img.closest('[data-testid="imagegen-image"],[data-testid="generated-image"],[data-testid="image-generation-result"]');
    if(!explicit) return null;
    if(img.closest('[aria-busy="true"],[data-state="loading"],[data-testid*="imagegen-loading"]')) return null;
    const msg=turn.getAttribute("data-message-id")||turn.closest('[data-message-id]')?.getAttribute("data-message-id")||"";
    if(!msg) return null;
    // Stable key ignores expiring URL query strings, but preserves distinct assets.
    let asset=src;
    try {const u=new URL(src); if(u.protocol==="https:") asset=u.origin+u.pathname+(u.searchParams.get("id")?"?id="+u.searchParams.get("id"):"");}catch{}
    return {src,key:msg+"|"+asset};
  }
  root.MagicWarDetect={chatKey,candidate};
  if(typeof module!=="undefined") module.exports=root.MagicWarDetect;
})(typeof globalThis!=="undefined"?globalThis:this);
