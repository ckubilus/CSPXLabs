(() => {
  const here = location.pathname.split("/").pop().replace(/\.html$/, "");
  const load = (k) => JSON.parse(localStorage.getItem(k) || "{}");
  const cert = (k) => () => !!load(k).cert;
  const cap = (k, f) => () => Object.entries(load(k)[f] || {}).some(([id, v]) => v && id.startsWith("cap-"));
  const map = () => OBJS.every((o) => status(o) >= 3);
  const units = () => UNITS.every(unitDone);
  const exam = () => S.exams.some((x) => x.right / x.total >= 0.7);
  const parts = (...more) => () => PATHS.map((p) => p.id).concat(more).every((k) => done(k));
  const four = parts("read", "fix", "client", "pro");
  const room = () => !!S.done;
  const rules = {
    "socket-safe": cert("socketsafe.v1"), "memory-lane": cert("memorylane.v1"), "power-up": cert("powerup.v1"),
    "pin-point": cert("pinpoint.v1"), "keep-it-cool": cert("keepcool.v1"), "drive-time": cert("drivetime.v1"),
    "card-slot": cert("cardslot.v1"), "build-planner": cert("buildplanner.v1"), "dead-pc-detective": cert("deadpc.v1"),
    "chain-link": cert("chainlink.v1"), "count-clear": cert("countclear.v1"), "rights-check": cert("rightscheck.v1"), "scene-secure": cert("scenesecure.v1"),
    "cad-quest": units, "cam-quest": units, "router-quest": units,
    "c-quest": cap("cquest.v1", "proj"), "rust-quest": cap("rustquest.v1", "proj"), "lua-quest": cap("luaquest.v1", "proj"),
    "mill-quest": cap("millquest.v1", "ch"), "turn-quest": cap("turnquest.v1", "ch"),
    "secplus": exam, "techplus": exam, "secplus-practice-lab": exam,
    "mail-launch": four, "cert-launch": four, "identity-launch": four, "query-detective": four,
    "site-launch": parts("fix", "aib", "ai", "client", "pro"),
    "log-detective": () => S.fin >= 0.7,
    "cyber-range-linux": room, "cyber-range-dispatch": room, "cyber-range-beacon": room, "cyber-range-nightshift": room,
    "cspx-range": () => allTaskIds.every((id) => solved[id]),
    "hot-seat": () => D.run.over,
    "wide-open": () => Object.keys(D.g).length >= NEED && ideas() >= 3 && (D.det.why || "").trim().length >= 15,
    "interview-coach": () => Q.filter((x) => saved[x.id] && saved[x.id].level !== "work").length >= Q.length * 0.7,
    "techplus-vocabulario": () => masteredIn(ALL) === ALL.length,
    "secplus-gap-finder": () => !document.getElementById("results").hidden
  };
  const rule = rules[here] || (/gap-?finder|-study|^workkeys/.test(here) ? map : null);
  const tell = () => {
    console.log("%cCurious, huh? Good. That's how analysts think.", "font-size:16px;font-weight:bold");
    console.log("Flag one is hidden in this page's source code.");
  };
  const check = () => {
    try {
      const f = load("cspx.finished");
      if (!f[here]) {
        if (!rule()) return false;
        f[here] = 1;
        localStorage.setItem("cspx.finished", JSON.stringify(f));
      }
      tell();
      return true;
    } catch (e) { return false; }
  };
  if (rule && !check()) { const t = setInterval(() => { if (check()) clearInterval(t); }, 3000); }
})();
