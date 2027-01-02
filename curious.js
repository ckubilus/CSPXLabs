(() => {
  const un = (s) => atob(s);
  console.log("%cCurious, huh? Good. That's how analysts think.", "font-size:16px;font-weight:bold");
  console.log("Flag one is hidden somewhere on this site.\nStart with the source code of the home page.");
  try {
    document.cookie = "flag=" + un("ZmxhZ3tyZWFkX3RoZV9jcnVtYnN9") + "; path=/; SameSite=Lax";
    localStorage.setItem("nightshift", "synt{abg_rirel_ybpx_vf_fgebat}");
  } catch (e) {}
  if (!("whoami" in window)) window.whoami = (word) => {
    const w = String(word || "").trim().toLowerCase();
    if (!w) return 'Put a word inside the quotes, like this: whoami("word")';
    const t = [...un("AR4IHQEfDQYLNhkPHhAIBxoH")].map((c, i) => String.fromCharCode(c.charCodeAt(0) ^ w.charCodeAt(i % w.length))).join("");
    return /^flag\{[a-z_]+\}$/.test(t) ? t : "That isn't the word.";
  };
})();
