(function () {
  "use strict";

  const BRANCH_FILL = {
    root: "#e7dcc8",
    paternal: "#d5e0ea",
    maternal: "#ead6d9",
  };
  const BRANCH_STROKE = {
    root: "#b7a484",
    paternal: "#8aa0b5",
    maternal: "#c09aa0",
  };

  const state = {
    data: null,
    peopleById: Object.create(null),
    artifactsById: Object.create(null),
    placesById: Object.create(null),
    view: "tree",
    treeMode: "fan",
    depth: 3,
    zoom: 1,
    panX: 0,
    panY: 0,
    dragging: false,
    dragStart: null,
    artifactMode: "gallery",
    timelineMode: "stories",
    selectedPersonId: null,
    drawerTab: "story",
    selectedPlaceId: null,
    viewerIndex: 0,
    viewerZoom: 1,
    viewerInfoOpen: true,
    map: null,
    mapLayer: null,
    mapFailed: false,
    placeYear: "",
  };

  const els = {};

  function $(id) {
    return document.getElementById(id);
  }

  function cacheEls() {
    [
      "lock-screen", "lock-form", "passphrase", "toggle-pass", "lock-error", "unlock-btn",
      "app-shell", "archive-title", "search-btn", "lock-btn", "overlay",
      "person-drawer", "drawer-avatar", "drawer-name", "drawer-maiden", "drawer-meta",
      "drawer-close", "drawer-tabs", "drawer-body",
      "location-panel", "place-name", "place-meta", "place-close", "place-body",
      "search-modal", "search-input", "search-results",
      "doc-viewer", "viewer-title", "viewer-content", "viewer-info", "viewer-source",
      "fan-svg", "tree-stage", "fan-panel", "relatives-panel", "relatives-grid",
      "artifact-gallery", "artifact-index", "artifact-index-body",
      "artifact-search", "artifact-type", "artifact-year", "artifact-person",
      "timeline-list", "places-map", "places-fallback", "map-wrap",
      "summary-toc", "summary-book", "reading-bar",
      "tree-controls", "place-controls", "summary-controls",
      "depth-select", "zoom-label", "place-year",
      "viewer-close", "viewer-prev", "viewer-next", "viewer-info-toggle",
      "viewer-zoom-in", "viewer-zoom-out", "viewer-zoom-reset", "search-close",
    ].forEach((id) => {
      els[id] = $(id);
    });
  }

  function esc(value) {
    return String(value == null ? "" : value)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  function safeUrl(url) {
    if (typeof url !== "string") return "";
    const trimmed = url.trim();
    if (/^https?:\/\//i.test(trimmed)) return trimmed;
    return "";
  }

  function asArray(value) {
    return Array.isArray(value) ? value : [];
  }

  function yearOf(value) {
    if (value == null || value === "") return null;
    const n = Number(value);
    return Number.isFinite(n) ? n : null;
  }

  function formatDate(part) {
    if (!part) return "";
    if (part.date) return String(part.date);
    if (part.year != null && part.year !== "") return String(part.year);
    return "";
  }

  function lifespan(person) {
    if (!person) return "";
    const birth = formatDate(person.birth);
    const death = formatDate(person.death);
    if (person.living) {
      return birth ? birth + " – Living" : "Living";
    }
    if (birth && death) return birth + " – " + death;
    if (birth) return birth + " –";
    if (death) return "– " + death;
    return "Dates unknown";
  }

  function initials(name) {
    const parts = String(name || "")
      .trim()
      .split(/\s+/)
      .filter(Boolean);
    if (!parts.length) return "?";
    if (parts.length === 1) return parts[0].slice(0, 2).toUpperCase();
    return (parts[0][0] + parts[parts.length - 1][0]).toUpperCase();
  }

  function personName(person) {
    return person && person.name ? person.name : "Unknown person";
  }

  function getPerson(id) {
    return id ? state.peopleById[id] || null : null;
  }

  function getArtifact(id) {
    return id ? state.artifactsById[id] || null : null;
  }

  function branchOf(person) {
    const b = person && person.branch;
    if (b === "paternal" || b === "maternal" || b === "root") return b;
    return "root";
  }

  function indexData(data) {
    state.peopleById = Object.create(null);
    state.artifactsById = Object.create(null);
    state.placesById = Object.create(null);
    asArray(data.people).forEach((p) => {
      if (p && p.id) state.peopleById[p.id] = p;
    });
    asArray(data.artifacts).forEach((a) => {
      if (a && a.id) state.artifactsById[a.id] = a;
    });
    asArray(data.places).forEach((p) => {
      if (p && p.id) state.placesById[p.id] = p;
    });
  }

  function childrenOf(personId) {
    return asArray(state.data && state.data.people).filter((p) =>
      asArray(p.parentIds).includes(personId)
    );
  }

  function siblingsOf(person) {
    if (!person) return [];
    const parents = asArray(person.parentIds);
    if (!parents.length) return [];
    return asArray(state.data.people).filter((other) => {
      if (!other || other.id === person.id) return false;
      return asArray(other.parentIds).some((id) => parents.includes(id));
    });
  }

  function parentsOf(person) {
    return asArray(person && person.parentIds).map(getPerson).filter(Boolean);
  }

  function spousesOf(person) {
    return asArray(person && person.spouseIds).map(getPerson).filter(Boolean);
  }

  function genderWord(person, male, female, neutral) {
    const g = String((person && person.gender) || "").toLowerCase();
    if (g === "male" || g === "m") return male;
    if (g === "female" || g === "f") return female;
    return neutral;
  }

  function ancestorRole(generation, person, side) {
    const sideLabel = side === "paternal" ? "Paternal " : side === "maternal" ? "Maternal " : "";
    if (generation === 1) return genderWord(person, "Father", "Mother", "Parent");
    if (generation === 2) return sideLabel + genderWord(person, "Grandfather", "Grandmother", "Grandparent");
    if (generation === 3) return sideLabel + genderWord(person, "Great-grandfather", "Great-grandmother", "Great-grandparent");
    if (generation > 3) return sideLabel + "Ancestor";
    return "Relative";
  }

  function relationshipToRoot(person) {
    const data = state.data;
    if (!data || !person) return "Relative";
    const root = getPerson(data.meta && data.meta.rootPersonId);
    if (!root) return "Relative";
    if (person.id === root.id) return "Root person";

    const ancestorInfo = Object.create(null);
    function walk(id, gen, side) {
      const current = getPerson(id);
      if (!current || gen > 8) return;
      asArray(current.parentIds).forEach((pid, idx) => {
        const parent = getPerson(pid);
        if (!parent) return;
        let nextSide = side;
        if (gen === 0) {
          nextSide = parent.branch === "maternal" || parent.branch === "paternal"
            ? parent.branch
            : idx === 0
              ? "paternal"
              : "maternal";
        }
        if (!ancestorInfo[pid] || ancestorInfo[pid].gen > gen + 1) {
          ancestorInfo[pid] = { gen: gen + 1, side: nextSide };
        }
        walk(pid, gen + 1, nextSide);
      });
    }
    walk(root.id, 0, "root");

    if (ancestorInfo[person.id]) {
      const info = ancestorInfo[person.id];
      return ancestorRole(info.gen, person, info.side);
    }

    const rootParents = asArray(root.parentIds);
    if (asArray(person.parentIds).some((id) => rootParents.includes(id))) {
      return genderWord(person, "Brother", "Sister", "Sibling");
    }

    const parentIds = Object.keys(ancestorInfo).filter((id) => ancestorInfo[id].gen === 1);
    for (let i = 0; i < parentIds.length; i += 1) {
      const parent = getPerson(parentIds[i]);
      if (parent && asArray(person.parentIds).some((id) => asArray(parent.parentIds).includes(id))) {
        const side = ancestorInfo[parent.id] && ancestorInfo[parent.id].side;
        const prefix = side === "maternal" ? "Maternal " : side === "paternal" ? "Paternal " : "";
        return prefix + genderWord(person, "Uncle", "Aunt", "Parent's sibling");
      }
    }

    const parentSiblingIds = asArray(data.people)
      .filter((candidate) => {
        return parentIds.some((pid) => {
          const parent = getPerson(pid);
          if (!parent || candidate.id === pid) return false;
          return asArray(candidate.parentIds).some((id) => asArray(parent.parentIds).includes(id));
        });
      })
      .map((p) => p.id);

    if (asArray(person.parentIds).some((id) => parentSiblingIds.includes(id))) {
      return "Cousin";
    }

    if (asArray(root.spouseIds).includes(person.id) || asArray(person.spouseIds).includes(root.id)) {
      return genderWord(person, "Husband", "Wife", "Spouse");
    }

    if (person.generation === 0) return "Relative of the root generation";
    if (person.generation === 1) return "Relative of the parents' generation";
    if (person.generation === 2) return "Relative of the grandparents' generation";
    return "Relative";
  }

  function ahnentafelSlots(root, maxGen) {
    const slots = [{ gen: 0, index: 0, person: root, branch: "root" }];
    function fill(person, gen, index, branch) {
      if (gen > maxGen) return;
      const parents = parentsOf(person);
      const ordered = [null, null];
      parents.forEach((parent) => {
        if (parent.branch === "paternal" || (parent.gender && String(parent.gender).toLowerCase().startsWith("m"))) {
          if (!ordered[0]) ordered[0] = parent;
          else if (!ordered[1]) ordered[1] = parent;
        } else if (parent.branch === "maternal" || (parent.gender && String(parent.gender).toLowerCase().startsWith("f"))) {
          if (!ordered[1]) ordered[1] = parent;
          else if (!ordered[0]) ordered[0] = parent;
        } else if (!ordered[0]) ordered[0] = parent;
        else if (!ordered[1]) ordered[1] = parent;
      });
      for (let i = 0; i < 2; i += 1) {
        const childIndex = index * 2 + i;
        const childBranch = gen === 0 ? (i === 0 ? "paternal" : "maternal") : branch;
        const child = ordered[i];
        slots.push({
          gen: gen + 1,
          index: childIndex,
          person: child,
          branch: child ? branchOf(child) : childBranch,
        });
        if (child) fill(child, gen + 1, childIndex, childBranch);
      }
    }
    if (root) fill(root, 0, 0, "root");

    const byKey = Object.create(null);
    slots.forEach((slot) => {
      byKey[slot.gen + ":" + slot.index] = slot;
    });
    const complete = [];
    for (let gen = 0; gen <= maxGen; gen += 1) {
      const count = Math.pow(2, gen);
      for (let index = 0; index < count; index += 1) {
        complete.push(
          byKey[gen + ":" + index] || {
            gen,
            index,
            person: null,
            branch: gen === 0 ? "root" : index < count / 2 ? "paternal" : "maternal",
          }
        );
      }
    }
    return complete;
  }

  function polar(radius, angleDeg) {
    const a = ((angleDeg - 90) * Math.PI) / 180;
    return [radius * Math.cos(a), radius * Math.sin(a)];
  }

  function donutSlice(r0, r1, a0, a1) {
    const large = a1 - a0 > 180 ? 1 : 0;
    const p0 = polar(r1, a0);
    const p1 = polar(r1, a1);
    const p2 = polar(r0, a1);
    const p3 = polar(r0, a0);
    return [
      "M", p0[0], p0[1],
      "A", r1, r1, 0, large, 1, p1[0], p1[1],
      "L", p2[0], p2[1],
      "A", r0, r0, 0, large, 0, p3[0], p3[1],
      "Z",
    ].join(" ");
  }

  function shortName(person) {
    if (!person) return "Unknown";
    const parts = String(person.name || "").trim().split(/\s+/);
    if (parts.length <= 2) return person.name;
    return parts[0] + " " + parts[parts.length - 1];
  }

  function applyFanTransform() {
    const svg = els["fan-svg"];
    if (!svg) return;
    svg.style.transform = "translate(" + state.panX + "px," + state.panY + "px) scale(" + state.zoom + ")";
    svg.style.transformOrigin = "center center";
    els["zoom-label"].textContent = Math.round(state.zoom * 100) + "%";
  }

  function renderFanChart() {
    const svg = els["fan-svg"];
    const data = state.data;
    if (!svg || !data) return;
    const root = getPerson(data.meta && data.meta.rootPersonId) || asArray(data.people)[0];
    const maxGen = Math.max(1, Math.min(3, Number(state.depth) || 3));
    const slots = ahnentafelSlots(root, maxGen);
    const rings = [
      { r0: 0, r1: 78 },
      { r0: 86, r1: 168 },
      { r0: 176, r1: 258 },
      { r0: 266, r1: 338 },
    ];
    const parts = [];
    slots.forEach((slot) => {
      if (slot.gen > maxGen) return;
      const ring = rings[slot.gen] || rings[rings.length - 1];
      const count = Math.pow(2, slot.gen);
      const sweep = 360 / count;
      const start = slot.gen === 0 ? 0 : 180 + slot.index * sweep;
      const end = slot.gen === 0 ? 360 : start + sweep;
      const fill = BRANCH_FILL[slot.branch] || BRANCH_FILL.root;
      const stroke = BRANCH_STROKE[slot.branch] || BRANCH_STROKE.root;
      const person = slot.person;
      const click = person ? ' data-person-id="' + esc(person.id) + '"' : "";
      if (slot.gen === 0) {
        parts.push(
          '<g class="fan-wedge"' + click + ">" +
            '<circle cx="0" cy="0" r="' + ring.r1 + '" fill="' + fill + '" stroke="' + stroke + '" stroke-width="1.5"></circle>' +
            '<text class="fan-label" text-anchor="middle" y="-6">' + esc(person ? shortName(person) : "Unknown") + "</text>" +
            '<text class="fan-sub" text-anchor="middle" y="12">' + esc(person ? lifespan(person) : "") + "</text>" +
          "</g>"
        );
        return;
      }
      const mid = (start + end) / 2;
      const labelR = (ring.r0 + ring.r1) / 2;
      const pos = polar(labelR, mid);
      parts.push(
        '<g class="fan-wedge"' + click + ">" +
          '<path d="' + donutSlice(ring.r0, ring.r1, start, end) + '" fill="' + fill + '" stroke="' + stroke + '" stroke-width="1.2"></path>' +
          '<text class="fan-label" text-anchor="middle" dominant-baseline="middle" x="' + pos[0] + '" y="' + pos[1] + '">' +
            esc(person ? shortName(person) : "Unknown") +
          "</text>" +
        "</g>"
      );
    });
    svg.innerHTML = parts.join("");
    applyFanTransform();
  }

  function renderRelatives() {
    const people = asArray(state.data && state.data.people).slice().sort((a, b) => {
      const ga = a.generation == null ? 99 : a.generation;
      const gb = b.generation == null ? 99 : b.generation;
      if (ga !== gb) return ga - gb;
      return personName(a).localeCompare(personName(b));
    });
    els["relatives-grid"].innerHTML = people
      .map((person) => {
        const branch = branchOf(person);
        return (
          '<button type="button" class="person-card" data-person-id="' + esc(person.id) + '">' +
            '<div class="card-top">' +
              '<div class="avatar ' + esc(branch) + '">' + esc(initials(person.name)) + "</div>" +
              "<div>" +
                "<h3>" + esc(personName(person)) + "</h3>" +
                '<div class="meta-line">' + esc(relationshipToRoot(person)) + " · " + esc(lifespan(person)) + "</div>" +
              "</div>" +
            "</div>" +
          "</button>"
        );
      })
      .join("");
  }

  function artifactPreview(artifact) {
    const image = safeUrl(artifact && artifact.imageUrl);
    if (image) {
      return '<div class="thumb"><img src="' + esc(image) + '" alt="" loading="lazy"></div>';
    }
    const excerpt = artifact && artifact.excerpt ? artifact.excerpt : "Archival record";
    return '<div class="thumb"><div class="paper-preview">' + esc(excerpt).slice(0, 220) + "</div></div>";
  }

  function renderArtifacts() {
    const artifacts = asArray(state.data && state.data.artifacts);
    els["artifact-gallery"].innerHTML = artifacts
      .map((artifact, idx) => {
        return (
          '<button type="button" class="artifact-card" data-artifact-index="' + idx + '">' +
            artifactPreview(artifact) +
            '<div class="body">' +
              "<h3>" + esc(artifact.title || "Untitled artifact") + "</h3>" +
              '<div class="meta-line">' + esc(artifact.type || "Record") + (artifact.year != null ? " · " + esc(artifact.year) : "") + "</div>" +
            "</div>" +
          "</button>"
        );
      })
      .join("");

    const types = Array.from(new Set(artifacts.map((a) => a.type).filter(Boolean))).sort();
    const years = Array.from(new Set(artifacts.map((a) => a.year).filter((y) => y != null))).sort((a, b) => a - b);
    const people = asArray(state.data.people).slice().sort((a, b) => personName(a).localeCompare(personName(b)));
    els["artifact-type"].innerHTML = '<option value="">All types</option>' + types.map((t) => '<option value="' + esc(t) + '">' + esc(t) + "</option>").join("");
    els["artifact-year"].innerHTML = '<option value="">All years</option>' + years.map((y) => '<option value="' + esc(y) + '">' + esc(y) + "</option>").join("");
    els["artifact-person"].innerHTML = '<option value="">All people</option>' + people.map((p) => '<option value="' + esc(p.id) + '">' + esc(personName(p)) + "</option>").join("");
    renderArtifactIndex();
  }

  function renderArtifactIndex() {
    const q = (els["artifact-search"].value || "").trim().toLowerCase();
    const type = els["artifact-type"].value;
    const year = els["artifact-year"].value;
    const personId = els["artifact-person"].value;
    const artifacts = asArray(state.data && state.data.artifacts);
    const rows = artifacts
      .map((artifact, idx) => ({ artifact, idx }))
      .filter(({ artifact }) => {
        if (type && artifact.type !== type) return false;
        if (year && String(artifact.year) !== String(year)) return false;
        if (personId && !asArray(artifact.personIds).includes(personId)) return false;
        if (!q) return true;
        const hay = [artifact.title, artifact.type, artifact.sourceName, artifact.excerpt, artifact.contextNotes]
          .join(" ")
          .toLowerCase();
        return hay.includes(q);
      });
    els["artifact-index-body"].innerHTML = rows
      .map(({ artifact, idx }) => {
        const names = asArray(artifact.personIds)
          .map(getPerson)
          .filter(Boolean)
          .map(personName)
          .join(", ");
        return (
          '<tr data-artifact-index="' + idx + '">' +
            "<td>" + esc(artifact.title || "Untitled artifact") + "</td>" +
            "<td>" + esc(artifact.type || "—") + "</td>" +
            "<td>" + esc(artifact.year != null ? artifact.year : "—") + "</td>" +
            "<td>" + esc(names || "—") + "</td>" +
          "</tr>"
        );
      })
      .join("");
  }

  function personChips(ids) {
    return asArray(ids)
      .map(getPerson)
      .filter(Boolean)
      .map((p) => '<button type="button" class="chip" data-person-id="' + esc(p.id) + '">' + esc(personName(p)) + "</button>")
      .join("");
  }

  function artifactChips(ids) {
    return asArray(ids)
      .map(getArtifact)
      .filter(Boolean)
      .map((a) => '<button type="button" class="chip artifact" data-artifact-id="' + esc(a.id) + '">' + esc(a.title || a.id) + "</button>")
      .join("");
  }

  function renderTimeline() {
    const list = els["timeline-list"];
    if (state.timelineMode === "stories") {
      const items = asArray(state.data && state.data.timeline).slice().sort((a, b) => (yearOf(a.year) || 0) - (yearOf(b.year) || 0));
      list.innerHTML = items
        .map((item) => {
          return (
            '<div class="timeline-row">' +
              '<div class="timeline-year">' + esc(item.year != null ? item.year : "—") + "</div>" +
              '<article class="story-card">' +
                "<h3>" + esc(item.headline || "Untitled story") + "</h3>" +
                "<p>" + esc(item.narrative || "") + "</p>" +
                '<div class="chip-row">' + personChips(item.personIds) + artifactChips(item.artifactIds) + "</div>" +
              "</article>" +
            "</div>"
          );
        })
        .join("");
      return;
    }

    const events = [];
    asArray(state.data && state.data.people).forEach((person) => {
      asArray(person.lifeEvents).forEach((event) => {
        events.push({ person, event });
      });
    });
    events.sort((a, b) => {
      const ya = yearOf(a.event && a.event.year);
      const yb = yearOf(b.event && b.event.year);
      if (ya == null && yb == null) return 0;
      if (ya == null) return 1;
      if (yb == null) return -1;
      return ya - yb;
    });
    list.innerHTML = events
      .map(({ person, event }) => {
        const artifact = event && event.artifactId ? getArtifact(event.artifactId) : null;
        return (
          '<div class="timeline-row">' +
            '<div class="timeline-year">' + esc(event && event.year != null ? event.year : "—") + "</div>" +
            '<article class="story-card">' +
              "<h3>" + esc((event && event.label) || (event && event.type) || "Life event") + "</h3>" +
              "<p>" + esc(personName(person)) + (event && event.place ? " · " + esc(event.place) : "") + "</p>" +
              '<div class="chip-row">' +
                '<button type="button" class="chip" data-person-id="' + esc(person.id) + '">' + esc(personName(person)) + "</button>" +
                (artifact ? '<button type="button" class="chip artifact" data-artifact-id="' + esc(artifact.id) + '">' + esc(artifact.title || artifact.id) + "</button>" : "") +
              "</div>" +
            "</article>" +
          "</div>"
        );
      })
      .join("");
  }

  function placeYears(place) {
    const years = [];
    const range = String((place && place.dateRange) || "");
    const matches = range.match(/\d{3,4}/g) || [];
    matches.forEach((m) => years.push(Number(m)));
    asArray(place && place.personIds).forEach((id) => {
      const person = getPerson(id);
      asArray(person && person.lifeEvents).forEach((event) => {
        if (event && event.year != null) years.push(Number(event.year));
      });
    });
    return years.filter((y) => Number.isFinite(y));
  }

  function visiblePlaces() {
    const places = asArray(state.data && state.data.places);
    const year = yearOf(state.placeYear);
    if (year == null) return places;
    return places.filter((place) => {
      const years = placeYears(place);
      if (!years.length) return true;
      const min = Math.min.apply(null, years);
      const max = Math.max.apply(null, years);
      return year >= min && year <= max;
    });
  }

  function renderPlaceFallback(message) {
    const box = els["places-fallback"];
    const mapEl = els["places-map"];
    mapEl.hidden = true;
    box.hidden = false;
    const places = visiblePlaces();
    box.innerHTML =
      '<p class="muted">' + esc(message || "Map tiles could not be loaded. Showing the location list instead.") + "</p>" +
      places
        .map((place) => {
          return (
            '<button type="button" class="place-fallback-card" data-place-id="' + esc(place.id) + '">' +
              "<strong>" + esc(place.name || "Unknown place") + "</strong>" +
              '<div class="meta-line">' + esc([place.region, place.country].filter(Boolean).join(", ")) +
              (place.dateRange ? " · " + esc(place.dateRange) : "") +
              " · " + asArray(place.personIds).length + " people</div>" +
            "</button>"
          );
        })
        .join("");
  }

  async function chooseBasemap() {
    try {
      const probe = await fetch("https://a.basemaps.cartocdn.com/light_all/2/1/1.png", { cache: "no-store" });
      if (probe.ok) {
        const buf = await probe.arrayBuffer();
        if (buf.byteLength > 3500) {
          state.mapTileUrl = "https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png";
          state.mapAttribution = "&copy; OpenStreetMap &copy; CARTO";
          state.mapSubdomains = "abcd";
          return;
        }
      }
    } catch (err) {
      /* Fall through to OpenStreetMap when Positron tiles are unavailable. */
    }
    state.mapTileUrl = "https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png";
    state.mapAttribution = "&copy; OpenStreetMap";
    state.mapSubdomains = "abc";
    els["map-wrap"].classList.add("osm-fallback");
  }

  function ensureMap() {
    if (state.mapFailed) {
      renderPlaceFallback();
      return;
    }
    if (typeof L === "undefined") {
      state.mapFailed = true;
      renderPlaceFallback("The map library could not be loaded. Showing the location list instead.");
      return;
    }
    if (!state.mapTileUrl) {
      chooseBasemap().then(function () {
        ensureMap();
      });
      return;
    }
    els["places-map"].hidden = false;
    els["places-fallback"].hidden = true;
    if (!state.map) {
      try {
        state.map = L.map(els["places-map"], { scrollWheelZoom: true, attributionControl: true });
        const tiles = L.tileLayer(state.mapTileUrl, {
          attribution: state.mapAttribution,
          subdomains: state.mapSubdomains,
          maxZoom: 18,
        });
        let tileErrors = 0;
        tiles.on("tileerror", function () {
          tileErrors += 1;
          if (tileErrors > 6) {
            state.mapFailed = true;
            if (state.map) {
              state.map.remove();
              state.map = null;
            }
            renderPlaceFallback();
          }
        });
        tiles.addTo(state.map);
        state.mapLayer = L.layerGroup().addTo(state.map);
      } catch (err) {
        state.mapFailed = true;
        renderPlaceFallback();
        return;
      }
    }
    renderMapMarkers();
    setTimeout(function () {
      if (state.map) state.map.invalidateSize();
    }, 50);
  }

  function renderMapMarkers() {
    if (!state.map || !state.mapLayer) return;
    state.mapLayer.clearLayers();
    const places = visiblePlaces();
    const bounds = [];
    places.forEach((place) => {
      const lat = Number(place.lat);
      const lon = Number(place.lon);
      if (!Number.isFinite(lat) || !Number.isFinite(lon)) return;
      const count = asArray(place.personIds).length;
      const marker = L.circleMarker([lat, lon], {
        radius: Math.max(8, Math.min(16, 7 + count)),
        color: "#faf8f4",
        weight: 2,
        fillColor: "#1a1918",
        fillOpacity: 0.92,
      });
      marker.bindTooltip(
        (place.name || "Place") + " · " + count + " people",
        { direction: "top" }
      );
      marker.on("click", function () {
        openPlace(place.id);
      });
      marker.addTo(state.mapLayer);
      bounds.push([lat, lon]);
    });
    if (bounds.length) {
      state.map.fitBounds(bounds, { padding: [28, 28], maxZoom: 8 });
    } else {
      state.map.setView([20, 0], 2);
    }
  }

  function fillPlaceYearFilter() {
    const years = new Set();
    asArray(state.data && state.data.places).forEach((place) => {
      placeYears(place).forEach((y) => years.add(y));
    });
    const sorted = Array.from(years).sort((a, b) => a - b);
    els["place-year"].innerHTML =
      '<option value="">All years</option>' +
      sorted.map((y) => '<option value="' + y + '">' + y + "</option>").join("");
  }

  function parseCitations(text, counter) {
    const source = String(text || "");
    const parts = source.split(/(\[art-[^\]]+\])/g);
    return parts
      .map((part) => {
        const match = part.match(/^\[(art-[^\]]+)\]$/);
        if (!match) return esc(part).replace(/\n/g, "<br>");
        counter.n += 1;
        const artifact = getArtifact(match[1]);
        const label = artifact ? artifact.title || match[1] : match[1];
        return (
          '<button type="button" class="cite" data-artifact-id="' +
          esc(match[1]) +
          '" title="' +
          esc(label) +
          '"><sup>' +
          counter.n +
          "</sup></button>"
        );
      })
      .join("");
  }

  function renderSummary() {
    const data = state.data;
    const meta = (data && data.meta) || {};
    const chapters = asArray(data && data.summaryChapters).slice().sort((a, b) => (a.number || 0) - (b.number || 0));
    els["summary-toc"].innerHTML =
      "<h3>Contents</h3>" +
      chapters
        .map((ch) => '<a href="#chapter-' + esc(ch.id || ch.number) + '">' + esc((ch.number != null ? ch.number + ". " : "") + (ch.title || "Chapter")) + "</a>")
        .join("");
    const citeCounter = { n: 0 };
    els["summary-book"].innerHTML =
      "<h1>" + esc(meta.title || "Family History Archive") + "</h1>" +
      (meta.subtitle ? '<p class="subtitle">' + esc(meta.subtitle) + "</p>" : "") +
      chapters
        .map((ch) => {
          const paragraphs = String(ch.body || "")
            .split(/\n{2,}/)
            .map((para) => "<p>" + parseCitations(para, citeCounter) + "</p>")
            .join("");
          return (
            '<section class="chapter" id="chapter-' + esc(ch.id || ch.number) + '">' +
              "<h2>" + esc(ch.title || "Chapter") + "</h2>" +
              paragraphs +
            "</section>"
          );
        })
        .join("");
  }

  function updateReadingProgress() {
    if (state.view !== "summary") return;
    const doc = document.documentElement;
    const max = doc.scrollHeight - window.innerHeight;
    const pct = max > 0 ? Math.min(100, Math.max(0, (window.scrollY / max) * 100)) : 0;
    els["reading-bar"].style.height = pct + "%";
  }

  function familyButtons(people) {
    if (!people.length) return '<p class="empty">None listed.</p>';
    return people
      .map((person) => {
        return (
          '<button type="button" class="linkish" data-person-id="' + esc(person.id) + '">' +
            '<span class="avatar ' + esc(branchOf(person)) + '">' + esc(initials(person.name)) + "</span>" +
            "<span><strong>" + esc(personName(person)) + "</strong><br><span class=\"meta-line\">" + esc(lifespan(person)) + "</span></span>" +
          "</button>"
        );
      })
      .join("");
  }

  function renderDrawer() {
    const person = getPerson(state.selectedPersonId);
    if (!person) return;
    const branch = branchOf(person);
    els["drawer-avatar"].className = "avatar " + branch;
    els["drawer-avatar"].textContent = initials(person.name);
    els["drawer-name"].textContent = personName(person);
    els["drawer-maiden"].textContent = person.maidenName ? "Maiden name: " + person.maidenName : "";
    const confidence = person.confidence === "verified" || person.confidence === "probable" ? person.confidence : "";
    els["drawer-meta"].innerHTML =
      esc(relationshipToRoot(person)) +
      " · " +
      esc(lifespan(person)) +
      (confidence ? ' · <span class="badge ' + esc(confidence) + '">' + esc(confidence) + "</span>" : "");

    Array.from(els["drawer-tabs"].querySelectorAll("button")).forEach((btn) => {
      btn.classList.toggle("on", btn.getAttribute("data-tab") === state.drawerTab);
    });

    const artifacts = asArray(person.artifactIds).map(getArtifact).filter(Boolean);
    const events = asArray(person.lifeEvents).slice().sort((a, b) => {
      const ya = yearOf(a && a.year);
      const yb = yearOf(b && b.year);
      if (ya == null && yb == null) return 0;
      if (ya == null) return 1;
      if (yb == null) return -1;
      return ya - yb;
    });

    if (state.drawerTab === "story") {
      els["drawer-body"].innerHTML =
        "<p>" + esc(person.story || "No narrative has been recorded for this person yet.") + "</p>" +
        (artifacts.length
          ? '<div class="thumb-row">' +
            artifacts
              .map((artifact) => {
                const image = safeUrl(artifact.imageUrl);
                return (
                  '<button type="button" data-artifact-id="' + esc(artifact.id) + '" title="' + esc(artifact.title || "") + '">' +
                    (image ? '<img src="' + esc(image) + '" alt="">' : '<span class="paper-preview">' + esc((artifact.excerpt || artifact.title || "Record").slice(0, 80)) + "</span>") +
                  "</button>"
                );
              })
              .join("") +
            "</div>"
          : "") +
        "<h3>Life events</h3>" +
        (events.length
          ? '<ul class="event-list">' +
            events
              .map((event) => {
                return (
                  "<li><strong>" +
                  esc(event.year != null ? event.year : "Undated") +
                  "</strong> · " +
                  esc(event.label || event.type || "Event") +
                  (event.place ? '<div class="meta-line">' + esc(event.place) + "</div>" : "") +
                  "</li>"
                );
              })
              .join("") +
            "</ul>"
          : '<p class="empty">No life events recorded.</p>');
      return;
    }

    if (state.drawerTab === "family") {
      els["drawer-body"].innerHTML =
        '<div class="family-group"><h3>Parents</h3>' + familyButtons(parentsOf(person)) + "</div>" +
        '<div class="family-group"><h3>Spouses</h3>' + familyButtons(spousesOf(person)) + "</div>" +
        '<div class="family-group"><h3>Children</h3>' + familyButtons(childrenOf(person.id)) + "</div>" +
        '<div class="family-group"><h3>Siblings</h3>' + familyButtons(siblingsOf(person)) + "</div>";
      return;
    }

    if (state.drawerTab === "sources") {
      els["drawer-body"].innerHTML = artifacts.length
        ? artifacts
            .map((artifact) => {
              return (
                '<button type="button" class="artifact-card" data-artifact-id="' + esc(artifact.id) + '" style="margin-bottom:10px">' +
                  artifactPreview(artifact) +
                  '<div class="body"><h3>' + esc(artifact.title || "Untitled artifact") + "</h3>" +
                  '<div class="meta-line">' + esc(artifact.sourceName || artifact.type || "") + "</div></div>" +
                "</button>"
              );
            })
            .join("")
        : '<p class="empty">No sources linked.</p>';
      return;
    }

    els["drawer-body"].innerHTML = events.length
      ? '<ul class="event-list">' +
        events
          .map((event) => {
            const artifact = event.artifactId ? getArtifact(event.artifactId) : null;
            return (
              "<li><strong>" +
              esc(event.year != null ? event.year : "Undated") +
              "</strong> · " +
              esc(event.label || event.type || "Event") +
              (event.place ? '<div class="meta-line">' + esc(event.place) + "</div>" : "") +
              (artifact
                ? '<div class="chip-row"><button type="button" class="chip artifact" data-artifact-id="' +
                  esc(artifact.id) +
                  '">' +
                  esc(artifact.title || artifact.id) +
                  "</button></div>"
                : "") +
              "</li>"
            );
          })
          .join("") +
        "</ul>"
      : '<p class="empty">No life events recorded.</p>';
  }

  function openPerson(id) {
    if (!getPerson(id)) return;
    state.selectedPersonId = id;
    state.drawerTab = "story";
    renderDrawer();
    els["person-drawer"].classList.add("open");
    els["person-drawer"].setAttribute("aria-hidden", "false");
    els.overlay.hidden = false;
    closePlace(false);
  }

  function closePerson() {
    state.selectedPersonId = null;
    els["person-drawer"].classList.remove("open");
    els["person-drawer"].setAttribute("aria-hidden", "true");
    if (!els["location-panel"].classList.contains("open")) els.overlay.hidden = true;
  }

  function openPlace(id) {
    const place = state.placesById[id];
    if (!place) return;
    state.selectedPlaceId = id;
    els["place-name"].textContent = place.name || "Unknown place";
    els["place-meta"].textContent = [place.region, place.country].filter(Boolean).join(", ");
    const residents = asArray(place.personIds).map(getPerson).filter(Boolean);
    els["place-body"].innerHTML =
      '<p class="meta-line">' + esc(place.dateRange || "Date range unknown") + " · " + residents.length + " people</p>" +
      "<h3>Residents</h3>" +
      familyButtons(residents) +
      "<h3>Historical events</h3>" +
      (asArray(place.events).length
        ? "<ul>" + asArray(place.events).map((ev) => "<li>" + esc(ev) + "</li>").join("") + "</ul>"
        : '<p class="empty">No events listed.</p>');
    els["location-panel"].classList.add("open");
    els["location-panel"].setAttribute("aria-hidden", "false");
    els.overlay.hidden = false;
    closePerson();
    els.overlay.hidden = false;
  }

  function closePlace(hideOverlay) {
    state.selectedPlaceId = null;
    els["location-panel"].classList.remove("open");
    els["location-panel"].setAttribute("aria-hidden", "true");
    if (hideOverlay !== false && !els["person-drawer"].classList.contains("open")) {
      els.overlay.hidden = true;
    }
  }

  function artifactList() {
    return asArray(state.data && state.data.artifacts);
  }

  function openArtifactById(id) {
    const idx = artifactList().findIndex((a) => a && a.id === id);
    if (idx >= 0) openViewer(idx);
  }

  function openViewer(index) {
    const artifacts = artifactList();
    if (!artifacts.length) return;
    state.viewerIndex = (index + artifacts.length) % artifacts.length;
    state.viewerZoom = 1;
    renderViewer();
    els["doc-viewer"].hidden = false;
  }

  function renderViewer() {
    const artifacts = artifactList();
    const artifact = artifacts[state.viewerIndex];
    if (!artifact) return;
    els["viewer-title"].textContent = artifact.title || "Document";
    const source = safeUrl(artifact.sourceUrl);
    if (source) {
      els["viewer-source"].hidden = false;
      els["viewer-source"].href = source;
    } else {
      els["viewer-source"].hidden = true;
      els["viewer-source"].removeAttribute("href");
    }
    const image = safeUrl(artifact.imageUrl);
    if (image) {
      els["viewer-content"].innerHTML =
        '<img id="viewer-image" src="' + esc(image) + '" alt="' + esc(artifact.title || "Archive document") + '">';
      const img = $("viewer-image");
      if (img) img.style.transform = "scale(" + state.viewerZoom + ")";
    } else {
      els["viewer-content"].innerHTML =
        '<div class="archive-sheet"><h2>' +
        esc(artifact.title || "Archival document") +
        "</h2><p>" +
        esc(artifact.excerpt || "No transcription is available for this record.") +
        "</p><p class=\"muted\">" +
        esc(artifact.contextNotes || "") +
        "</p></div>";
    }
    const people = asArray(artifact.personIds)
      .map(getPerson)
      .filter(Boolean)
      .map((p) => '<button type="button" class="chip" data-person-id="' + esc(p.id) + '">' + esc(personName(p)) + "</button>")
      .join("");
    els["viewer-info"].innerHTML =
      "<h3>Info & Transcription</h3>" +
      "<p><strong>Date:</strong> " + esc(artifact.date || artifact.year || "Unknown") + "</p>" +
      "<p><strong>Source:</strong> " + esc(artifact.sourceName || "Unknown") + "</p>" +
      "<p>" + esc(artifact.excerpt || "") + "</p>" +
      "<p>" + esc(artifact.contextNotes || "") + "</p>" +
      '<div class="chip-row">' + people + "</div>";
    els["viewer-info"].hidden = !state.viewerInfoOpen;
  }

  function closeViewer() {
    els["doc-viewer"].hidden = true;
    els["viewer-content"].innerHTML = "";
  }

  function setView(view) {
    state.view = view;
    document.querySelectorAll(".view").forEach((section) => {
      section.classList.toggle("active", section.id === "view-" + view);
    });
    document.querySelectorAll(".tab-pill button").forEach((btn) => {
      btn.classList.toggle("on", btn.getAttribute("data-view") === view);
    });
    els["tree-controls"].classList.toggle("show", view === "tree");
    els["place-controls"].classList.toggle("show", view === "places");
    els["summary-controls"].classList.toggle("show", view === "summary");
    $("zoom-panel").style.display = view === "tree" && state.treeMode === "fan" ? "flex" : "none";
    if (view === "places") ensureMap();
    if (view === "summary") updateReadingProgress();
    window.scrollTo(0, 0);
  }

  function setTreeMode(mode) {
    state.treeMode = mode;
    Array.from($("tree-mode").querySelectorAll("button")).forEach((btn) => {
      btn.classList.toggle("on", btn.getAttribute("data-mode") === mode);
    });
    els["fan-panel"].hidden = mode !== "fan";
    els["relatives-panel"].hidden = mode !== "relatives";
    $("zoom-panel").style.display = mode === "fan" ? "flex" : "none";
    if (mode === "fan") renderFanChart();
    else renderRelatives();
  }

  function renderApp() {
    const meta = (state.data && state.data.meta) || {};
    els["archive-title"].textContent = meta.title || "Family History Archive";
    document.title = meta.title || "Family History Archive";
    renderFanChart();
    renderRelatives();
    renderArtifacts();
    renderTimeline();
    fillPlaceYearFilter();
    renderSummary();
    setView(state.view || "tree");
    setTreeMode(state.treeMode || "fan");
  }

  function clearSensitiveDom() {
    els["archive-title"].textContent = "Family History Archive";
    document.title = "Family History Archive";
    els["fan-svg"].innerHTML = "";
    els["relatives-grid"].innerHTML = "";
    els["artifact-gallery"].innerHTML = "";
    els["artifact-index-body"].innerHTML = "";
    els["timeline-list"].innerHTML = "";
    els["summary-toc"].innerHTML = "";
    els["summary-book"].innerHTML = "";
    els["drawer-body"].innerHTML = "";
    els["place-body"].innerHTML = "";
    els["search-results"].innerHTML = "";
    els["search-input"].value = "";
    els["viewer-content"].innerHTML = "";
    els["viewer-info"].innerHTML = "";
    els["places-fallback"].innerHTML = "";
    els["drawer-name"].textContent = "Person";
    els["drawer-maiden"].textContent = "";
    els["drawer-meta"].textContent = "";
  }

  function lockArchive() {
    closeViewer();
    closePerson();
    closePlace();
    closeSearch();
    if (state.map) {
      state.map.remove();
      state.map = null;
      state.mapLayer = null;
    }
    state.data = null;
    state.peopleById = Object.create(null);
    state.artifactsById = Object.create(null);
    state.placesById = Object.create(null);
    state.selectedPersonId = null;
    state.selectedPlaceId = null;
    clearSensitiveDom();
    els["app-shell"].hidden = true;
    els["lock-screen"].hidden = false;
    els.passphrase.value = "";
    els["lock-error"].textContent = "";
    els.passphrase.focus();
  }

  async function unlockArchive(passphrase) {
    els["unlock-btn"].disabled = true;
    els["unlock-btn"].textContent = "Unlocking…";
    els["lock-error"].textContent = "";
    try {
      const response = await fetch("./data.enc.json", { cache: "no-store" });
      if (!response.ok) throw new Error("The archive file could not be loaded.");
      const payload = await response.json();
      const data = await FamilyTreeCrypto.decryptArchive(passphrase, payload);
      if (!data || typeof data !== "object") throw new Error("The archive could not be read after unlocking.");
      state.data = data;
      indexData(data);
      els.passphrase.value = "";
      els["lock-screen"].hidden = true;
      els["app-shell"].hidden = false;
      renderApp();
    } catch (err) {
      const message =
        err && err.code === "BAD_PASSPHRASE"
          ? "That passphrase did not unlock the archive. Check the spelling and try again."
          : err && err.message
            ? err.message
            : "The archive could not be unlocked.";
      els["lock-error"].textContent = message;
    } finally {
      els["unlock-btn"].disabled = false;
      els["unlock-btn"].textContent = "Unlock archive";
    }
  }

  function openSearch() {
    els["search-modal"].hidden = false;
    els["search-input"].value = "";
    renderSearch("");
    els["search-input"].focus();
  }

  function closeSearch() {
    els["search-modal"].hidden = true;
  }

  function renderSearch(query) {
    const q = String(query || "").trim().toLowerCase();
    if (!state.data) {
      els["search-results"].innerHTML = "";
      return;
    }
    if (!q) {
      els["search-results"].innerHTML = '<div class="search-hit muted">Type to search people, places, artifacts, and stories.</div>';
      return;
    }
    const hits = [];
    asArray(state.data.people).forEach((person) => {
      const hay = [person.name, person.maidenName, asArray(person.nameVariants).join(" "), person.story].join(" ").toLowerCase();
      if (hay.includes(q)) hits.push({ kind: "Person", label: personName(person), detail: relationshipToRoot(person), action: "person", id: person.id });
    });
    asArray(state.data.places).forEach((place) => {
      const hay = [place.name, place.region, place.country, place.dateRange, asArray(place.events).join(" ")].join(" ").toLowerCase();
      if (hay.includes(q)) hits.push({ kind: "Place", label: place.name || "Place", detail: [place.region, place.country].filter(Boolean).join(", "), action: "place", id: place.id });
    });
    asArray(state.data.artifacts).forEach((artifact) => {
      const hay = [artifact.title, artifact.type, artifact.sourceName, artifact.excerpt, artifact.contextNotes].join(" ").toLowerCase();
      if (hay.includes(q)) hits.push({ kind: "Artifact", label: artifact.title || artifact.id, detail: artifact.sourceName || artifact.type || "", action: "artifact", id: artifact.id });
    });
    asArray(state.data.timeline).forEach((item, idx) => {
      const hay = [item.headline, item.narrative, item.year].join(" ").toLowerCase();
      if (hay.includes(q)) hits.push({ kind: "Story", label: item.headline || "Story", detail: item.year != null ? String(item.year) : "", action: "story", id: String(idx) });
    });
    els["search-results"].innerHTML = hits.length
      ? hits
          .slice(0, 40)
          .map((hit) => {
            return (
              '<button type="button" class="search-hit" data-search-action="' + esc(hit.action) + '" data-search-id="' + esc(hit.id) + '">' +
                esc(hit.label) +
                "<small>" + esc(hit.kind) + (hit.detail ? " · " + esc(hit.detail) : "") + "</small>" +
              "</button>"
            );
          })
          .join("")
      : '<div class="search-hit muted">No matches in this archive.</div>';
  }

  function bindEvents() {
    els["lock-form"].addEventListener("submit", function (event) {
      event.preventDefault();
      unlockArchive(els.passphrase.value);
    });
    els["toggle-pass"].addEventListener("click", function () {
      const showing = els.passphrase.type === "text";
      els.passphrase.type = showing ? "password" : "text";
      els["toggle-pass"].textContent = showing ? "Show" : "Hide";
      els["toggle-pass"].setAttribute("aria-pressed", showing ? "false" : "true");
      els["toggle-pass"].setAttribute("aria-label", showing ? "Show passphrase" : "Hide passphrase");
    });
    els["lock-btn"].addEventListener("click", lockArchive);
    els["search-btn"].addEventListener("click", openSearch);
    els["search-close"].addEventListener("click", closeSearch);
    els["drawer-close"].addEventListener("click", closePerson);
    els["place-close"].addEventListener("click", function () { closePlace(); });
    els.overlay.addEventListener("click", function () {
      closePerson();
      closePlace();
    });
    els["search-modal"].addEventListener("click", function (event) {
      if (event.target === els["search-modal"]) closeSearch();
    });
    els["search-input"].addEventListener("input", function () {
      renderSearch(els["search-input"].value);
    });
    els["viewer-close"].addEventListener("click", closeViewer);
    els["viewer-prev"].addEventListener("click", function () { openViewer(state.viewerIndex - 1); });
    els["viewer-next"].addEventListener("click", function () { openViewer(state.viewerIndex + 1); });
    els["viewer-info-toggle"].addEventListener("click", function () {
      state.viewerInfoOpen = !state.viewerInfoOpen;
      els["viewer-info"].hidden = !state.viewerInfoOpen;
    });
    els["viewer-zoom-in"].addEventListener("click", function () {
      state.viewerZoom = Math.min(3, state.viewerZoom + 0.2);
      const img = $("viewer-image");
      if (img) img.style.transform = "scale(" + state.viewerZoom + ")";
    });
    els["viewer-zoom-out"].addEventListener("click", function () {
      state.viewerZoom = Math.max(0.4, state.viewerZoom - 0.2);
      const img = $("viewer-image");
      if (img) img.style.transform = "scale(" + state.viewerZoom + ")";
    });
    els["viewer-zoom-reset"].addEventListener("click", function () {
      state.viewerZoom = 1;
      const img = $("viewer-image");
      if (img) img.style.transform = "scale(1)";
    });

    document.querySelector(".tab-pill").addEventListener("click", function (event) {
      const btn = event.target.closest("button[data-view]");
      if (btn) setView(btn.getAttribute("data-view"));
    });
    $("tree-mode").addEventListener("click", function (event) {
      const btn = event.target.closest("button[data-mode]");
      if (btn) setTreeMode(btn.getAttribute("data-mode"));
    });
    $("artifact-mode").addEventListener("click", function (event) {
      const btn = event.target.closest("button[data-mode]");
      if (!btn) return;
      state.artifactMode = btn.getAttribute("data-mode");
      Array.from($("artifact-mode").querySelectorAll("button")).forEach((b) => b.classList.toggle("on", b === btn));
      els["artifact-gallery"].hidden = state.artifactMode !== "gallery";
      els["artifact-index"].hidden = state.artifactMode !== "index";
    });
    $("timeline-mode").addEventListener("click", function (event) {
      const btn = event.target.closest("button[data-mode]");
      if (!btn) return;
      state.timelineMode = btn.getAttribute("data-mode");
      Array.from($("timeline-mode").querySelectorAll("button")).forEach((b) => b.classList.toggle("on", b === btn));
      renderTimeline();
    });
    els["depth-select"].addEventListener("change", function () {
      state.depth = Number(els["depth-select"].value) || 3;
      renderFanChart();
    });
    $("zoom-in").addEventListener("click", function () {
      state.zoom = Math.min(2.4, state.zoom + 0.15);
      applyFanTransform();
    });
    $("zoom-out").addEventListener("click", function () {
      state.zoom = Math.max(0.5, state.zoom - 0.15);
      applyFanTransform();
    });
    $("zoom-fit").addEventListener("click", function () {
      state.zoom = 1;
      state.panX = 0;
      state.panY = 0;
      applyFanTransform();
    });
    $("fit-places").addEventListener("click", function () {
      if (state.map) renderMapMarkers();
    });
    els["place-year"].addEventListener("change", function () {
      state.placeYear = els["place-year"].value;
      if (state.mapFailed) renderPlaceFallback();
      else renderMapMarkers();
    });
    $("print-summary").addEventListener("click", function () {
      window.print();
    });
    ["artifact-search", "artifact-type", "artifact-year", "artifact-person"].forEach((id) => {
      els[id].addEventListener("input", renderArtifactIndex);
      els[id].addEventListener("change", renderArtifactIndex);
    });
    els["drawer-tabs"].addEventListener("click", function (event) {
      const btn = event.target.closest("button[data-tab]");
      if (!btn) return;
      state.drawerTab = btn.getAttribute("data-tab");
      renderDrawer();
    });

    document.body.addEventListener("click", function (event) {
      const personBtn = event.target.closest("[data-person-id]");
      if (personBtn && !event.target.closest("#doc-viewer .viewer-bar")) {
        openPerson(personBtn.getAttribute("data-person-id"));
        return;
      }
      const artifactBtn = event.target.closest("[data-artifact-id]");
      if (artifactBtn) {
        openArtifactById(artifactBtn.getAttribute("data-artifact-id"));
        return;
      }
      const artifactCard = event.target.closest("[data-artifact-index]");
      if (artifactCard) {
        openViewer(Number(artifactCard.getAttribute("data-artifact-index")));
        return;
      }
      const placeBtn = event.target.closest("[data-place-id]");
      if (placeBtn) {
        openPlace(placeBtn.getAttribute("data-place-id"));
        return;
      }
      const searchHit = event.target.closest("[data-search-action]");
      if (searchHit) {
        const action = searchHit.getAttribute("data-search-action");
        const id = searchHit.getAttribute("data-search-id");
        closeSearch();
        if (action === "person") openPerson(id);
        if (action === "place") {
          setView("places");
          openPlace(id);
        }
        if (action === "artifact") openArtifactById(id);
        if (action === "story") setView("timeline");
      }
    });

    const stage = els["tree-stage"];
    stage.addEventListener("wheel", function (event) {
      if (state.treeMode !== "fan") return;
      event.preventDefault();
      const delta = event.deltaY > 0 ? -0.08 : 0.08;
      state.zoom = Math.min(2.4, Math.max(0.5, state.zoom + delta));
      applyFanTransform();
    }, { passive: false });
    stage.addEventListener("pointerdown", function (event) {
      if (state.treeMode !== "fan") return;
      if (event.target.closest(".fan-wedge")) return;
      state.dragging = true;
      state.dragStart = { x: event.clientX - state.panX, y: event.clientY - state.panY };
      stage.setPointerCapture(event.pointerId);
    });
    stage.addEventListener("pointermove", function (event) {
      if (!state.dragging || !state.dragStart) return;
      state.panX = event.clientX - state.dragStart.x;
      state.panY = event.clientY - state.dragStart.y;
      applyFanTransform();
    });
    stage.addEventListener("pointerup", function () {
      state.dragging = false;
      state.dragStart = null;
    });

    document.addEventListener("keydown", function (event) {
      if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "k") {
        if (!els["app-shell"].hidden) {
          event.preventDefault();
          openSearch();
        }
      }
      if (event.key === "Escape") {
        if (!els["doc-viewer"].hidden) closeViewer();
        else if (!els["search-modal"].hidden) closeSearch();
        else {
          closePerson();
          closePlace();
        }
      }
      if (!els["doc-viewer"].hidden) {
        if (event.key === "ArrowLeft") openViewer(state.viewerIndex - 1);
        if (event.key === "ArrowRight") openViewer(state.viewerIndex + 1);
      }
    });

    window.addEventListener("scroll", updateReadingProgress, { passive: true });
  }

  function init() {
    cacheEls();
    bindEvents();
    els.passphrase.focus();
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
