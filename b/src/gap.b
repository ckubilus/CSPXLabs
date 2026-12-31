namespace gap
// Security+ Gap Finder, 4-Question Check-up (SY0-701): logic ported from secplus-gap-finder-4q.html.
// The browser glue forwards events and applies the JSON reply (HTML fragments, storage writes, toasts...).

struct BQ { id: str, o: str, text: str, opts: Vec<str>, why: str }
struct Lesson { o: str, big: str, body: str, terms: Vec<(str, str)>, traps: Vec<str>, widget: str }
struct Dom { n: u64, name: str, w: u64 }

// diagnostic in progress
struct Diag { active: bool, done: bool, n: u64, ids: Vec<str>, i: u64, ans_ids: Vec<str>, ans_vals: Vec<i64>, ord_ids: Vec<str>, ord_vals: Vec<Vec<u64>> }
// mastery check in progress
struct Quiz { active: bool, o: str, ids: Vec<str>, i: u64, picked: i64, right: u64, ord_ids: Vec<str>, ord_vals: Vec<Vec<u64>> }
struct SortW { active: bool, order: Vec<u64>, i: u64, right: u64, last: str }
struct StepsW { active: bool, pool: Vec<u64>, got: Vec<u64>, msg: str }
struct AleW { active: bool, av: f64, ef: f64, aro: f64 }

struct Reply {
    main: str, has_main: bool,
    nav: str, hdr: str,
    widget: str, has_widget: bool,
    quiz: str, has_quiz: bool,
    class_out: str, has_class_out: bool,
    code_box: str, has_code_box: bool,
    restore_msg: str, has_restore_msg: bool,
    pass_out: str, has_pass_out: bool,
    lock_fail: bool,
    toast: str, has_toast: bool,
    hash: str, has_hash: bool,
    scroll: str,
    save: str, has_save: bool,
    ls_class: str, has_ls_class: bool,
    ss_teacher: str, has_ss_teacher: bool,
    cele_level: u64, cele_title: str, cele_sub: str,
    pet: bool,
    clip: str, has_clip: bool,
    prevent: bool,
}

struct State {
    bank: Vec<BQ>,
    lessons: Vec<Lesson>,
    objs: Vec<(str, str)>,
    // saved progress
    name: str,
    diag_k: Vec<str>, diag_v: Vec<i64>,
    quiz_k: Vec<str>, quiz_v: Vec<i64>,
    pet_last: f64, has_pet_last: bool,
    save_pending: bool,
    // session
    d: Diag,
    qz: Quiz,
    sort: SortW,
    steps: StepsW,
    ale: AleW,
    teacher_ok: bool,
    class_text: str,
    hash: str,
    rng: std.rand.Rng,
    r: Reply,
    out: str,
}

fn domains() -> Vec<Dom> {
    [
        Dom { n: 1, name: "General Security Concepts", w: 12 },
        Dom { n: 2, name: "Threats, Vulnerabilities, and Mitigations", w: 22 },
        Dom { n: 3, name: "Security Architecture", w: 18 },
        Dom { n: 4, name: "Security Operations", w: 28 },
        Dom { n: 5, name: "Security Program Management and Oversight", w: 20 },
    ]
}

fn st_label(s: u64) -> str {
    if s == 0 { "Not checked" } else if s == 1 { "Gap" } else if s == 2 { "Shaky" } else if s == 3 { "Knows it" } else { "Mastered" }
}
fn st_short(s: u64) -> str {
    if s == 0 { "?" } else if s == 1 { "Gap" } else if s == 2 { "Shaky" } else if s == 3 { "OK" } else { "✓" }
}

fn esc(s: str) -> str {
    let r = s.replace("&", "&amp;")
    let r = r.replace("<", "&lt;")
    let r = r.replace(">", "&gt;")
    r.replace("\"", "&quot;")
}

fn empty_reply() -> Reply {
    Reply { main: "", has_main: false, nav: "", hdr: "", widget: "", has_widget: false, quiz: "", has_quiz: false,
        class_out: "", has_class_out: false, code_box: "", has_code_box: false, restore_msg: "", has_restore_msg: false,
        pass_out: "", has_pass_out: false, lock_fail: false, toast: "", has_toast: false, hash: "", has_hash: false,
        scroll: "", save: "", has_save: false, ls_class: "", has_ls_class: false, ss_teacher: "", has_ss_teacher: false,
        cele_level: 0, cele_title: "", cele_sub: "", pet: false, clip: "", has_clip: false, prevent: false }
}

fn empty_diag() -> Diag { Diag { active: false, done: false, n: 0, ids: [], i: 0, ans_ids: [], ans_vals: [], ord_ids: [], ord_vals: [] } }
fn empty_quiz() -> Quiz { Quiz { active: false, o: "", ids: [], i: 0, picked: -2, right: 0, ord_ids: [], ord_vals: [] } }

// ---------- lookups ----------

fn obj_index(st: State, o: str) -> i64 {
    for i in 0..st.objs.len() { if st.objs[i].0 == o { return i.to_i64() } }
    -1
}
fn obj_name(st: State, o: str) -> str {
    let i = obj_index(st, o)
    if i < 0 { "" } else { st.objs[i.to_u64()].1.clone() }
}
fn dom_of(o: str) -> u64 {
    if o.len() == 0 { 0 } else { (std.text.byte(o, 0) - 48).to_u64() }
}
fn dom_name(n: u64) -> str {
    for d in domains() { if d.n == n { return d.name.clone() } }
    ""
}
fn dom_w(n: u64) -> u64 {
    for d in domains() { if d.n == n { return d.w } }
    0
}
fn bank_find(st: State, id: str) -> u64 {
    for i in 0..st.bank.len() { if st.bank[i].id == id { return i } }
    0
}
fn qs_for(st: State, o: str) -> Vec<str> {
    let v: Vec<str> = []
    for b in st.bank { if b.o == o { v.push(b.id.clone()) } }
    v
}
fn lesson_find(st: State, o: str) -> i64 {
    for i in 0..st.lessons.len() { if st.lessons[i].o == o { return i.to_i64() } }
    -1
}

fn diag_get(st: State, o: str) -> i64 {
    for i in 0..st.diag_k.len() { if st.diag_k[i] == o { return st.diag_v[i] } }
    -1
}
fn diag_set(mut st: State, o: str, v: i64) {
    for i in 0..st.diag_k.len() { if st.diag_k[i] == o { st.diag_v[i] = v; return } }
    st.diag_k.push(o.clone())
    st.diag_v.push(v)
}
fn quiz_get(st: State, o: str) -> i64 {
    for i in 0..st.quiz_k.len() { if st.quiz_k[i] == o { return st.quiz_v[i] } }
    -1
}
fn quiz_set(mut st: State, o: str, v: i64) {
    for i in 0..st.quiz_k.len() { if st.quiz_k[i] == o { st.quiz_v[i] = v; return } }
    st.quiz_k.push(o.clone())
    st.quiz_v.push(v)
}

// status: 0 not checked, 1 gap, 2 shaky, 3 knows it, 4 mastered
fn status(st: State, o: str) -> u64 {
    let q = quiz_get(st, o)
    let d = diag_get(st, o)
    if q >= 80 { return 4 }
    let from_quiz: i64 = if q < 0 { -1 } else if q >= 50 { 2 } else { 1 }
    let from_diag: i64 = if d < 0 { -1 } else if d <= 1 { 1 } else if d == 2 { 2 } else { 3 }
    if from_quiz < 0 && from_diag < 0 { return 0 }
    if from_quiz < 0 { return from_diag.to_u64() }
    if from_diag < 0 { return from_quiz.to_u64() }
    std.num.min(from_quiz, from_diag).to_u64()
}
fn statuses(st: State) -> Vec<u64> {
    let v: Vec<u64> = []
    for o in st.objs { v.push(status(st, o.0)) }
    v
}
fn dom_done(st: State, n: u64) -> bool {
    for o in st.objs { if dom_of(o.0) == n && diag_get(st, o.0) < 0 { return false } }
    true
}
fn any_diag(st: State) -> bool { st.diag_k.len() > 0 }

fn obj_cmp(a: str, b: str) -> std.Ordering {
    // numeric compare like localeCompare(..., { numeric: true }) for "d.n" keys
    let pa = a.split(".")
    let pb = b.split(".")
    for i in 0..std.num.min(pa.len(), pb.len()) {
        let x = std.num.parse_u64(pa[i]) ?? 0
        let y = std.num.parse_u64(pb[i]) ?? 0
        if x < y { return std.Ordering.Less }
        if x > y { return std.Ordering.Greater }
    }
    if pa.len() < pb.len() { std.Ordering.Less } else if pa.len() > pb.len() { std.Ordering.Greater } else { std.Ordering.Equal }
}

fn study_path(st: State) -> Vec<str> {
    let v: Vec<str> = []
    for o in st.objs {
        let s = status(st, o.0)
        if s == 1 || s == 2 { v.push(o.0.clone()) }
    }
    // insertion sort (stable) by status, then domain weight descending, then objective
    for i in 1..v.len() {
        let j = i
        while j > 0 {
            let a = v[j - 1].clone()
            let b = v[j].clone()
            let sa = status(st, a)
            let sb = status(st, b)
            let wa = dom_w(dom_of(a))
            let wb = dom_w(dom_of(b))
            let greater = if sa != sb { sa > sb } else if wa != wb { wa < wb } else { obj_cmp(a, b) == std.Ordering.Greater }
            if greater { v[j - 1] = b; v[j] = a; j -= 1 } else { break }
        }
    }
    v
}

fn chip(st: State, o: str) -> str {
    let s = status(st, o)
    "<a class=\"tile s${s}\" href=\"#learn/${o}\" title=\"${o} ${obj_name(st, o)}: ${st_label(s)}\"><b>${o}</b><span>${obj_name(st, o)}</span><i>${st_label(s)}</i></a>"
}

fn legend() -> str {
    let h = "<div class=\"legend-row\">"
    for i in 0..5 { h.push("<span><span class=\"mt s${i}\"></span>${st_label(i)}</span>") }
    h.push("</div>")
    h
}

// ---------- progress code ----------

fn chk(s: str) -> str {
    let h: u64 = 7
    for c in s.chars() { h = (h * 31 + c.to_u64()) % 1296 }
    let t = base36(h)
    if t.len() < 2 { "0${t}" } else { t }
}
fn base36(x: u64) -> str {
    let digits = "0123456789abcdefghijklmnopqrstuvwxyz"
    if x == 0 { return "0" }
    let out = ""
    let v = x
    while v > 0 {
        let d = v % 36
        out = "${std.text.from_scalar(std.text.byte(digits, d).to_u32())}${out}"
        v = v / 36
    }
    out
}

fn js_trim(s: str) -> str {
    // JS String.prototype.trim: whitespace incl. NBSP and BOM
    std.text.trim_bytes(s, { b: u8 => b == 32 || (b >= 9 && b <= 13) })
}

fn make_code(st: State) -> str {
    let nm = if st.name.len() > 0 { st.name.clone() } else { "No name" }
    let nm = nm.replace("|", " ").replace("\n", " ")
    let nm = js_trim(nm)
    let nm = slice_utf16(nm, 40)
    let body = "SX4|${nm}|"
    for o in st.objs { body.push("${status(st, o.0)}") }
    "${body}|${chk(body)}"
}

// JS slice counts UTF-16 units
fn slice_utf16(s: str, n: u64) -> str {
    let units: u64 = 0
    let i: u64 = 0
    while i < s.len() {
        let b = std.text.byte(s, i)
        let len: u64 = if b < 128 { 1 } else if b < 224 { 2 } else if b < 240 { 3 } else { 4 }
        let u: u64 = if len == 4 { 2 } else { 1 }
        if units + u > n { return s[0..i].clone() }
        units += u
        i += len
    }
    s.clone()
}

struct Parsed { ok: bool, bad: bool, name: str, s: Vec<u64>, raw: str }

fn is_status_digit(b: u8) -> bool { b >= 48 && b <= 52 }
fn is_b36(b: u8) -> bool { (b >= 48 && b <= 57) || (b >= 97 && b <= 122) }

fn parse_code(line: str) -> Parsed {
    let t = js_trim(line)
    let none = Parsed { ok: false, bad: false, name: "", s: [], raw: "" }
    // SX4|([^|]{1,40})\|([0-4]{28})\|([0-9a-z]{2})  (search, not anchored)
    let n = t.len()
    if n < 4 { return none }
    let start: i64 = -1
    for i in 0..(n - 3) {
        if t[i..i + 4] == "SX4|" { start = i.to_i64(); break }
    }
    if start < 0 { return none }
    let p = start.to_u64() + 4
    // name: 1..40 chars, no '|', then '|'
    let name_start = p
    while p < n && std.text.byte(t, p) != 124 { p += 1 }
    if p >= n { return none }
    let name = t[name_start..p]
    let name_chars = count_utf16(name)
    if name_chars < 1 || name_chars > 40 { return none }
    p += 1
    let st_start = p
    if p + 28 > n { return none }
    for k in 0..28 { if !is_status_digit(std.text.byte(t, p + k)) { return none } }
    p += 28
    if p >= n || std.text.byte(t, p) != 124 { return none }
    p += 1
    if p + 2 > n { return none }
    if !is_b36(std.text.byte(t, p)) || !is_b36(std.text.byte(t, p + 1)) { return none }
    let statuses = t[st_start..st_start + 28]
    let sum = t[p..p + 2]
    if chk("SX4|${name}|${statuses}") != sum {
        return Parsed { ok: false, bad: true, name: "", s: [], raw: slice_utf16(t, 50) }
    }
    let sv: Vec<u64> = []
    for k in 0..28 { sv.push((std.text.byte(statuses, k) - 48).to_u64()) }
    Parsed { ok: true, bad: false, name: name.clone(), s: sv, raw: "" }
}

fn count_utf16(s: str) -> u64 {
    let units: u64 = 0
    for c in s.chars() { let u: u32 = c; units += if u >= 65536 { 2 } else { 1 } }
    units
}

@overflow(wrap)
fn pass_hash(p: str) -> str {
    let t = "ml|"
    t.push(js_trim(p))
    "${pass_run(t, 2166136261)}${pass_run(t, 3735928559)}"
}
@overflow(wrap)
fn pass_run(t: str, seed: u32) -> str {
    let h: u32 = seed
    for c in t.chars() {
        let u: u32 = c; h = h ^ u
        h = h * 16777619
    }
    let s = base36(h.to_u64())
    while s.len() < 7 { s = "0${s}" }
    s
}

// ---------- check-up (diagnostic) ----------

fn start_diag(mut st: State, n: u64) {
    let ids: Vec<str> = []
    for o in st.objs {
        if dom_of(o.0) == n {
            let q = qs_for(st, o.0)
            for k in 0..std.num.min(4, q.len()) { ids.push(q[k].clone()) }
        }
    }
    shuffle_str(mut st, mut ids)
    let d = empty_diag()
    d.active = true
    d.n = n
    for id in ids {
        let order: Vec<u64> = [0, 1, 2, 3]
        st.rng.shuffle(mut order)
        d.ord_ids.push(id.clone())
        d.ord_vals.push(order)
    }
    d.ids = ids
    st.d = d
    st.hash = "checkup"
    st.r.hash = "checkup"
    st.r.has_hash = true
    route(mut st)
}

fn order_for(ids: Vec<str>, vals: Vec<Vec<u64>>, id: str) -> Vec<u64> {
    for i in 0..ids.len() { if ids[i] == id { return vals[i].clone() } }
    [0, 1, 2, 3]
}

fn shuffle_str(mut st: State, mut v: Vec<str>) {
    if v.len() < 2 { return }
    let i = v.len() - 1
    while i > 0 {
        let j = st.rng.below(i + 1)
        v.swap(i, j)
        i -= 1
    }
}

fn finish_diag(mut st: State) {
    let before = statuses(st)
    let n = st.d.n
    for o in st.objs {
        if dom_of(o.0) == n {
            let q = qs_for(st, o.0)
            let cnt: i64 = 0
            for k in 0..std.num.min(4, q.len()) {
                let id = q[k]
                for a in 0..st.d.ans_ids.len() {
                    if st.d.ans_ids[a] == id && st.d.ans_vals[a] == 0 { cnt += 1 }
                }
            }
            diag_set(mut st, o.0.clone(), cnt)
        }
    }
    save(mut st)
    st.d.done = true
    route(mut st)
    st.r.scroll = "top"
    check_celebrate(mut st, before, "")
}

fn view_checkup(st: State) -> str {
    if st.d.active && !st.d.done {
        let id = st.d.ids[st.d.i]
        let q = st.bank[bank_find(st, id)]
        let n = st.d.n
        let order = order_for(st.d.ord_ids, st.d.ord_vals, id)
        let h = "<section class=\"page-head\"><div class=\"eyebrow\">Check-up · Domain ${n}</div><h2>${dom_name(n)}</h2>
      <p>No score, no grade. Answer honestly so your map is right. If you don't know, tap <b>I don't know</b>. Guessing hides gaps.</p></section>
      <div class=\"qcard\"><div class=\"progress\"><i style=\"width:${js_num(100.0 * st.d.i.to_f64() / st.d.ids.len().to_f64())}%\"></i></div>
      <div class=\"card\"><div class=\"qmeta\"><span>Question ${st.d.i + 1} of ${st.d.ids.len()}</span></div>
      <p class=\"qtext\">${esc(q.text)}</p>
      <div class=\"opts\">"
        for k in 0..order.len() {
            let j = order[k]
            h.push("<button class=\"opt\" data-act=\"diag-pick\" data-j=\"${j}\"><span class=\"bub\">${letter(k)}</span><span>${esc(q.opts[j])}</span></button>")
        }
        h.push("
      <button class=\"opt idk\" data-act=\"diag-pick\" data-j=\"-1\"><span class=\"bub\">?</span><span>I don't know</span></button></div>
      <div class=\"qfoot\"><a class=\"btn ghost sm\" href=\"#checkup\" data-act=\"diag-quit\">Stop (this domain won't be saved)</a></div></div></div>")
        return h
    }
    if st.d.active && st.d.done {
        let n = st.d.n
        let h = "<section class=\"page-head\"><div class=\"eyebrow\">Check-up results</div><h2>Domain ${n}: ${dom_name(n)}</h2>
      <p>Each tile is one exam objective. Red and yellow tiles are what to study. Tap any tile to open its lesson.</p></section>
      <div class=\"tiles\">"
        for o in st.objs { if dom_of(o.0) == n { h.push(chip(st, o.0)) } }
        h.push("</div>
      <div class=\"row\" style=\"margin-top:16px\">")
        let next: u64 = 0
        for d in domains() { if next == 0 && !dom_done(st, d.n) { next = d.n } }
        if next > 0 { h.push("<button class=\"btn primary\" data-act=\"diag-start\" data-d=\"${next}\">Next: check Domain ${next}</button>") }
        h.push("<a class=\"btn\" href=\"#home\">See my study path</a><a class=\"btn ghost\" href=\"#checkup\">All domains</a></div>")
        return h
    }
    let h = "<section class=\"page-head\"><div class=\"eyebrow\">Check-up</div><h2>Find your gaps</h2>
    <p>Four questions for each of the 28 exam objectives (112 total). Each domain takes about 10–30 minutes. Do one domain at a time, in any order. Your results are saved on this device.</p></section>
    <div class=\"grid2\">"
    for d in domains() {
        let cnt: u64 = 0
        let gaps: u64 = 0
        for o in st.objs {
            if dom_of(o.0) == d.n {
                cnt += 1
                let s = status(st, o.0)
                if s == 1 || s == 2 { gaps += 1 }
            }
        }
        let done = dom_done(st, d.n)
        h.push("<div class=\"card dom-card\"><div class=\"dom-top\"><h4>${d.n}.0 ${d.name}</h4><span class=\"weight\">${d.w}% of exam</span></div>
        <div class=\"small muted\">${cnt * 4} questions · ")
        if done {
            h.push("<b>Done</b>")
            if gaps > 0 { h.push(" · ${gaps} topic${if gaps > 1 { "s" } else { "" }} to study") } else { h.push(" · no gaps") }
        } else { h.push("not checked yet") }
        h.push("</div>
        <div class=\"minitiles\">")
        for o in st.objs { if dom_of(o.0) == d.n { h.push("<span class=\"mt s${status(st, o.0)}\" title=\"${o.0}\">${o.0}</span>") } }
        h.push("</div>
        <button class=\"btn ${if done { "" } else { "primary" }} sm\" data-act=\"diag-start\" data-d=\"${d.n}\">${if done { "Retake" } else { "Start" }} Domain ${d.n}</button></div>")
    }
    h.push("</div>")
    h
}

fn letter(k: u64) -> str {
    std.text.from_scalar(65 + k.to_u32())
}

// ---------- lessons ----------

fn view_learn_index(st: State) -> str {
    let h = "<section class=\"page-head\"><div class=\"eyebrow\">Lessons</div><h2>All 28 topics</h2>
    <p>Every exam objective has a short lesson and a mastery check. Start with your red and yellow tiles.</p></section>
    "
    for d in domains() {
        h.push("<h3 class=\"dom-h\">${d.n}.0 ${d.name} <span class=\"weight\">${d.w}%</span></h3><div class=\"tiles\">")
        for o in st.objs { if dom_of(o.0) == d.n { h.push(chip(st, o.0)) } }
        h.push("</div>")
    }
    h.push("
    ${legend()}")
    h
}

fn view_lesson(st: State, o: str) -> str {
    let li = lesson_find(st, o)
    if li < 0 { return view_learn_index(st) }
    let ls = st.lessons[li.to_u64()]
    let i = obj_index(st, o)
    let s = status(st, o)
    let dn = dom_of(o)
    let h = "<section class=\"page-head\"><div class=\"eyebrow\">Objective ${o} · Domain ${dn}: ${dom_name(dn)}</div><h2>${obj_name(st, o)}</h2>
    <div class=\"row small\"><span class=\"badge s${s}\">${st_label(s)}</span>"
    let qb = quiz_get(st, o)
    if qb >= 0 { h.push("<span class=\"muted\">Best check: ${qb}%</span>") }
    h.push("</div></section>
    <div class=\"lesson\">
    <div class=\"bigidea\"><b>The big idea</b>${ls.big}</div>
    <div class=\"card prose\">${ls.body}</div>
    ")
    if ls.widget.len() > 0 { h.push("<div class=\"card widget\" id=\"widget\"></div>") }
    h.push("
    <div class=\"card\"><h3>Key terms <span class=\"small muted\">(tap a card to flip it)</span></h3>
      <div class=\"flips\">")
    for t in ls.terms { h.push("<button class=\"flip\" data-act=\"flip\"><span class=\"f-front\">${esc(t.0)}</span><span class=\"f-back\">${esc(t.1)}</span></button>") }
    h.push("</div></div>
    <div class=\"card traps\"><h3>⚠ Exam traps</h3><ul>")
    for t in ls.traps { h.push("<li>${esc(t)}</li>") }
    h.push("</ul></div>
    <div class=\"card\" id=\"quiz\">${quiz_html(st, o)}</div>
    <div class=\"row lesson-nav\">")
    if i > 0 { let p = st.objs[(i - 1).to_u64()].0; h.push("<a class=\"btn\" href=\"#learn/${p}\">← ${p}</a>") }
    h.push("<a class=\"btn ghost\" href=\"#home\">My study path</a>")
    if i >= 0 && (i + 1).to_u64() < st.objs.len() { let nx = st.objs[(i + 1).to_u64()].0; h.push("<a class=\"btn\" href=\"#learn/${nx}\" style=\"margin-left:auto\">${nx} →</a>") }
    h.push("</div></div>")
    h
}

fn quiz_html(st: State, o: str) -> str {
    let n = qs_for(st, o).len()
    if !st.qz.active || st.qz.o != o {
        return "<h3>✔ Check yourself</h3><p class=\"muted\">${n} questions on this topic. Get 80% or more to mark it <b>Mastered</b>. You'll see the answer and why after each one.</p><button class=\"btn primary\" data-act=\"qz-start\" data-o=\"${o}\">Start the check</button>"
    }
    if st.qz.i >= st.qz.ids.len() {
        let pct = std.f64.round(100.0 * st.qz.right.to_f64() / st.qz.ids.len().to_f64()).to_u64()
        let ok = pct >= 80
        let h = "<h3>${if ok { "🎉 Mastered" } else { "Not yet" }}</h3><div class=\"big-score\">${st.qz.right}/${st.qz.ids.len()}</div>
      <p>${if ok { "Nice work. This topic is now green on your map." } else { "Reread the parts you missed (the explanations point to them), flip the key-term cards, then try again. Answer order changes every time." }}</p>
      <div class=\"row\"><button class=\"btn ${if ok { "" } else { "primary" }}\" data-act=\"qz-start\" data-o=\"${o}\">Try again</button>"
        let path = study_path(st)
        if ok && path.len() > 0 { h.push("<a class=\"btn primary\" href=\"#learn/${path[0]}\">Next on my path: ${path[0]}</a>") }
        h.push("</div>")
        return h
    }
    let id = st.qz.ids[st.qz.i]
    let q = st.bank[bank_find(st, id)]
    let order = order_for(st.qz.ord_ids, st.qz.ord_vals, id)
    let done = st.qz.picked != -2
    let ok = st.qz.picked == 0
    let h = "<div class=\"qmeta\"><span><b>Check yourself</b> · question ${st.qz.i + 1} of ${st.qz.ids.len()}</span><span>Score: ${st.qz.right}</span></div>
    <p class=\"qtext\">${esc(q.text)}</p>
    <div class=\"opts\">"
    for k in 0..order.len() {
        let j = order[k]
        let c = "opt"
        if done {
            if j == 0 { c = "opt right" } else if j.to_i64() == st.qz.picked { c = "opt wrong" }
        }
        h.push("<button class=\"${c}\" data-act=\"qz-pick\" data-j=\"${j}\" ${if done { "disabled" } else { "" }}><span class=\"bub\">${letter(k)}</span><span>${esc(q.opts[j])}</span></button>")
    }
    h.push("</div>")
    if done {
        h.push("<div class=\"why ${if ok { "ok" } else { "no" }}\"><b class=\"v\">")
        if ok { h.push("Correct.") } else {
            let pos: u64 = 0
            for k in 0..order.len() { if order[k] == 0 { pos = k } }
            h.push("Not quite. The answer is ${letter(pos)}.")
        }
        h.push("</b>${esc(q.why)}</div><div class=\"qfoot\"><span></span><button class=\"btn primary\" data-act=\"qz-next\">${if st.qz.i + 1 < st.qz.ids.len() { "Next →" } else { "See result" }}</button></div>")
    }
    h
}

// ---------- lesson widgets ----------

fn sort_choices() -> Vec<str> { ["Preventive", "Deterrent", "Detective", "Corrective", "Compensating", "Directive"] }
fn sort_items() -> Vec<(str, u64)> {
    [("A firewall rule that blocks port 23", 0), ("A \"Beware of dog\" sign", 1), ("Reviewing security camera footage", 2), ("Restoring a server from backup", 3), ("Isolating a machine that can't be patched", 4), ("An acceptable use policy", 5), ("A motion sensor that triggers an alarm", 2), ("A locked server room door", 0), ("Bright lighting around the parking lot", 1), ("Reinstalling the OS after malware", 3)]
}
fn ir_steps() -> Vec<str> { ["Preparation", "Detection", "Analysis", "Containment", "Eradication", "Recovery", "Lessons learned"] }

fn commas(n: u64) -> str {
    let s = "${n}"
    let out = ""
    let cnt: u64 = 0
    let i = s.len()
    while i > 0 {
        i -= 1
        out = "${std.text.from_scalar(std.text.byte(s, i).to_u32())}${out}"
        cnt += 1
        if cnt % 3 == 0 && i > 0 { out = ",${out}" }
    }
    out
}
fn money(n: f64) -> str { let b = std.bytes.Bytes.new(); b.push_byte(36); b.push_str(commas(std.f64.round(n).to_u64())); std.text.from_utf8_lossy(b.view_of()) }

// number as JS prints it
fn js_num(x: f64) -> str {
    if x == std.f64.floor(x) && x < 1.0e15 { return "${x.to_u64()}" }
    "${x}"
}

fn widget_html(mut st: State, o: str) -> str {
    let li = lesson_find(st, o)
    if li < 0 { return "" }
    let kind = st.lessons[li.to_u64()].widget.clone()
    if kind == "controls" {
        if !st.sort.active {
            let order: Vec<u64> = []
            for i in 0..sort_items().len() { order.push(i) }
            st.rng.shuffle(mut order)
            st.sort = SortW { active: true, order: order, i: 0, right: 0, last: "" }
        }
        let items = sort_items()
        if st.sort.i >= items.len() {
            return "<h3>🎮 Sort it: which control type?</h3><p><b>${st.sort.right}/${items.len()}</b> right.</p><button class=\"btn sm\" data-act=\"w-reset\">Play again</button>"
        }
        let txt = items[st.sort.order[st.sort.i]].0
        let h = "<h3>🎮 Sort it: which control type?</h3><p class=\"small muted\">${st.sort.i + 1} of ${items.len()}"
        if st.sort.last.len() > 0 { h.push(" · ${st.sort.last}") }
        h.push("</p><p class=\"qtext\">${esc(txt)}</p><div class=\"row\">")
        let ch = sort_choices()
        for k in 0..ch.len() { h.push("<button class=\"btn\" data-act=\"w-sort\" data-k=\"${k}\">${ch[k]}</button>") }
        h.push("</div>")
        return h
    } else if kind == "ir" {
        let ir = ir_steps()
        if !st.steps.active {
            let pool: Vec<u64> = []
            for i in 0..ir.len() { pool.push(i) }
            st.rng.shuffle(mut pool)
            st.steps = StepsW { active: true, pool: pool, got: [], msg: "" }
        }
        let done = st.steps.got.len() == ir.len()
        let h = "<h3>🎮 Put incident response in order</h3><p class=\"small muted\">Tap the phases from first to last. (The exam has drag-to-order questions just like this.)</p>
      <ol class=\"stepdone\">"
        for i in st.steps.got { h.push("<li>${ir[i]}</li>") }
        h.push("</ol>
      ")
        if done {
            h.push("<p class=\"okmsg\">✔ Perfect order. Contain before you eradicate.</p><button class=\"btn sm\" data-act=\"w-reset\">Again</button>")
        } else {
            h.push("<div class=\"row\">")
            for i in st.steps.pool {
                if !st.steps.got.contains(i) { h.push("<button class=\"btn\" data-act=\"w-step\" data-i=\"${i}\">${ir[i]}</button>") }
            }
            h.push("</div><p class=\"badmsg\">${st.steps.msg}</p>")
        }
        return h
    } else if kind == "ale" {
        if !st.ale.active { st.ale = AleW { active: true, av: 50000.0, ef: 40.0, aro: 0.5 } }
        let a = st.ale
        let sle = a.av * a.ef / 100.0
        let ale = sle * a.aro
        return "<h3>🧮 Risk calculator</h3><p class=\"small muted\">Change the numbers and watch the results. The calculator does the math; you learn which number goes where.</p>
      <div class=\"ale-grid\"><label>Asset value (AV)<input type=\"number\" min=\"0\" step=\"1000\" data-ale=\"av\" value=\"${js_num(a.av)}\"></label>
      <label>Exposure factor (EF, % lost per event)<input type=\"number\" min=\"0\" max=\"100\" data-ale=\"ef\" value=\"${js_num(a.ef)}\"></label>
      <label>Times per year (ARO)<input type=\"number\" min=\"0\" step=\"0.1\" data-ale=\"aro\" value=\"${js_num(a.aro)}\"></label></div>
      <p class=\"bitsum\">SLE = AV × EF = ${money(a.av)} × ${js_num(a.ef)}% = <b id=\"ale-sle\">${money(sle)}</b></p>
      <p class=\"bitsum\">ALE = SLE × ARO = ${money(sle)} × ${js_num(a.aro)} = <b id=\"ale-ale\">${money(ale)}</b> per year</p>
      <p class=\"small muted\">An ARO of 0.5 means once every two years. If a control costs less per year than the ALE it removes, it's usually worth buying.</p>"
    }
    ""
}

// ---------- home ----------

fn view_home(st: State) -> str {
    let counts: Vec<u64> = [0, 0, 0, 0, 0]
    for o in st.objs { let s = status(st, o.0); counts[s] += 1 }
    let path = study_path(st)
    let unchecked: Vec<u64> = []
    for d in domains() { if !dom_done(st, d.n) { unchecked.push(d.n) } }
    let any = any_diag(st)
    let h = ""
    if !any {
        h.push("<section class=\"hero\"><h2>Find what you're missing</h2><p>Start with a quick check-up, one domain at a time. It builds a map of the 28 exam topics so you only study what you actually need.</p>
       <div class=\"row\"><button class=\"btn amber\" data-act=\"diag-start\" data-d=\"1\">Start the check-up</button><a class=\"btn\" href=\"#learn\">Browse lessons</a></div><p class=\"pet-hint\">🦞 See the tiny lobster in the bottom corner? He’s yours. Every topic you turn green makes him bigger.</p></section>")
    } else {
        let title = if counts[4] == st.objs.len() { "Every topic mastered" } else if path.len() > 0 { "Your study path" } else if unchecked.len() > 0 { "Keep checking" } else { "Looking good" }
        h.push("<section class=\"hero\"><h2>${title}</h2>
       <p>${counts[4]} mastered · ${counts[3]} know it · <b>${counts[2]} shaky</b> · <b>${counts[1]} gaps</b>")
        if counts[0] > 0 { h.push(" · ${counts[0]} not checked") }
        h.push("</p>
       <div class=\"row\">")
        if path.len() > 0 { h.push("<a class=\"btn amber\" href=\"#learn/${path[0]}\">Study ${path[0]}: ${obj_name(st, path[0])}</a>") }
        else if unchecked.len() > 0 { h.push("<button class=\"btn amber\" data-act=\"diag-start\" data-d=\"${unchecked[0]}\">Check Domain ${unchecked[0]}</button>") }
        else { h.push("<a class=\"btn amber\" href=\"#learn\">Review lessons</a>") }
        h.push("<a class=\"btn\" href=\"#code\">Send my progress</a></div><p class=\"pet-hint\">🦞 Your lobster is a <b>${pet_stage(pet_score(st))}</b>. Tap him in the corner to see how he’s growing.</p></section>")
    }
    h.push("
    ")
    if path.len() > 0 {
        h.push("<div class=\"card\"><h3>Study these next, in this order</h3><p class=\"small muted\">Biggest gaps first, then the topics worth the most points on the exam.</p><ol class=\"pathlist\">")
        for k in 0..std.num.min(8, path.len()) {
            let o = path[k]
            let s = status(st, o)
            h.push("<li><a href=\"#learn/${o}\"><span class=\"badge s${s}\">${st_label(s)}</span> <b>${o}</b> ${obj_name(st, o)}</a></li>")
        }
        h.push("</ol>")
        if path.len() > 8 { h.push("<p class=\"small muted\">…and ${path.len() - 8} more on your map below.</p>") }
        h.push("</div>")
    }
    h.push("
    ")
    if unchecked.len() > 0 && any {
        h.push("<div class=\"card row\"><span>Not checked yet: ")
        for k in 0..unchecked.len() {
            if k > 0 { h.push(", ") }
            h.push("Domain ${unchecked[k]}")
        }
        h.push("</span><button class=\"btn sm primary\" data-act=\"diag-start\" data-d=\"${unchecked[0]}\" style=\"margin-left:auto\">Check Domain ${unchecked[0]}</button></div>")
    }
    h.push("
    <h3 style=\"margin:20px 0 6px\">My map</h3>
    ")
    for d in domains() {
        h.push("<h4 class=\"dom-h\">${d.n}.0 ${d.name} <span class=\"weight\">${d.w}% of exam</span></h4><div class=\"tiles\">")
        for o in st.objs { if dom_of(o.0) == d.n { h.push(chip(st, o.0)) } }
        h.push("</div>")
    }
    h.push("
    ${legend()}
    <div class=\"card\" style=\"margin-top:16px\"><h3>When your map is all green</h3><p>Take full timed practice exams in the <a href=\"secplus.html\">Security+ Practice Lab</a> to build speed. Aim for 85% or better before test day.</p></div>")
    h
}

// ---------- progress code ----------

fn view_code(st: State) -> str {
    "<section class=\"page-head\"><div class=\"eyebrow\">Progress</div><h2>Send my progress</h2><p>Type your name, copy your code and send it to your teacher. It shows which topics you've mastered and which still need work.</p></section>
    <div class=\"card\"><div class=\"row\"><input id=\"student-name\" type=\"text\" placeholder=\"First and last name\" value=\"${esc(st.name)}\" maxlength=\"40\"><button class=\"btn primary\" data-act=\"copy-code\">Copy my code</button></div>
    <pre class=\"codebox\" id=\"code-box\">${esc(make_code(st))}</pre><p class=\"small muted\">Paste it into an email, Google Classroom or a chat. Your teacher pastes it into their guide.</p></div>
    <div class=\"card\"><h3>Use a different computer?</h3><p class=\"small\">Paste your code here to bring your map with you.</p>
    <div class=\"row\"><input id=\"restore-code\" type=\"text\" placeholder=\"SX4|…\" style=\"flex:1\"><button class=\"btn\" data-act=\"restore\">Load my map</button></div><div id=\"restore-msg\" class=\"small muted\"></div></div>
    <div class=\"card\"><button class=\"btn ghost sm\" data-act=\"reset-all\">Reset my progress</button><div id=\"reset-confirm\" class=\"confirm\" hidden>This erases your check-up results and mastery on this browser. <div class=\"row\" style=\"margin-top:8px\"><button class=\"btn sm\" data-act=\"reset-yes\">Yes, erase it</button><button class=\"btn sm\" data-act=\"reset-no\">Cancel</button></div></div></div>"
}

fn view_tips() -> str {
    let h = "<section class=\"page-head\"><div class=\"eyebrow\">Test strategy</div><h2>How the exam asks questions</h2><p>The exam: up to 90 questions (multiple choice plus performance-based), 90 minutes, passing score 750 on a scale of 100–900.</p></section>
    <div class=\"tips\">"
    for t in tips() { h.push("<div class=\"card tip\"><h3>${t.0}</h3><div>${t.1}</div></div>") }
    h.push("</div>")
    h
}

// ---------- teacher guide ----------

struct Stu { name: str, s: Vec<u64>, bad: bool, raw: str }

fn lower_js(s: str) -> str {
    // JS toLowerCase for typical names: ASCII plus Latin-1 capitals
    let out = ""
    for c in s.chars() {
        let u: u32 = c
        if u < 128 { out.push(std.text.from_scalar(std.text.ascii_lower(u.to_u8()).to_u32())) }
        else if u >= 192 && u <= 222 && u != 215 { out.push(std.text.from_scalar(u + 32)) }
        else { out.push(std.text.from_scalar(u)) }
    }
    out
}

fn pri_score(uniq: Vec<Stu>, k: u64) -> u64 {
    let g: u64 = 0
    let sh: u64 = 0
    for s in uniq { if k < s.s.len() { if s.s[k] == 1 { g += 1 } else if s.s[k] == 2 { sh += 1 } } }
    g * 2 + sh
}

fn class_grid(st: State) -> str {
    let lines = st.class_text.split("\n")
    let studs: Vec<Stu> = []
    let bad: Vec<str> = []
    let nlines: u64 = 0
    // split(/\n+/) then filter includes SX4|
    let cur = ""
    let pieces: Vec<str> = []
    for l in lines {
        if l.len() == 0 { if cur.len() > 0 || pieces.len() > 0 { }; continue }
        pieces.push(l.clone())
    }
    for l in pieces {
        if !l.contains("SX4|") { continue }
        let p = parse_code(l)
        if p.bad { bad.push(p.raw) }
        else if p.ok { studs.push(Stu { name: p.name, s: p.s, bad: false, raw: "" }) }
    }
    // keep the last code per student name
    let uniq: Vec<Stu> = []
    for s in studs {
        let key = lower_js(s.name)
        let found = false
        for i in 0..uniq.len() {
            if lower_js(uniq[i].name) == key { uniq[i] = s.clone(); found = true }
        }
        if !found { uniq.push(s.clone()) }
    }
    // stable sort by name.localeCompare
    for i in 1..uniq.len() {
        let j = i
        while j > 0 {
            if locale_cmp(uniq[j - 1].name, uniq[j].name) == std.Ordering.Greater {
                let a = uniq[j - 1].clone()
                uniq[j - 1] = uniq[j].clone()
                uniq[j] = a
                j -= 1
            } else { break }
        }
    }
    if uniq.len() == 0 {
        if bad.len() > 0 { return "<p class=\"muted\">${bad.len()} code(s) didn't check out. Ask those students to copy their code again.</p>" }
        return "<p class=\"muted\">Paste student codes above to see the class map.</p>"
    }
    let h = ""
    if bad.len() > 0 {
        h.push("<p class=\"badmsg\">${bad.len()} code(s) were mistyped and skipped: ")
        for k in 0..bad.len() { if k > 0 { h.push("; ") }; h.push(esc(bad[k])) }
        h.push("</p>")
    }
    h.push("
    <h3>Class map (${uniq.len()} student${if uniq.len() > 1 { "s" } else { "" }})</h3>
    <div class=\"tbl-wrap\"><table class=\"cgrid\"><thead><tr><th>Student</th>")
    for o in st.objs { h.push("<th title=\"${o.1}\">${o.0}</th>") }
    h.push("<th>Gaps</th></tr></thead><tbody>
    ")
    for s in uniq {
        h.push("<tr><td class=\"nm\">${esc(s.name)}</td>")
        for k in 0..s.s.len() {
            let v = s.s[k]
            let cell = if st_short(v) == "?" { "" } else if v == 4 { "✓" } else { "" }
            let ok = if k < st.objs.len() { st.objs[k].0.clone() } else { "" }
            h.push("<td class=\"c s${v}\" title=\"${esc(s.name)} · ${ok} ${obj_name(st, ok)}: ${st_label(v)}\">${cell}</td>")
        }
        let needc: u64 = 0
        for v in s.s { if v == 1 || v == 2 { needc += 1 } }
        h.push("<td>${needc}</td></tr>")
    }
    h.push("
    <tr class=\"tot\"><td>Need help</td>")
    for k in 0..st.objs.len() {
        let c: u64 = 0
        for s in uniq { if k < s.s.len() && (s.s[k] == 1 || s.s[k] == 2) { c += 1 } }
        if c > 0 { h.push("<td>${c}</td>") } else { h.push("<td></td>") }
    }
    h.push("<td></td></tr></tbody></table></div>
    ${legend()}
    <h3 style=\"margin-top:18px\">Teach these first (whole class)</h3>
    ")
    // priority list
    let pri: Vec<u64> = []
    for k in 0..st.objs.len() {
        let c: u64 = 0
        for s in uniq { if k < s.s.len() && (s.s[k] == 1 || s.s[k] == 2) { c += 1 } }
        if c > 0 { pri.push(k) }
    }
    for i in 1..pri.len() {
        let j = i
        while j > 0 {
            if pri_score(uniq, pri[j - 1]) < pri_score(uniq, pri[j]) {
                let a = pri[j - 1]
                pri[j - 1] = pri[j]
                pri[j] = a
                j -= 1
            } else { break }
        }
    }
    if pri.len() > 0 {
        h.push("<div class=\"tbl-wrap\"><table><thead><tr><th>Objective</th><th>Gap</th><th>Shaky</th><th>Who</th></tr></thead><tbody>")
        for pi in 0..std.num.min(12, pri.len()) {
            let k = pri[pi]
            let g: u64 = 0
            let sh: u64 = 0
            let who: Vec<str> = []
            for s in uniq { if k < s.s.len() && s.s[k] == 1 { g += 1; who.push(esc(s.name)) } }
            for s in uniq { if k < s.s.len() && s.s[k] == 2 { sh += 1; who.push(esc(s.name)) } }
            let names = ""
            for w in 0..who.len() { if w > 0 { names.push(", ") }; names.push(who[w]) }
            let o = st.objs[k].0
            h.push("<tr><td><b>${o}</b> ${obj_name(st, o)}</td><td>${g}</td><td>${sh}</td><td class=\"small\">${names}</td></tr>")
        }
        h.push("</tbody></table></div>")
    } else { h.push("<p>No gaps or shaky topics in the codes you pasted. 🎉</p>") }
    h.push("
    <h3 style=\"margin-top:18px\">By student</h3>
    <div class=\"tbl-wrap\"><table><thead><tr><th>Student</th><th>Mastered</th><th>Needs work</th><th>Not checked</th></tr></thead><tbody>")
    for s in uniq {
        let m: u64 = 0
        let nc: u64 = 0
        let nw = ""
        for k in 0..s.s.len() {
            let v = s.s[k]
            if v == 4 { m += 1 }
            if v == 0 { nc += 1 }
            if (v == 1 || v == 2) && k < st.objs.len() {
                if nw.len() > 0 { nw.push(", ") }
                nw.push(st.objs[k].0)
            }
        }
        h.push("<tr><td>${esc(s.name)}</td><td>${m}/${st.objs.len()}</td><td class=\"small\">${if nw.len() > 0 { nw } else { "–" }}</td><td>${if nc > 0 { "${nc}" } else { "–" }}</td></tr>")
    }
    h.push("</tbody></table></div>")
    h
}

fn locale_cmp(a: str, b: str) -> std.Ordering {
    // Approximation of JS localeCompare default for names: case-insensitive primary, then case
    let la = lower_js(a)
    let lb = lower_js(b)
    let c = std.text.cmp(la, lb)
    if c != std.Ordering.Equal { return c }
    std.text.cmp(a, b)
}

fn view_teacher(st: State) -> str {
    if !st.teacher_ok {
        return "<section class=\"page-head\"><div class=\"eyebrow\">For teachers</div><h2>🔒 Teacher guide</h2><p>This section is for teachers. Enter the passcode to continue.</p></section>
    <div class=\"card\"><form id=\"lock-form\" class=\"row\"><input id=\"lock-pass\" type=\"password\" autocomplete=\"off\" placeholder=\"Passcode\"><button class=\"btn primary\" type=\"submit\">Unlock</button></form><div class=\"muted\" id=\"lock-msg\"></div></div>"
    }
    let h = "<section class=\"page-head\"><div class=\"eyebrow\">For teachers</div><h2>🍎 Teacher guide</h2><p>4-question check-up edition: the same exam-level questions and lessons as the Exam Level guide, but the check-up asks 4 questions per objective instead of 2, so the map is more accurate. Progress and codes (SX4) are kept separate from the other guides.</p></section>
  <div class=\"card\"><h3>Class gap map</h3><p class=\"small\">Students open <b>Send my progress</b>, type their name and copy their code. Paste all the codes below (one per line, any order; extra text around them is fine). The newest code for each name wins. Codes are saved in this browser only.</p>
    <textarea id=\"class-codes\" placeholder=\"SX4|Maria Gomez|1234…|k7\">${esc(st.class_text)}</textarea>
    <div class=\"row\" style=\"margin-top:8px\"><button class=\"btn primary\" data-act=\"class-show\">Show class map</button><button class=\"btn ghost sm\" data-act=\"class-clear\">Clear codes</button></div>
    <div id=\"class-out\" style=\"margin-top:14px\">${class_grid(st)}</div></div>
  <div class=\"card prose\">
    <h3>How it works</h3><ol>
      <li><b>Check-up:</b> 4 questions for each of the 28 objectives (112 total), done one domain at a time (10–30 minutes each). Every student gets the same questions, so results compare fairly. There's an \"I don't know\" button so students don't guess their way past gaps.</li>
      <li><b>Map:</b> each objective becomes <b>Gap</b> (0–1 of 4 right), <b>Shaky</b> (2 of 4) or <b>Knows it</b> (3–4 of 4).</li>
      <li><b>Study path:</b> students see their gaps first, then shaky topics, weighted toward domains worth more on the exam.</li>
      <li><b>Lessons:</b> plain-language teaching, key-term flip cards, exam traps, and three practice tools (sorting control types, ordering incident response, and a risk calculator for SLE/ALE).</li>
      <li><b>Mastery check:</b> every question for that objective (6–9) with explanations. 80% or more turns the tile green. Below 80% keeps it red or yellow.</li></ol>
    <h3>Suggested plan for students who failed</h3><ol>
      <li>Day 1: everyone does the check-up for all six domains and sends you their code.</li>
      <li>Paste the codes here. Teach the top 3–5 rows of <b>Teach these first</b> to the whole class.</li>
      <li>Students work their own study path. Collect new codes weekly to see progress.</li>
      <li>When a student's map is all green, they take timed practice exams in the Security+ Practice Lab (host <code>secplus.html</code> in the same folder and the link on the Home page works).</li></ol>
    <h3>Accuracy notes</h3><ul>
      <li>Lessons follow the public CompTIA Security+ SY0-701 exam objectives. All questions are original, not real exam items or CertMaster content. This edition uses a separate, harder question bank: longer scenarios, BEST/FIRST/MOST questions, and four same-topic answer choices of similar length.</li>
      <li>Objective names are shortened; the official wording is in CompTIA's objectives PDF.</li>
      <li>Four questions per objective is a solid screen, not a full test. The mastery check uses all 7 questions for that objective, so 4 of them will look familiar from the check-up.</li>
      <li>The real exam includes performance-based questions (matching, ordering, reading logs and rules). This guide's ordering game and scenario questions are practice for them, but it can't recreate every PBQ format.</li>
      <li>SY0-701 is scheduled to retire (English) on June 11, 2027; SY0-801 launched November 17, 2026. Check CompTIA's site for current dates before students book.</li>
      <li>Codes are a light check-sum, not real security. A student could hand-edit one.</li>
      <li>A printable PDF version of this guide comes with it, for students without reliable devices.</li></ul>
    <h3>Change passcode</h3><p>This lock keeps students out casually. It isn't real security.</p>
    <div class=\"row\"><input id=\"new-pass\" type=\"text\" autocomplete=\"off\" placeholder=\"New passcode\"><button class=\"btn primary\" data-act=\"make-pass\">Make line</button></div>
    <div id=\"pass-out\"></div>
    <p><button class=\"btn ghost sm\" data-act=\"lock-again\">Lock the guide again</button></p></div>"
    h
}

// ---------- lobster pet and celebrations ----------

fn pet_score(st: State) -> f64 {
    let sc: f64 = 0.0
    let sts = statuses(st)
    for v in sts { if v >= 3 { sc += 1.0 }; if v == 4 { sc += 0.5 } }
    for d in domains() {
        let all = true
        for k in 0..st.objs.len() { if dom_of(st.objs[k].0) == d.n && sts[k] < 3 { all = false } }
        if all { sc += 3.0 }
    }
    sc
}
fn pet_max(st: State) -> f64 { st.objs.len().to_f64() * 1.5 + domains().len().to_f64() * 3.0 }
fn pet_stage(sc: f64) -> str {
    let m = 28.0 * 1.5 + 5.0 * 3.0
    let r = sc / m
    if r >= 1.0 { "Legend" } else if r >= 0.8 { "Champion" } else if r >= 0.55 { "Bruiser" } else if r >= 0.35 { "Scrapper" } else if r >= 0.15 { "Juvenile" } else if r >= 0.0001 { "Hatchling" } else { "Speck" }
}
fn pet_info(st: State) -> str {
    let sts = statuses(st)
    let green: u64 = 0
    let mast: u64 = 0
    for v in sts { if v >= 3 { green += 1 }; if v == 4 { mast += 1 } }
    let doms: u64 = 0
    for d in domains() {
        let all = true
        for k in 0..st.objs.len() { if dom_of(st.objs[k].0) == d.n && sts[k] < 3 { all = false } }
        if all { doms += 1 }
    }
    let sc = pet_score(st)
    "<b>Your lobster: ${pet_stage(sc)}</b><br>${green}/${st.objs.len()} topics green · ${mast} mastered · ${doms}/${domains().len()} domains conquered<br><span class=\"muted\">He grows with every topic you turn green, grows more when you master it, and gets a big boost for each domain you conquer.</span>"
}

fn check_celebrate(mut st: State, before: Vec<u64>, quiz_passed: str) {
    let after = statuses(st)
    let grew = pet_score(st) > (if st.has_pet_last { st.pet_last } else { 0.0 })
    let pet = if grew { " <span class=\"cele-pet\">🦞 Your lobster grew: he’s a <b>${pet_stage(pet_score(st))}</b> now.</span>" } else { "" }
    let all_before = true
    let all_after = true
    for v in before { if v < 3 { all_before = false } }
    for v in after { if v < 3 { all_after = false } }
    if all_after && !all_before {
        st.r.cele_level = 3
        st.r.cele_title = "SECURITY+ MAP: ALL GREEN"
        st.r.cele_sub = "Every one of the 28 objectives is mastered or known. You've conquered the whole exam outline. Time for full practice exams.${pet}"
        return
    }
    for d in domains() {
        let ga = true
        let gb = true
        for k in 0..st.objs.len() {
            if dom_of(st.objs[k].0) == d.n {
                if after[k] < 3 { ga = false }
                if before[k] < 3 { gb = false }
            }
        }
        if ga && !gb {
            st.r.cele_level = 2
            st.r.cele_title = "DOMAIN ${d.n} CONQUERED"
            st.r.cele_sub = "${d.name} is all green. That's ${d.w}% of the exam locked down.${pet}"
            return
        }
    }
    if quiz_passed.len() > 0 {
        st.r.cele_level = 1
        st.r.cele_title = "OBJECTIVE MASTERED"
        st.r.cele_sub = "${quiz_passed} ${obj_name(st, quiz_passed)} is green on your map.${pet}"
    }
}

// ---------- saved progress ----------

fn save(mut st: State) { st.save_pending = true }

fn json_num(x: f64) -> str { js_num(x) }

// Serialize S the way JS JSON.stringify does for this shape.
fn state_json(st: State) -> str {
    let b = std.bytes.Bytes.new()
    b.push_str("{\"name\":")
    std.json.push_str(mut b, st.name)
    b.push_str(",\"diag\":{")
    for i in 0..st.diag_k.len() {
        if i > 0 { b.push_str(",") }
        std.json.push_str(mut b, st.diag_k[i])
        b.push_str(":${st.diag_v[i]}")
    }
    b.push_str("},\"quiz\":{")
    for i in 0..st.quiz_k.len() {
        if i > 0 { b.push_str(",") }
        std.json.push_str(mut b, st.quiz_k[i])
        b.push_str(":${st.quiz_v[i]}")
    }
    b.push_str("},\"read\":{}")
    if st.has_pet_last { b.push_str(",\"petLast\":${json_num(st.pet_last)}") }
    b.push_str("}")
    std.text.from_utf8_lossy(b.view_of())
}

fn load_state(mut st: State, raw: str) {
    if raw.len() == 0 { return }
    let c = std.json.Cursor.new(std.bytes.of_str(raw).view_of())
    if (c.opt_str("name") catch { _ => .None }) is .Some(n) { st.name = n }
    if (c.opt_field("diag") catch { _ => .None }) is .Some(d) {
        let dd = d
        let f = dd.next_field() catch { _ => .None }
        while f is .Some(fl) {
            let v = fl.value.as_i64() catch { _ => -1 }
            if v >= 0 { diag_set(mut st, fl.key_str() catch { _ => "" }, v) }
            f = dd.next_field() catch { _ => .None }
        }
    }
    if (c.opt_field("quiz") catch { _ => .None }) is .Some(d) {
        let dd = d
        let f = dd.next_field() catch { _ => .None }
        while f is .Some(fl) {
            let v = fl.value.as_i64() catch { _ => -1 }
            if v >= 0 { quiz_set(mut st, fl.key_str() catch { _ => "" }, v) }
            f = dd.next_field() catch { _ => .None }
        }
    }
    if (c.opt_f64("petLast") catch { _ => .None }) is .Some(p) { st.pet_last = p; st.has_pet_last = true }
}

// ---------- header, nav, router ----------

fn render_header(st: State) -> str {
    let c: Vec<u64> = [0, 0, 0, 0, 0]
    for o in st.objs { let s = status(st, o.0); c[s] += 1 }
    "<span class=\"hdr-stat\"><span class=\"dot s4\"></span><b>${c[4]}</b><span class=\"hide-sm\"> mastered</span></span><span class=\"hdr-stat\"><span class=\"dot s1\"></span><b>${c[1] + c[2]}</b><span class=\"hide-sm\"> to study</span></span>"
}

fn nav_item(st: State, href: str, icon: str, label: str, extra: str) -> str {
    let h = if st.hash.len() > 0 { "#${st.hash}" } else { "#home" }
    let cur = h == href || (href == "#learn" && h.starts_with("#learn/"))
    "<a href=\"${href}\" class=\"nav-item${if cur { " cur" } else { "" }}\"><span class=\"ni-icon\">${icon}</span><span>${label}</span>${extra}</a>"
}

fn render_nav(st: State) -> str {
    let p = study_path(st).len()
    let h = nav_item(st, "#home", "🗺", "My study path", if p > 0 { "<span class=\"ni-badge\">${p}</span>" } else { "" })
    h.push(nav_item(st, "#checkup", "🩺", "Check-up", if any_diag(st) { "" } else { "<span class=\"ni-badge\">start</span>" }))
    h.push(nav_item(st, "#learn", "📘", "All lessons", ""))
    h.push("<div class=\"nav-sec\">Domains</div>")
    for d in domains() {
        let first = ""
        let cnt: u64 = 0
        let m: u64 = 0
        for o in st.objs {
            if dom_of(o.0) == d.n {
                if cnt == 0 { first = o.0.clone() }
                cnt += 1
                if status(st, o.0) == 4 { m += 1 }
            }
        }
        h.push(nav_item(st, "#learn/${first}", "${d.n}", d.name, "<span class=\"ni-prog\">${m}/${cnt}</span>"))
    }
    h.push("<div class=\"nav-sec\">More</div>")
    h.push(nav_item(st, "#tips", "🧭", "How the exam asks", ""))
    h.push(nav_item(st, "#code", "📤", "Send my progress", ""))
    h.push(nav_item(st, "#teacher", if st.teacher_ok { "🍎" } else { "🔒" }, "Teacher guide", ""))
    h
}

fn route(mut st: State) {
    let h = if st.hash.len() > 0 { st.hash.clone() } else { "home" }
    let html = ""
    let lesson = h.starts_with("learn/")
    if lesson {
        let o = h[6..h.len()].clone()
        if st.qz.active && st.qz.o != o { st.qz = empty_quiz() }
        st.sort = SortW { active: false, order: [], i: 0, right: 0, last: "" }
        st.steps = StepsW { active: false, pool: [], got: [], msg: "" }
        st.ale = AleW { active: false, av: 0.0, ef: 0.0, aro: 0.0 }
        html = view_lesson(st, o)
    } else if h == "checkup" { html = view_checkup(st) }
    else if h == "learn" { html = view_learn_index(st) }
    else if h == "code" { html = view_code(st) }
    else if h == "tips" { html = view_tips() }
    else if h == "teacher" { html = view_teacher(st) }
    else { html = view_home(st) }
    if h != "checkup" && st.d.active { st.d = empty_diag() }
    st.r.main = html
    st.r.has_main = true
    if lesson {
        let o = h[6..h.len()].clone()
        st.r.widget = widget_html(mut st, o)
        st.r.has_widget = true
    }
    st.r.nav = render_nav(st)
    st.r.hdr = render_header(st)
    st.r.pet = true
}

// ---------- events ----------
// ops: 0 init/route (payload hash), 1 hashchange, 2 diag-start, 3 diag-quit, 4 diag-pick,
// 5 qz-start, 6 qz-pick, 7 qz-next, 8 w-sort, 9 w-step, 10 w-reset, 11 copy-code, 12 restore,
// 13 reset-yes, 14 class-show, 15 class-clear, 16 make-pass, 17 lock-again, 18 lock submit,
// 19 ale change, 20 click on a #checkup link, 21 pet rendered (payload = nothing), 22 pet info request

fn hash_of(st: State) -> str { if st.hash.len() > 0 { st.hash.clone() } else { "home" } }

fn event(mut st: State, op: u32, a: i64, payload: str) {
    if op == 0 || op == 1 {
        st.hash = payload.clone()
        route(mut st)
        if op == 1 { st.r.scroll = "top" }
        return
    }
    if op == 2 { start_diag(mut st, a.to_u64()); return }
    if op == 3 { st.d = empty_diag(); route(mut st); return }
    if op == 4 {
        if !st.d.active || st.d.i >= st.d.ids.len() { return }
        let id = st.d.ids[st.d.i].clone()
        st.d.ans_ids.push(id)
        st.d.ans_vals.push(a)
        st.d.i += 1
        if st.d.i >= st.d.ids.len() { finish_diag(mut st) } else { route(mut st); st.r.scroll = "top" }
        return
    }
    if op == 5 {
        let ids = qs_for(st, payload)
        shuffle_str(mut st, mut ids)
        let q = empty_quiz()
        q.active = true
        q.o = payload.clone()
        q.picked = -2
        for id in ids {
            let order: Vec<u64> = [0, 1, 2, 3]
            st.rng.shuffle(mut order)
            q.ord_ids.push(id.clone())
            q.ord_vals.push(order)
        }
        q.ids = ids
        st.qz = q
        st.r.quiz = quiz_html(st, payload)
        st.r.has_quiz = true
        st.r.scroll = "quiz"
        return
    }
    if op == 6 {
        if !st.qz.active || st.qz.picked != -2 { return }
        st.qz.picked = a
        if a == 0 { st.qz.right += 1 }
        st.r.quiz = quiz_html(st, st.qz.o.clone())
        st.r.has_quiz = true
        return
    }
    if op == 7 {
        if !st.qz.active { return }
        st.qz.i += 1
        st.qz.picked = -2
        if st.qz.i >= st.qz.ids.len() {
            let before = statuses(st)
            let pct = std.f64.round(100.0 * st.qz.right.to_f64() / st.qz.ids.len().to_f64()).to_i64()
            let o = st.qz.o.clone()
            let prev = quiz_get(st, o)
            quiz_set(mut st, o.clone(), if prev > pct { prev } else { pct })
            save(mut st)
            route(mut st)
            st.r.scroll = "keep-quiz"
            if pct >= 80 { check_celebrate(mut st, before, o) }
        } else {
            st.r.quiz = quiz_html(st, st.qz.o.clone())
            st.r.has_quiz = true
        }
        return
    }
    if op == 8 {
        let h = hash_of(st)
        if !h.starts_with("learn/") || !st.sort.active { return }
        let o = h[6..h.len()].clone()
        let items = sort_items()
        if st.sort.i >= items.len() { return }
        let ans = items[st.sort.order[st.sort.i]].1
        let k = a.to_u64()
        if k == ans { st.sort.last = "✔ right"; st.sort.right += 1 } else { st.sort.last = "✖ that one is ${sort_choices()[ans]}" }
        st.sort.i += 1
        st.r.widget = widget_html(mut st, o)
        st.r.has_widget = true
        return
    }
    if op == 9 {
        let h = hash_of(st)
        if !h.starts_with("learn/") || !st.steps.active { return }
        let o = h[6..h.len()].clone()
        let i = a.to_u64()
        if i == st.steps.got.len() { st.steps.got.push(i); st.steps.msg = "" }
        else { st.steps.msg = "Not yet: \"${ir_steps()[i]}\" comes later. What has to happen first?" }
        st.r.widget = widget_html(mut st, o)
        st.r.has_widget = true
        return
    }
    if op == 10 {
        let h = hash_of(st)
        if !h.starts_with("learn/") { return }
        let o = h[6..h.len()].clone()
        st.sort = SortW { active: false, order: [], i: 0, right: 0, last: "" }
        st.steps = StepsW { active: false, pool: [], got: [], msg: "" }
        st.ale = AleW { active: false, av: 0.0, ef: 0.0, aro: 0.0 }
        st.r.widget = widget_html(mut st, o)
        st.r.has_widget = true
        return
    }
    if op == 11 {
        st.name = js_trim(payload)
        save(mut st)
        let c = make_code(st)
        st.r.code_box = c.clone()
        st.r.has_code_box = true
        if st.name.len() == 0 { st.r.toast = "Add your name first so your teacher knows it's you."; st.r.has_toast = true }
        st.r.clip = c
        st.r.has_clip = true
        return
    }
    if op == 12 {
        let p = parse_code(payload)
        if !p.ok {
            st.r.restore_msg = "That code didn't check out. Copy it again exactly."
            st.r.has_restore_msg = true
            return
        }
        st.name = p.name
        st.diag_k = []
        st.diag_v = []
        st.quiz_k = []
        st.quiz_v = []
        for k in 0..std.num.min(p.s.len(), st.objs.len()) {
            let v = p.s[k]
            let ob = st.objs[k].0.clone()
            if v >= 1 && v <= 3 { diag_set(mut st, ob, v.to_i64() - 1) }
            if v == 4 { quiz_set(mut st, ob, 100) }
        }
        save(mut st)
        route(mut st)
        st.r.toast = "Map loaded."
        st.r.has_toast = true
        return
    }
    if op == 13 {
        let pl = st.pet_last
        let hp = st.has_pet_last
        st.name = ""
        st.diag_k = []
        st.diag_v = []
        st.quiz_k = []
        st.quiz_v = []
        // JS defaultState() drops petLast
        st.pet_last = pl
        st.has_pet_last = hp
        st.has_pet_last = false
        save(mut st)
        st.qz = empty_quiz()
        st.d = empty_diag()
        route(mut st)
        st.r.toast = "Progress reset."
        st.r.has_toast = true
        return
    }
    if op == 14 {
        st.class_text = payload.clone()
        st.r.ls_class = payload.clone()
        st.r.has_ls_class = true
        st.r.class_out = class_grid(st)
        st.r.has_class_out = true
        return
    }
    if op == 15 {
        st.class_text = ""
        st.r.ls_class = ""
        st.r.has_ls_class = true
        st.r.class_out = class_grid(st)
        st.r.has_class_out = true
        return
    }
    if op == 16 {
        let p = js_trim(payload)
        if count_utf16(p) < 4 { st.r.pass_out = "<p class=\"muted\">Use at least 4 characters.</p>"; st.r.has_pass_out = true; return }
        let line = "const TEACHER_PASS_HASH = \"${pass_hash(p)}\";"
        st.r.pass_out = "<p>Open <code>secplus-study-exam.html</code> in a text editor, find the line that starts with <code>const TEACHER_PASS_HASH</code>, and replace it with:</p><pre class=\"passline\">${esc(line)}</pre><p class=\"muted\">Save, then re-upload the file to your site.</p>"
        st.r.has_pass_out = true
        return
    }
    if op == 17 {
        st.teacher_ok = false
        st.r.ss_teacher = ""
        st.r.has_ss_teacher = true
        route(mut st)
        return
    }
    if op == 18 {
        if pass_hash(payload) == "0ki66v81xnitna" {
            st.teacher_ok = true
            st.r.ss_teacher = "0ki66v81xnitna"
            st.r.has_ss_teacher = true
            route(mut st)
        } else { st.r.lock_fail = true }
        return
    }
    if op == 19 {
        // payload: key \n value
        if !st.ale.active { return }
        let parts = payload.split("\n")
        if parts.len() < 2 { return }
        let k = parts[0]
        let v = std.num.parse_f64(js_trim(parts[1])) ?? 0.0
        if v < 0.0 || v != v { v = 0.0 }
        if k == "ef" && v > 100.0 { v = 100.0 }
        if k == "av" { st.ale.av = v } else if k == "ef" { st.ale.ef = v } else if k == "aro" { st.ale.aro = v }
        let h = hash_of(st)
        if h.starts_with("learn/") {
            st.r.widget = widget_html(mut st, h[6..h.len()].clone())
            st.r.has_widget = true
        }
        return
    }
    if op == 20 {
        // click on a[href="#checkup"]: payload = current hash
        if st.d.active && st.d.done {
            st.d = empty_diag()
            if payload == "#checkup" { route(mut st); st.r.scroll = "top"; st.r.prevent = true }
        }
        return
    }
}

// pet info after render: returns score etc. Separate export.
fn pet_json(mut st: State) -> str {
    let sc = pet_score(st)
    let grew = st.has_pet_last && sc > st.pet_last
    let toast = ""
    if grew {
        let before = pet_stage(st.pet_last)
        let now = pet_stage(sc)
        toast = if now != before { "🦞 Your lobster grew into a ${now}!" } else { "🦞 Your lobster grew!" }
    }
    if !st.has_pet_last || st.pet_last != sc { st.pet_last = sc; st.has_pet_last = true; save(mut st) }
    let b = std.bytes.Bytes.new()
    b.push_str("{\"score\":${js_num(sc)},\"max\":${js_num(pet_max(st))},\"stage\":\"${pet_stage(sc)}\",\"grew\":${grew},\"toast\":")
    std.json.push_str(mut b, toast)
    b.push_str(",\"info\":")
    std.json.push_str(mut b, pet_info(st))
    b.push_str("}")
    std.text.from_utf8_lossy(b.view_of())
}

fn reply_json(st: State) -> str {
    let r = st.r
    let b = std.bytes.Bytes.new()
    b.push_str("{")
    b.push_str("\"hasMain\":${r.has_main},\"main\":")
    std.json.push_str(mut b, r.main)
    b.push_str(",\"nav\":")
    std.json.push_str(mut b, r.nav)
    b.push_str(",\"hdr\":")
    std.json.push_str(mut b, r.hdr)
    b.push_str(",\"hasWidget\":${r.has_widget},\"widget\":")
    std.json.push_str(mut b, r.widget)
    b.push_str(",\"hasQuiz\":${r.has_quiz},\"quiz\":")
    std.json.push_str(mut b, r.quiz)
    b.push_str(",\"hasClassOut\":${r.has_class_out},\"classOut\":")
    std.json.push_str(mut b, r.class_out)
    b.push_str(",\"hasCodeBox\":${r.has_code_box},\"codeBox\":")
    std.json.push_str(mut b, r.code_box)
    b.push_str(",\"hasRestoreMsg\":${r.has_restore_msg},\"restoreMsg\":")
    std.json.push_str(mut b, r.restore_msg)
    b.push_str(",\"hasPassOut\":${r.has_pass_out},\"passOut\":")
    std.json.push_str(mut b, r.pass_out)
    b.push_str(",\"lockFail\":${r.lock_fail},\"hasToast\":${r.has_toast},\"toast\":")
    std.json.push_str(mut b, r.toast)
    b.push_str(",\"hasHash\":${r.has_hash},\"hash\":")
    std.json.push_str(mut b, r.hash)
    b.push_str(",\"scroll\":")
    std.json.push_str(mut b, r.scroll)
    b.push_str(",\"hasSave\":${r.has_save},\"save\":")
    std.json.push_str(mut b, r.save)
    b.push_str(",\"hasLsClass\":${r.has_ls_class},\"lsClass\":")
    std.json.push_str(mut b, r.ls_class)
    b.push_str(",\"hasSsTeacher\":${r.has_ss_teacher},\"ssTeacher\":")
    std.json.push_str(mut b, r.ss_teacher)
    b.push_str(",\"celeLevel\":${r.cele_level},\"celeTitle\":")
    std.json.push_str(mut b, r.cele_title)
    b.push_str(",\"celeSub\":")
    std.json.push_str(mut b, r.cele_sub)
    b.push_str(",\"pet\":${r.pet},\"hasClip\":${r.has_clip},\"clip\":")
    std.json.push_str(mut b, r.clip)
    b.push_str(",\"prevent\":${r.prevent}}")
    std.text.from_utf8_lossy(b.view_of())
}

// ---------- exports ----------

@export("gf_new")
pub fn gf_new(seed: u64, saved: [u8], class_text: [u8], teacher: u32) -> u64 {
    let s = State {
        bank: bank(), lessons: lessons(), objs: obj_list(),
        name: "", diag_k: [], diag_v: [], quiz_k: [], quiz_v: [], pet_last: 0.0, has_pet_last: false, save_pending: false,
        d: empty_diag(), qz: empty_quiz(),
        sort: SortW { active: false, order: [], i: 0, right: 0, last: "" },
        steps: StepsW { active: false, pool: [], got: [], msg: "" },
        ale: AleW { active: false, av: 0.0, ef: 0.0, aro: 0.0 },
        teacher_ok: teacher == 1, class_text: std.text.from_utf8_lossy(class_text), hash: "",
        rng: std.rand.seeded(seed), r: empty_reply(), out: "",
    }
    match std.hot.try_box_new(s) {
        .Ok(h) => {
            let raw = std.text.from_utf8_lossy(saved)
            let _ = std.hot.try_with_box_mut(h, { mut st: State => load_state(mut st, raw) })
            h
        },
        .Err(_) => 0,
    }
}

@export("gf_event")
pub fn gf_event(h: u64, op: u32, a: i64, payload: [u8]) -> u64 {
    let p = std.text.from_utf8_lossy(payload)
    let r = std.hot.try_with_box_mut(h, { mut st: State =>
        st.r = empty_reply()
        st.save_pending = false
        event(mut st, op, a, p)
        if st.save_pending { st.r.save = state_json(st); st.r.has_save = true }
        st.out = reply_json(st)
        st.out.len
    })
    r ?? 0
}

@export("gf_pet")
pub fn gf_pet(h: u64) -> u64 {
    let r = std.hot.try_with_box_mut(h, { mut st: State =>
        st.save_pending = false
        let p = pet_json(mut st)
        if st.save_pending {
            // append saved state for the glue
            let sj = state_json(st)
            let b = std.bytes.Bytes.new()
            b.push_str(p[0..p.len() - 1])
            b.push_str(",\"save\":")
            std.json.push_str(mut b, sj)
            b.push_str("}")
            st.out = std.text.from_utf8_lossy(b.view_of())
        } else {
            st.out = "${p[0..p.len() - 1]},\"save\":null}"
        }
        st.out.len
    })
    r ?? 0
}

@export("gf_copy")
pub fn gf_copy(h: u64, mut out: [u8]) -> u64 {
    let r = std.hot.try_with_box(h, { st: State =>
        let b = std.bytes.of_str(st.out)
        if b.len() > out.len() { return b.len() }
        for i in 0..b.len() { out[i] = b[i] }
        b.len()
    })
    r ?? 0
}

pub fn main() {}
namespace gap

fn bank() -> Vec<BQ> {
    let v: Vec<BQ> = []
    v.push(BQ { id: "h1", o: "1.1", text: "A hospital can't install endpoint agents on an MRI workstation because the vendor would void its certification. The security team instead places the workstation on its own VLAN that only allows traffic to the imaging server. How should this control be classified?", opts: ["Technical, compensating", "Technical, preventive", "Operational, compensating", "Managerial, corrective"], why: "It's done by technology (a VLAN and ACLs) and it substitutes for the control that couldn't be used (the agent). That makes it compensating. Preventive is tempting, but the key clue is that it replaces a control that isn't possible." })
    v.push(BQ { id: "h2", o: "1.1", text: "After an audit, a company requires managers to review and sign off on each employee's access rights every quarter. Which pairing BEST describes this control?", opts: ["Managerial, detective", "Operational, preventive", "Technical, detective", "Managerial, directive"], why: "Access reviews are a management oversight activity that finds inappropriate access after it exists, so managerial and detective. It isn't directive because it doesn't tell users what to do; it checks what already happened." })
    v.push(BQ { id: "h3", o: "1.1", text: "A data center posts a guard at the loading dock who checks delivery paperwork against the day's schedule and turns away unscheduled trucks. What is the PRIMARY control type?", opts: ["Preventive", "Deterrent", "Detective", "Directive"], why: "Turning away unscheduled trucks stops the event from happening. A guard also deters, but the action described is blocking entry." })
    v.push(BQ { id: "h4", o: "1.1", text: "Which of the following is an example of a corrective control?", opts: ["Restoring a defaced server from a clean image", "Reviewing web server logs every morning for anomalies", "Placing a web application firewall in front of it", "Adding a legal warning banner to the login page"], why: "Corrective controls restore systems after an incident. Log review is detective, a WAF is preventive, and a banner is deterrent." })
    v.push(BQ { id: "h5", o: "1.1", text: "A company's acceptable use policy states that personal cloud storage may not be used for company files. Which control category and type is the policy itself?", opts: ["Managerial, directive", "Operational, preventive", "Technical, directive", "Managerial, deterrent"], why: "A written policy is a managerial control that directs behavior. A CASB rule that blocks the uploads would be technical and preventive." })
    v.push(BQ { id: "h6", o: "1.1", text: "Motion-activated floodlights are installed around a fenced equipment yard. Which control type BEST describes the lights?", opts: ["Deterrent", "Detective", "Preventive", "Compensating"], why: "Lighting discourages intruders by making them visible. A motion sensor that alerts staff would be detective; the light itself mainly deters." })
    v.push(BQ { id: "h7", o: "1.1", text: "An organization runs quarterly phishing simulations and assigns training to employees who click. In which control category does the simulation program fall?", opts: ["Operational", "Managerial", "Technical", "Physical"], why: "Security awareness activities performed by people day to day are operational controls, even though a tool sends the emails." })
    v.push(BQ { id: "h8", o: "1.2", text: "In a zero trust design, which component evaluates the user's identity, device posture and threat intelligence to make the allow-or-deny decision, before another component configures the session?", opts: ["Policy engine", "Policy administrator", "Policy enforcement point", "Implicit trust zone"], why: "The policy engine makes the decision. The policy administrator acts on it by setting up or tearing down the session, and the enforcement point is where traffic is actually allowed or blocked." })
    v.push(BQ { id: "h9", o: "1.2", text: "A security team plants a fake file named Q3_payroll_export.xlsx on a file server and alerts on any attempt to open it. What is this?", opts: ["Honeyfile", "Honeytoken", "Honeypot", "Honeynet"], why: "A decoy file is a honeyfile. A honeytoken is fake data like a credential or record placed inside real systems; a honeypot is a decoy system; a honeynet is a network of them." })
    v.push(BQ { id: "h10", o: "1.2", text: "A company compares its current security controls with the requirements of a framework it wants to adopt and produces a list of missing items. What is this activity?", opts: ["Gap analysis", "Risk assessment", "Penetration test", "Business impact analysis"], why: "Gap analysis compares the current state with a desired state. A risk assessment looks at threats and likelihood, not framework coverage." })
    v.push(BQ { id: "h11", o: "1.2", text: "Visitors must pass through a door, wait while it locks behind them, and show a badge before a second door opens. What physical control is this?", opts: ["Access control vestibule", "Bollards", "Turnstile with badge reader", "Fencing with a guard post"], why: "Two interlocking doors that create a small holding area form an access control vestibule (formerly called a mantrap). It stops tailgating." })
    v.push(BQ { id: "h12", o: "1.2", text: "Which sensor type would BEST detect a person walking through a dark, climate-controlled server room without being affected by warm airflow from equipment?", opts: ["Microwave", "Infrared", "Pressure", "Ultrasonic"], why: "Microwave sensors detect motion by reflected signals and aren't fooled by heat changes. Infrared sensors detect heat and can false-alarm near warm exhaust." })
    v.push(BQ { id: "h13", o: "1.2", text: "A user approves a large wire transfer in a banking app that records a digital signature tied to her private key. Later she claims she never approved it. Which concept lets the bank prove otherwise?", opts: ["Non-repudiation", "Integrity", "Authentication", "Accounting"], why: "Non-repudiation means the user can't deny the action, because only her private key could have produced the signature. Integrity proves the data wasn't changed but not who did it." })
    v.push(BQ { id: "h14", o: "1.2", text: "In zero trust, reducing the threat scope by limiting each user to only the resources required for the current task is MOST closely related to which principle?", opts: ["Policy-driven least privilege", "Adaptive identity verification", "Implicit trust zones", "Defense in depth layering"], why: "Threat scope reduction is achieved by granting the minimum access through policy. Adaptive identity changes requirements based on context, which is related but not the same thing." })
    v.push(BQ { id: "h15", o: "1.3", text: "A change to the firewall rule base is approved. During the maintenance window, the engineer finds that the change breaks a payment application that wasn't listed in the request. What should have identified this BEFORE approval?", opts: ["Impact analysis", "Backout plan", "Version control", "Maintenance window"], why: "Impact analysis identifies affected systems and dependencies before approval. A backout plan helps recover after the problem; it doesn't predict it." })
    v.push(BQ { id: "h16", o: "1.3", text: "A server patch requires the database service to restart. The application that uses the database doesn't reconnect automatically. Which change management consideration does this illustrate?", opts: ["Dependencies", "Legacy applications", "Allow lists", "Ownership"], why: "The application depends on the database. Restarting one affects the other, so dependencies must be documented and planned for." })
    v.push(BQ { id: "h17", o: "1.3", text: "Which element of a change request describes exactly how to restore the system to its previous state if the change fails?", opts: ["Backout plan", "Test results", "Standard operating procedure", "Impact analysis"], why: "A backout plan (rollback) is the step-by-step return to the prior state." })
    v.push(BQ { id: "h18", o: "1.3", text: "Network diagrams were updated after a change, but the older version is still on the team's shared drive and a technician used it during an outage. What would BEST prevent this?", opts: ["Version control for documentation", "A longer maintenance window", "Additional stakeholder approval", "A stricter deny list"], why: "Version control ensures everyone uses the current document and older versions are clearly marked." })
    v.push(BQ { id: "h19", o: "1.3", text: "The change advisory board asks who will be accountable for a proposed change and who should be told before it happens. Which two concepts are they addressing?", opts: ["Ownership and stakeholders", "Approval and test results", "Dependencies and downtime", "Allow lists and restricted activities"], why: "The owner is accountable for the change; stakeholders are those affected who must be informed or consulted." })
    v.push(BQ { id: "h20", o: "1.3", text: "A team schedules a change for Sunday at 2 a.m. because it requires a service restart that will make the website unavailable. Which consideration drove the timing?", opts: ["Downtime", "Legacy application support", "Version control", "Ownership"], why: "The restart causes downtime, so it's scheduled in a low-impact maintenance window." })
    v.push(BQ { id: "h21", o: "1.3", text: "An application can't be upgraded because it only runs on an operating system the vendor no longer supports, and changes to its server have broken it before. How does this MOST affect change management?", opts: ["Changes near it need extra testing and a backout plan", "The application can simply be added to the allow list", "The change can skip approval because it's urgent", "Ownership should move to the security team"], why: "Legacy applications are fragile and often unsupported, so changes around them need careful testing and backout plans." })
    v.push(BQ { id: "h22", o: "1.4", text: "A company wants to store credit card numbers so that its application can process refunds, but a database breach must not reveal real card numbers. The real numbers are kept in a separate secured vault. Which technique is this?", opts: ["Tokenization", "Data masking", "Hashing", "Steganography"], why: "Tokenization replaces data with a token that maps to the real value in a separate vault, so the value can be retrieved for refunds. Hashing can't be reversed; masking only hides characters on display." })
    v.push(BQ { id: "h23", o: "1.4", text: "A browser needs to check whether a website's certificate has been revoked in real time without downloading a full list. What does it use?", opts: ["OCSP", "CRL", "CSR", "Key escrow"], why: "Online Certificate Status Protocol checks one certificate's status in real time. A CRL is a downloaded list of revoked certificates." })
    v.push(BQ { id: "h24", o: "1.4", text: "Passwords in a database are stored as hashes, but an attacker uses precomputed rainbow tables to crack many at once. What would have made this attack MUCH harder?", opts: ["Salting each password before hashing", "Encrypting the whole database with AES", "Using a longer RSA key for the server", "Storing the hash table inside an HSM"], why: "A unique salt per password makes precomputed tables useless. Encrypting the database doesn't help once the attacker has the hashes." })
    v.push(BQ { id: "h25", o: "1.4", text: "Which device is designed to generate and store cryptographic keys for many servers in a data center and perform crypto operations without exposing the keys?", opts: ["Hardware security module (HSM)", "Trusted Platform Module (TPM)", "Secure enclave", "Key management system (KMS)"], why: "An HSM is a dedicated, often network-attached appliance for many systems. A TPM is a chip in one computer; a secure enclave is a protected area in a processor; a KMS is software that manages keys, often backed by an HSM." })
    v.push(BQ { id: "h26", o: "1.4", text: "A laptop is stolen. Which encryption level would protect the operating system, swap file and every user file if the drive is removed and read in another computer?", opts: ["Full-disk encryption", "File-level encryption", "Database encryption", "Transport encryption"], why: "Full-disk encryption covers everything on the drive, including the OS and temporary files." })
    v.push(BQ { id: "h27", o: "1.4", text: "Two parties need to agree on a shared symmetric key over an untrusted network without ever sending the key itself. Which method is used?", opts: ["Diffie-Hellman key exchange", "SHA-256 hashing", "Digital signature with RSA", "Key stretching with PBKDF2"], why: "Diffie-Hellman lets two parties derive the same secret without transmitting it." })
    v.push(BQ { id: "h28", o: "1.4", text: "A company needs one certificate that works for www.example.com, mail.example.com and shop.example.com, and expects to add more subdomains later. Which certificate type fits BEST?", opts: ["Wildcard certificate", "Self-signed certificate", "Single-domain certificate", "Code-signing certificate"], why: "A wildcard (*.example.com) covers any first-level subdomain, including future ones." })
    v.push(BQ { id: "h29", o: "2.1", text: "An attacker group spends months quietly inside a defense contractor's network, uses custom malware never seen before, and steals design documents without demanding money. Which actor is MOST likely?", opts: ["Nation-state", "Organized crime", "Hacktivist", "Unskilled attacker"], why: "Long-term stealth, custom tools and espionage (not money) point to a nation-state. Organized crime is usually financially motivated." })
    v.push(BQ { id: "h30", o: "2.1", text: "Employees in the marketing department started using an unapproved online file-sharing service to send large videos to clients. What does this represent?", opts: ["Shadow IT", "Insider threat", "Supply chain attack", "Hacktivism"], why: "Shadow IT is technology used without IT's approval. It's a risk, but the employees aren't acting maliciously as an insider threat would." })
    v.push(BQ { id: "h31", o: "2.1", text: "A group defaces a chemical company's website with a message protesting its environmental record and posts stolen emails publicly. What is the MOST likely motivation?", opts: ["Political beliefs", "Financial gain", "Espionage for a state", "Revenge on a manager"], why: "This is hacktivism, driven by political or philosophical beliefs." })
    v.push(BQ { id: "h32", o: "2.1", text: "A ransomware gang uses affiliates, a help desk for victims, and rents out its tools. Which attributes BEST describe this actor?", opts: ["External, well funded, money-driven", "Internal, low sophistication, revenge", "External, low resources, ethical motives", "Internal, high resources, espionage"], why: "Organized crime is external, well funded and run like a business for money." })
    v.push(BQ { id: "h33", o: "2.1", text: "A recently demoted system administrator deletes backup jobs before leaving the company. Which actor type and motivation fit BEST?", opts: ["Insider threat, revenge", "Unskilled attacker, disruption", "Organized crime, financial gain", "Nation-state, service disruption"], why: "An insider with legitimate access acting out of a grievance." })
    v.push(BQ { id: "h34", o: "2.1", text: "An attacker with little skill downloads a ready-made DDoS tool and attacks a school's website. Which actor type is this?", opts: ["Unskilled attacker", "Hacktivist group", "Shadow IT user", "Insider threat"], why: "Using pre-made tools without much skill describes an unskilled attacker (often called a script kiddie)." })
    v.push(BQ { id: "h35", o: "2.1", text: "Which threat actor is MOST likely to target a power grid operator to cause physical disruption during a geopolitical conflict?", opts: ["Nation-state", "Organized crime", "Unskilled attacker", "Shadow IT"], why: "Disrupting critical infrastructure for geopolitical goals is typical of nation-state actors, who have the resources and motive." })
    v.push(BQ { id: "h36", o: "2.2", text: "Employees receive an email that appears to come from the CFO, from a look-alike domain, asking accounts payable to change a vendor's bank account before Friday's payment. No link or attachment is included. What is this?", opts: ["Business email compromise", "Watering hole attack", "Typosquatting campaign", "Whaling with malware"], why: "BEC uses impersonation of executives or vendors to redirect payments, often with no malware at all." })
    v.push(BQ { id: "h37", o: "2.2", text: "Attackers compromise an industry forum that engineers at a target company visit regularly, so the engineers' browsers are infected when they read it. What attack is this?", opts: ["Watering hole", "Pharming", "Brand impersonation", "Pretexting"], why: "A watering hole attack infects a site the targets are known to visit." })
    v.push(BQ { id: "h38", o: "2.2", text: "A caller claims to be from the company's IT vendor, mentions the name of the help desk manager, and says he needs a user's MFA code to finish a scheduled upgrade. Which technique is the caller relying on MOST?", opts: ["Pretexting", "Typosquatting", "Watering hole", "Disinformation"], why: "Pretexting creates a believable story (a scheduled upgrade, a real manager's name) to get information. The channel makes it vishing as well." })
    v.push(BQ { id: "h39", o: "2.2", text: "A company buys network switches through a reseller. Investigators later find the switches shipped with modified firmware. Which vector is this?", opts: ["Supply chain", "Removable media", "Open service port", "Unsupported system"], why: "The compromise was introduced somewhere in the supply chain before delivery." })
    v.push(BQ { id: "h40", o: "2.2", text: "Which is the BEST example of an agentless vulnerable-software vector?", opts: ["A flawed web app reached by any browser", "A desktop VPN client with an unpatched bug", "A browser extension installed on every laptop", "An outdated endpoint agent on each PC"], why: "Agentless means no client software is installed by the user; the vulnerable service is reached directly. The others are client-based." })
    v.push(BQ { id: "h41", o: "2.2", text: "Users report text messages saying their package is held and linking to a page asking for a card number to pay a fee. What is this?", opts: ["Smishing", "Vishing", "Business email compromise", "Watering hole"], why: "Phishing through SMS text messages is smishing." })
    v.push(BQ { id: "h42", o: "2.2", text: "An attacker registers examp1e.com (with the number 1) to catch users who mistype example.com. What is this called?", opts: ["Typosquatting", "Pharming", "Domain hijacking", "Watering hole"], why: "Typosquatting relies on common typing mistakes and look-alike characters." })
    v.push(BQ { id: "h43", o: "2.3", text: "A program checks that a user has permission to a file, and then a moment later opens it. An attacker swaps the file for a link to a protected file in between. What vulnerability is this?", opts: ["TOC/TOU race condition", "Buffer overflow", "Memory injection", "Directory traversal"], why: "The gap between checking and using is a TOC/TOU race condition." })
    v.push(BQ { id: "h44", o: "2.3", text: "In a cloud environment, an attacker escapes a virtual machine and runs commands on the hypervisor that hosts other customers' VMs. What is this?", opts: ["VM escape", "Resource reuse", "Privilege escalation in a container", "Side loading"], why: "Breaking out of a guest VM to the hypervisor is VM escape." })
    v.push(BQ { id: "h45", o: "2.3", text: "A form field accepts a user's name. An attacker enters text that ends a SQL statement early and adds OR 1=1. Which control would have BEST prevented it?", opts: ["Parameterized queries", "Full-disk encryption on the database", "A shorter session timeout", "Code signing of the web application"], why: "SQL injection is stopped by parameterized queries (prepared statements) and validating input." })
    v.push(BQ { id: "h46", o: "2.3", text: "A user posts a comment containing a script on a support forum, and the script runs in the browsers of everyone who views the comment. What is this?", opts: ["Stored cross-site scripting", "Reflected cross-site scripting", "Cross-site request forgery", "SQL injection"], why: "The script is saved on the server and served to every viewer, which makes it stored (persistent) XSS." })
    v.push(BQ { id: "h47", o: "2.3", text: "An employee installs an app on a company phone from a website instead of the official app store, bypassing the store's review. What is this called?", opts: ["Side loading", "Jailbreaking", "Rooting", "Malicious update"], why: "Installing apps from outside the official store is side loading. Jailbreaking removes OS restrictions and often enables it, but isn't the same thing." })
    v.push(BQ { id: "h48", o: "2.3", text: "A vendor's software update server is compromised, and customers automatically install a signed update that contains a backdoor. What vulnerability type is this?", opts: ["Malicious update", "Zero-day", "Misconfiguration", "Legacy hardware"], why: "A legitimate update channel delivering malicious code is a malicious update (a supply chain issue)." })
    v.push(BQ { id: "h49", o: "2.3", text: "Attackers exploit a flaw in a widely used library that the vendor doesn't know about and that has no patch yet. What is this?", opts: ["Zero-day", "End-of-life software", "Misconfiguration", "Resource reuse"], why: "A zero-day is unknown to the vendor and has no fix." })
    v.push(BQ { id: "h50", o: "2.4", text: "The SIEM shows one account signing in from Ohio and, 20 minutes later, from Singapore. Neither location uses a VPN. Which indicator is this?", opts: ["Impossible travel", "Concurrent session usage", "Account lockout", "Out-of-cycle logging"], why: "The two locations are too far apart for the time between sign-ins." })
    v.push(BQ { id: "h51", o: "2.4", text: "An attacker tries the password Winter2026! against 4,000 accounts, once each, to avoid lockouts. What attack is this?", opts: ["Password spraying", "Brute force", "Credential replay", "Dictionary attack against one account"], why: "Spraying uses one or a few common passwords across many accounts." })
    v.push(BQ { id: "h52", o: "2.4", text: "Malware hides its files and processes from the operating system's own tools by modifying the kernel. What type of malware is this?", opts: ["Rootkit", "Logic bomb", "Worm", "Keylogger"], why: "Rootkits hide at a low level, often in the kernel, to avoid detection." })
    v.push(BQ { id: "h53", o: "2.4", text: "Attackers send small DNS queries with a forged source IP to open resolvers, which reply with much larger responses to the victim. What is this?", opts: ["Amplified reflected DDoS", "DNS cache poisoning", "On-path interception", "Domain hijacking"], why: "Spoofing the victim's address (reflection) and getting larger replies (amplification) is an amplified reflected DDoS." })
    v.push(BQ { id: "h54", o: "2.4", text: "A web request contains ../../../../etc/passwd in a file parameter. What attack is being attempted?", opts: ["Directory traversal", "Cross-site scripting", "Buffer overflow", "Command injection"], why: "../ sequences try to move up the directory tree to read files outside the web root." })
    v.push(BQ { id: "h55", o: "2.4", text: "An attacker forces a client and server to negotiate an older, weaker version of TLS so the traffic can be broken. What is this?", opts: ["Downgrade attack", "Birthday attack", "Replay attack", "Collision attack"], why: "Forcing weaker protocol versions is a downgrade attack." })
    v.push(BQ { id: "h56", o: "2.4", text: "A domain controller keeps running normally, but its security log shows no entries between 1:00 and 3:00 a.m. on three nights, and the audit policy was briefly changed each time. What is this MOST likely?", opts: ["Missing logs from an attacker covering tracks", "Out-of-cycle logging from a scheduled task", "Resource exhaustion on the server", "Normal log rotation"], why: "Gaps plus temporary audit policy changes on a running server point to deliberate log tampering." })
    v.push(BQ { id: "h57", o: "2.5", text: "Only approved applications should be able to run on point-of-sale terminals, even if malware is copied onto them. Which mitigation fits BEST?", opts: ["Application allow list", "Host-based firewall", "Full-disk encryption", "Patching"], why: "An allow list blocks anything not explicitly approved from running." })
    v.push(BQ { id: "h58", o: "2.5", text: "A breach on the guest Wi-Fi should never be able to reach the payroll servers. Which mitigation directly addresses this?", opts: ["Segmentation", "Least privilege", "Decommissioning", "Configuration enforcement"], why: "Separating networks so one can't reach the other is segmentation." })
    v.push(BQ { id: "h59", o: "2.5", text: "A workstation shows signs of active malware. The team wants to stop it from spreading while keeping its memory for forensics. What should they do FIRST?", opts: ["Isolate it from the network", "Reimage the workstation now", "Power it off immediately", "Run a full antivirus scan"], why: "Isolation contains the threat without destroying volatile evidence. Powering off loses memory; reimaging destroys evidence." })
    v.push(BQ { id: "h60", o: "2.5", text: "A server still runs Telnet and FTP, though only SSH is needed for management. Which hardening step applies?", opts: ["Disable unneeded services", "Install a host-based IPS", "Change the default passwords", "Encrypt the data at rest"], why: "Turning off services you don't use shrinks the attack surface." })
    v.push(BQ { id: "h61", o: "2.5", text: "Which tool monitors endpoints for suspicious behavior, records activity for investigation, and can automatically isolate a compromised host?", opts: ["EDR", "Host-based firewall", "Antivirus with signatures only", "File integrity monitor"], why: "Endpoint detection and response watches behavior, keeps telemetry and can respond." })
    v.push(BQ { id: "h62", o: "2.5", text: "Old servers that held customer data are being retired. Which mitigation ensures they no longer pose a risk?", opts: ["Decommission and sanitize them", "Isolate them on a separate VLAN", "Patch them one last time", "Add them to the allow list"], why: "Proper decommissioning removes the systems and sanitizes their data." })
    v.push(BQ { id: "h63", o: "2.5", text: "Group Policy is used to force screen locks and disable USB storage on every workstation, and changes users make are reset automatically. What is this?", opts: ["Configuration enforcement", "Network segmentation", "Continuous monitoring", "Application allow listing"], why: "Automatically applying and re-applying required settings is configuration enforcement." })
    v.push(BQ { id: "h64", o: "3.1", text: "In an IaaS deployment, who is responsible for patching the guest operating system on virtual machines?", opts: ["The customer", "The cloud provider", "Shared equally between both", "The hypervisor vendor"], why: "In IaaS the provider secures the physical hardware and hypervisor; the customer manages the OS and above." })
    v.push(BQ { id: "h65", o: "3.1", text: "A company runs code as small functions triggered by events, with no servers to manage, and pays only when the code runs. What model is this?", opts: ["Serverless", "Microservices on virtual machines", "Containerization", "Infrastructure as code"], why: "Serverless (function as a service) runs event-triggered code without managing servers." })
    v.push(BQ { id: "h66", o: "3.1", text: "A water treatment plant's control systems must never be reachable from the internet or the corporate network. Which architecture fits BEST?", opts: ["Air-gapped network", "Logical segmentation with VLANs", "Software-defined networking", "Hybrid cloud"], why: "Physical isolation (air gap) is the strongest separation for critical ICS/SCADA." })
    v.push(BQ { id: "h67", o: "3.1", text: "A factory installs smart sensors whose firmware can't be updated by the customer and whose vendor has stopped releasing fixes. Which mitigation is MOST practical?", opts: ["Isolate them on their own segment", "Install EDR agents on each sensor", "Patch the sensors every month", "Enable full-disk encryption on them"], why: "When devices can't be patched or run agents, segmentation limits who can reach them." })
    v.push(BQ { id: "h68", o: "3.1", text: "An application is split into many small services that communicate through APIs, so one service can be updated without redeploying the whole app. What is this architecture?", opts: ["Microservices", "Monolithic application", "Serverless functions", "Containerized monolith"], why: "Microservices break an app into independent, API-connected services." })
    v.push(BQ { id: "h69", o: "3.1", text: "Network and server configurations are defined in template files and deployed automatically, so every environment is built the same way. What is this?", opts: ["Infrastructure as code", "Software-defined networking", "Containerization", "Virtualization"], why: "IaC defines infrastructure in code for repeatable deployment." })
    v.push(BQ { id: "h70", o: "3.1", text: "A system that controls an assembly-line robot must respond within strict time limits. What type of operating system is this?", opts: ["Real-time OS", "General-purpose server OS", "Type 1 hypervisor", "Container runtime"], why: "An RTOS guarantees responses within defined time limits." })
    v.push(BQ { id: "h71", o: "3.2", text: "A company places an IPS between the internet router and the firewall. If the IPS fails, all traffic must stop rather than pass uninspected. Which setting is required?", opts: ["Fail-closed", "Fail-open", "Passive monitoring mode", "Tap/monitor placement"], why: "Fail-closed blocks traffic when the device fails, favoring security over availability." })
    v.push(BQ { id: "h72", o: "3.2", text: "Administrators must connect to servers in a protected network only through one hardened, monitored server. What is this server called?", opts: ["Jump server", "Proxy server", "Load balancer", "Screened host"], why: "A jump server (jump box) is a controlled gateway for admin access." })
    v.push(BQ { id: "h73", o: "3.2", text: "Which firewall type inspects HTTP requests specifically to block attacks like SQL injection and cross-site scripting against a web app?", opts: ["Web application firewall (WAF)", "Layer 4 stateful firewall", "Unified threat management appliance", "Host-based firewall"], why: "A WAF works at layer 7 and is built to protect web applications." })
    v.push(BQ { id: "h74", o: "3.2", text: "An IDS is connected to a network tap so it sees a copy of the traffic but can't block anything. How is it deployed?", opts: ["Passive, out of band", "Active, inline", "Fail-closed, inline", "Active, out of band"], why: "Receiving a copy from a tap is passive monitoring; it can alert but not block." })
    v.push(BQ { id: "h75", o: "3.2", text: "Before a switch port allows a laptop onto the network, the laptop must authenticate with credentials checked by a RADIUS server. Which technology is this?", opts: ["802.1X with EAP", "Port security with MAC limits", "SD-WAN", "IPsec transport mode"], why: "802.1X port-based authentication uses EAP and usually RADIUS." })
    v.push(BQ { id: "h76", o: "3.2", text: "A remote worker's VPN should protect all traffic between her laptop and headquarters, including the original IP headers. Which IPsec mode is used for this kind of tunnel?", opts: ["Tunnel mode", "Transport mode", "AH only", "Split tunnel"], why: "Tunnel mode encrypts the entire original packet, including headers, and adds a new header." })
    v.push(BQ { id: "h77", o: "3.2", text: "A company with many branches wants cloud-delivered security (secure web gateway, CASB, ZTNA) combined with SD-WAN, managed from one place. What is this?", opts: ["SASE", "UTM", "NGFW", "VPN concentrator"], why: "Secure access service edge combines networking and cloud security services." })
    v.push(BQ { id: "h78", o: "3.3", text: "A customer service rep should see only the last four digits of a customer's card number, while the full number stays in the database. Which method fits BEST?", opts: ["Data masking", "Tokenization", "Hashing", "Encryption at rest"], why: "Masking hides part of the data when displayed. The underlying value isn't changed." })
    v.push(BQ { id: "h79", o: "3.3", text: "Data is being processed in a server's RAM while an application calculates payroll. Which data state is this?", opts: ["In use", "At rest", "In transit", "Archived"], why: "Data being actively processed in memory is in use." })
    v.push(BQ { id: "h80", o: "3.3", text: "A European company's customer data must stay within the EU because of local law, even when stored with a global cloud provider. Which concept is this?", opts: ["Data sovereignty", "Data masking", "Data classification", "Data retention"], why: "Data sovereignty means data is subject to the laws of the country where it's stored." })
    v.push(BQ { id: "h81", o: "3.3", text: "A company's secret recipe gives it a competitive edge and is not patented. How is this data BEST categorized?", opts: ["Trade secret", "Regulated data", "Public data", "Legal information"], why: "Valuable confidential business information that's kept secret is a trade secret." })
    v.push(BQ { id: "h82", o: "3.3", text: "Which method can confirm that a downloaded file wasn't changed, but can't be reversed to recover the original data?", opts: ["Hashing", "Encryption", "Tokenization", "Obfuscation"], why: "Hashes are one-way and are used to check integrity." })
    v.push(BQ { id: "h83", o: "3.3", text: "An HR file lists employees' home addresses and Social Security numbers. It isn't regulated by HIPAA or PCI. Under a public/private/sensitive/confidential scheme, which label fits BEST for data about individuals?", opts: ["Private", "Public", "Critical", "Trade secret"], why: "Personal information about individuals is private data. Critical describes data vital to operations; trade secret is business information." })
    v.push(BQ { id: "h84", o: "3.3", text: "Files on a laptop are protected by encryption, but a manager also wants to block access to the files when the laptop is outside the country. Which method adds this?", opts: ["Geographic restrictions", "Data masking", "Tokenization", "Segmentation"], why: "Geographic restrictions (geofencing) limit access based on location." })
    v.push(BQ { id: "h85", o: "3.4", text: "A company needs to recover from a regional disaster within hours with near-current data, and accepts the high cost. Which recovery site fits?", opts: ["Hot site in a different region", "Warm site in the same city", "Cold site in a different region", "Hot site in the same building"], why: "A hot site provides fast recovery, and geographic dispersion keeps one disaster from hitting both sites." })
    v.push(BQ { id: "h86", o: "3.4", text: "Which backup approach captures the exact state of a virtual machine at a point in time and can be restored in minutes?", opts: ["Snapshot", "Journaling", "Off-site tape", "Differential backup"], why: "Snapshots capture a VM's state at a moment for quick rollback." })
    v.push(BQ { id: "h87", o: "3.4", text: "Two web servers both actively handle requests, and if one fails the other carries all traffic. Which concept is this?", opts: ["Active-active load balancing", "Active-passive clustering", "Platform diversity", "Journaling"], why: "Active-active load balancing gives both performance and availability." })
    v.push(BQ { id: "h88", o: "3.4", text: "During a test, the team runs the backup system alongside production with real transactions to confirm both produce the same results, without switching users over. Which test is this?", opts: ["Parallel processing", "Tabletop exercise", "Failover test", "Simulation"], why: "Parallel processing runs both systems at the same time and compares results." })
    v.push(BQ { id: "h89", o: "3.4", text: "A company runs critical workloads on two different cloud providers so an outage at one doesn't stop operations. What is this called?", opts: ["Multi-cloud", "Platform diversity on one provider", "Hybrid cloud", "Cold site"], why: "Using more than one cloud provider is multi-cloud." })
    v.push(BQ { id: "h90", o: "3.4", text: "A data center's UPS keeps servers running for 15 minutes during an outage. What is needed to keep them running during a two-day outage?", opts: ["A generator", "A larger PDU", "Dual network cards", "More snapshots"], why: "Generators provide long-term power; the UPS bridges the gap until the generator starts." })
    v.push(BQ { id: "h91", o: "3.4", text: "Which plan focuses on keeping essential business functions running during and after a major disruption, not just restoring IT?", opts: ["Continuity of operations plan", "Incident response plan", "Disaster recovery runbook", "Backup rotation schedule"], why: "COOP keeps essential functions going during a disruption." })
    v.push(BQ { id: "h92", o: "4.1", text: "A company buys phones, chooses the model, enrolls them in MDM and allows employees to install personal apps and use them on weekends. Which deployment model is this?", opts: ["COPE", "CYOD", "BYOD", "COBO"], why: "Corporate-owned, personally enabled: the company owns and picks the device, but personal use is allowed. In CYOD the employee chooses from an approved list; COBO forbids personal use." })
    v.push(BQ { id: "h93", o: "4.1", text: "A web app's session cookie is stolen through an XSS flaw and replayed by the attacker. Which cookie attribute would MOST directly have kept the injected script from reading it?", opts: ["HttpOnly", "Secure", "SameSite=Strict", "Domain scoping"], why: "HttpOnly hides the cookie from JavaScript. Secure only forces HTTPS, SameSite limits cross-site sending (CSRF), and domain scoping limits which hosts receive it. None of those stop a same-site script from reading it." })
    v.push(BQ { id: "h94", o: "4.1", text: "A development team wants to find flaws such as unsanitized input reaching a database call before any build is deployed to a test server. Which technique fits BEST?", opts: ["Static code analysis", "Dynamic application testing", "Fuzzing the API endpoints", "Running the build in a sandbox"], why: "Static analysis reviews code without running it, so it works before deployment. Dynamic testing, fuzzing and sandboxing all need a running build." })
    v.push(BQ { id: "h95", o: "4.1", text: "After a site survey, a heat map shows strong coverage in the warehouse but weak signal in the shipping office, where users keep dropping off. What is the BEST next step?", opts: ["Add or move an AP to cover the office", "Switch the warehouse SSID to WPA3-Enterprise", "Increase every access point to maximum power", "Hide the SSID so fewer clients connect"], why: "The heat map shows a coverage gap, so fix coverage there. Raising all power causes co-channel interference, and the security changes don't fix signal strength." })
    v.push(BQ { id: "h96", o: "4.1", text: "A company deploys 300 switches. Six months later, audits find inconsistent SSH settings across them. Which step of the secure baseline process was MOST likely neglected?", opts: ["Maintain", "Establish", "Deploy", "Procure"], why: "The baseline existed and was deployed; it drifted because it wasn't maintained and monitored." })
    v.push(BQ { id: "h97", o: "4.1", text: "A hospital's Wi-Fi must give each clinician individual credentials, revoke a single user without changing everyone's settings, and use the strongest current protocol. Which configuration fits?", opts: ["WPA3-Enterprise with 802.1X and RADIUS", "WPA3-Personal with SAE and a 30-character key", "WPA2-Enterprise with TKIP", "WPA3-Personal with a separate SSID per department"], why: "Per-user credentials and single-user revocation need Enterprise mode (802.1X/RADIUS). Personal mode uses a shared key; TKIP is outdated." })
    v.push(BQ { id: "h98", o: "4.1", text: "An organization distributes an internal desktop app. Users report that the operating system warns the app came from an unknown publisher and may have been altered. What would BEST fix this?", opts: ["Signing it with a code-signing certificate", "Running static analysis on the source code", "Distributing the app only over HTTPS links", "Installing the app inside a sandbox"], why: "Code signing proves the publisher and integrity, which removes the warning. HTTPS protects the download but doesn't sign the file." })
    v.push(BQ { id: "h99", o: "4.2", text: "A company is retiring SSDs that held patient records and plans to donate the laptops. Which method BEST sanitizes the drives while keeping them usable?", opts: ["Cryptographic erase", "Degaussing each drive", "Quick-formatting each drive", "One zero-fill pass with a shredder tool"], why: "Crypto erase destroys the encryption key, making SSD data unrecoverable while keeping the drive usable. Degaussing doesn't work on SSDs, a quick format leaves the data, and overwrite tools miss SSD spare blocks because of wear leveling." })
    v.push(BQ { id: "h100", o: "4.2", text: "An auditor asks the company to prove that 200 hard drives sent to a recycler were actually destroyed. What document should the company produce?", opts: ["Certificate of destruction", "Chain of custody form", "Asset disposal policy", "Data retention schedule log"], why: "The recycler's certificate of destruction proves it happened. A chain of custody tracks handling but doesn't prove destruction; a policy shows intent, not action." })
    v.push(BQ { id: "h101", o: "4.2", text: "A security team discovers that nobody approved patches for a database server because no department considered it theirs. Which asset management gap is this?", opts: ["No assigned ownership", "Incomplete enumeration", "Missing classification", "Improper procurement"], why: "Without an owner, nobody is accountable for decisions such as patching." })
    v.push(BQ { id: "h102", o: "4.2", text: "A network scan finds devices that aren't in the CMDB. Which activity discovered them, and what should follow?", opts: ["Enumeration; then update the inventory", "Classification; then label the data on them", "Procurement; then return them to the vendor", "Sanitization; then wipe them clean"], why: "Enumeration discovers assets; the inventory must then be corrected and owners assigned." })
    v.push(BQ { id: "h103", o: "4.2", text: "Before buying a new security appliance, a team checks the vendor's patch history, support end dates and whether the product has had critical CVEs. Which phase is this?", opts: ["Acquisition/procurement", "Monitoring/asset tracking", "Assignment/accounting", "Disposal/decommissioning"], why: "Security review belongs in acquisition, before the purchase." })
    v.push(BQ { id: "h104", o: "4.2", text: "Legal says invoices must be kept seven years. An admin wants to delete old ones to free storage. Which consideration should win?", opts: ["Data retention requirements", "Storage cost optimization", "Data minimization", "Media sanitization standards"], why: "Retention requirements are legal obligations, which override storage savings." })
    v.push(BQ { id: "h105", o: "4.2", text: "Which approach would MOST quickly reveal that a laptop assigned to a terminated employee was never returned?", opts: ["Comparing assignments to HR offboarding records", "Running a vulnerability scan on the network", "Reviewing firewall logs for the laptop's IP", "Checking the certificate of destruction list"], why: "Comparing assignments to offboarding records exposes unreturned assets." })
    v.push(BQ { id: "h106", o: "4.3", text: "A vulnerability scan shows no issues on a server, but a pen tester later exploits a known flaw on it. What did the scan produce?", opts: ["False negative", "False positive", "True negative", "True positive"], why: "The scan missed a real vulnerability: a false negative." })
    v.push(BQ { id: "h107", o: "4.3", text: "Two findings both score CVSS 8.1. One is on a public payment API; the other is on an isolated lab system with no sensitive data. How should they be prioritized?", opts: ["The payment API first, because of its exposure", "Both at the same time, since the scores match", "The lab system first, since it's quicker to fix", "Whichever CVE was published first"], why: "Base scores match, but exposure and asset value (environmental factors) raise the payment API's real risk." })
    v.push(BQ { id: "h108", o: "4.3", text: "A patch for a critical flaw breaks a legacy manufacturing app. Management formally approves running unpatched for 60 days with the system isolated and extra logging. What is this?", opts: ["A formal exception with compensating controls", "Risk transference through cyber insurance", "Risk avoidance by retiring the application", "Remediation by patching on schedule"], why: "A documented exception with compensating controls (isolation, monitoring) is the right response." })
    v.push(BQ { id: "h109", o: "4.3", text: "After patching 40 servers, what is the BEST way to confirm the remediation worked?", opts: ["Rescan and compare with earlier results", "Review the change tickets for approval", "Check the vendor's release notes again", "Ask each server owner to confirm it"], why: "Validation means verifying technically, by rescanning." })
    v.push(BQ { id: "h110", o: "4.3", text: "Which scan type would MOST reduce false positives when checking patch levels on Windows servers?", opts: ["Credentialed scan", "Non-credentialed scan", "External perimeter scan", "Passive network scan"], why: "Logging in lets the scanner read actual installed versions instead of guessing from banners." })
    v.push(BQ { id: "h111", o: "4.3", text: "A company's developers use hundreds of open-source libraries. Which practice would alert them when one of those libraries gets a new CVE?", opts: ["Package monitoring", "Static analysis of their own code", "A public bug bounty program", "Annual penetration testing"], why: "Package monitoring tracks third-party dependencies against vulnerability databases." })
    v.push(BQ { id: "h112", o: "4.3", text: "A regional hospital wants threat intelligence shared by other hospitals about attacks targeting healthcare. Which source fits BEST?", opts: ["An industry ISAC", "An open-source threat feed", "A dark web monitoring service", "The CVE database"], why: "Information Sharing and Analysis Centers share sector-specific intelligence." })
    v.push(BQ { id: "h113", o: "4.4", text: "A SIEM rule fires hundreds of times a day for a nightly backup job, and analysts have started ignoring the rule entirely. What is the BEST action?", opts: ["Tune the rule to exclude the known backup activity", "Raise the rule's severity so it stands out", "Archive the alerts automatically after 24 hours", "Quarantine the backup server until reviewed"], why: "Tuning removes known false positives so real alerts get attention. Raising severity or archiving makes alert fatigue worse." })
    v.push(BQ { id: "h114", o: "4.4", text: "A team must check 500 servers against CIS benchmarks automatically and share results in a standard format with an auditor. What should it use?", opts: ["SCAP-based scanning", "NetFlow analysis", "SNMP trap collection", "SIEM log aggregation"], why: "SCAP standardizes configuration checks and result reporting against benchmarks." })
    v.push(BQ { id: "h115", o: "4.4", text: "An analyst must find out which internal hosts sent the most data to one external IP over the past week. Packet captures weren't running. What is the BEST data source?", opts: ["NetFlow records", "Firewall rule configuration", "SNMP interface counters", "DNS server logs"], why: "Flow records show who talked to whom and how much. SNMP counters show totals per interface, not per conversation." })
    v.push(BQ { id: "h116", o: "4.4", text: "A DLP system flags an email containing 300 credit card numbers leaving the company. Which response would BEST limit damage while allowing review?", opts: ["Quarantine it for review", "Archive the message for later", "Tune the DLP rule right away", "Add it to the monthly report"], why: "Quarantine holds the message so it doesn't leave while someone checks it." })
    v.push(BQ { id: "h117", o: "4.4", text: "A company wants to monitor network printers and badge readers that can't run software. Which approach fits?", opts: ["Agentless monitoring", "Agent-based EDR on each device", "Host-based IPS on each device", "File integrity monitoring agents"], why: "Devices that can't run agents are monitored agentlessly." })
    v.push(BQ { id: "h118", o: "4.4", text: "Logs from 30 firewalls, 200 servers and two cloud platforms must be searched together to trace one attack. Which activity makes this possible?", opts: ["Log aggregation", "Alert tuning", "Log archiving to tape", "Vulnerability scanning"], why: "Aggregation centralizes logs for correlation." })
    v.push(BQ { id: "h119", o: "4.4", text: "After remediating a malware alert, the analyst rescans the host and watches it for 48 hours. Which step of alert response is this?", opts: ["Validation", "Quarantine", "Reporting", "Archiving"], why: "Validation confirms the remediation worked." })
    v.push(BQ { id: "h120", o: "4.5", text: "Spoofed emails from the company's domain keep reaching customers. SPF and DKIM are configured, but receiving servers still deliver failing messages. What should be added?", opts: ["DMARC with a reject policy", "A second SPF record for backup servers", "DNSSEC signing on the domain", "An MX record for the email gateway"], why: "DMARC tells receivers what to do when SPF/DKIM fail. A second SPF record is invalid, and DNSSEC protects DNS answers, not sender policy." })
    v.push(BQ { id: "h121", o: "4.5", text: "Which email security control adds a cryptographic signature to outgoing messages so receivers can verify they weren't altered in transit?", opts: ["DKIM", "SPF", "DMARC", "S/MIME on the gateway only"], why: "DKIM signs messages at the domain level. SPF checks the sending IP; DMARC sets the policy." })
    v.push(BQ { id: "h122", o: "4.5", text: "A user who normally accesses 20 files a day suddenly opens 4,000 files on a file share at 2 a.m. No malware is detected. Which capability is BEST suited to flag this?", opts: ["User behavior analytics", "File integrity monitoring", "Signature-based IDS", "DNS filtering"], why: "UBA spots deviations from a user's normal behavior. FIM watches for file changes, not unusual reading." })
    v.push(BQ { id: "h123", o: "4.5", text: "IoT cameras and guest devices that can't run agents keep trying to contact known malicious domains. Which control would protect them all with the least effort?", opts: ["DNS filtering at the network level", "Agent-based web filtering", "Endpoint detection and response", "Host-based firewalls"], why: "DNS filtering works for every device without installing software." })
    v.push(BQ { id: "h124", o: "4.5", text: "Contractors' laptops must be checked for current patches and antivirus before connecting, and failing devices go to a remediation network. What provides this?", opts: ["NAC with posture checks", "Port security with sticky MACs", "802.1Q VLAN tagging on ports", "A web application firewall"], why: "NAC checks device health and assigns network access based on it." })
    v.push(BQ { id: "h125", o: "4.5", text: "A firewall rule list has, in order: (1) allow any to web server port 443, (2) deny 10.0.5.0/24 to web server, (3) implicit deny. Users in 10.0.5.0/24 can still reach the site. Why?", opts: ["Rule 1 matches first, so rule 2 is never reached", "The implicit deny overrides rule 2", "Rule 2 needs a port number to work", "Firewalls process deny rules after allow rules"], why: "Rules are processed top-down and stop at the first match." })
    v.push(BQ { id: "h126", o: "4.5", text: "On Linux servers, a team wants mandatory policies that confine each service to only the files and ports it needs, even if the service is compromised as root. What should be used?", opts: ["SELinux", "Group Policy", "File integrity monitoring", "sudo rules"], why: "SELinux enforces mandatory access control that even root processes can't override." })
    v.push(BQ { id: "h127", o: "4.6", text: "A hospital lets nurses open patient charts only for patients on their assigned unit, only during their scheduled shift and only from hospital devices. Which model fits BEST?", opts: ["Attribute-based", "Role-based", "Rule-based", "Mandatory"], why: "Several attributes (unit, schedule, device) are evaluated per request: ABAC. A nurse role alone can't express those conditions." })
    v.push(BQ { id: "h128", o: "4.6", text: "Administrators share one domain admin password stored in a spreadsheet. Which solution BEST fixes this while keeping access possible?", opts: ["A PAM tool with password vaulting and session checkout", "Longer password requirements for the shared account", "Single sign-on for the admin team", "Federation with the domain controller"], why: "Vaulting stores the credential securely, controls checkout and logs use, and can rotate it." })
    v.push(BQ { id: "h129", o: "4.6", text: "A user signs in once to the company portal and then reaches email, HR and payroll apps without signing in again. All apps belong to the same company. What is this?", opts: ["Single sign-on", "Federation", "Attestation", "OAuth delegation"], why: "SSO within one organization. Federation extends trust across organizations." })
    v.push(BQ { id: "h130", o: "4.6", text: "A third-party scheduling app needs to read a user's calendar in a cloud service. The user approves access, and the app never sees her password. Which protocol is being used?", opts: ["OAuth", "SAML", "LDAP", "RADIUS"], why: "OAuth delegates authorization with tokens. SAML is used mainly for federated sign-on." })
    v.push(BQ { id: "h131", o: "4.6", text: "Which authentication combination is true multifactor?", opts: ["A smart card and a PIN", "A password and a security question", "A fingerprint and a face scan", "An SMS code and an email code"], why: "Card = something you have; PIN = something you know. The others pair two of the same factor type." })
    v.push(BQ { id: "h132", o: "4.6", text: "A help desk verifies a new employee's government ID and background check before creating her account. What is this step?", opts: ["Identity proofing", "Account provisioning", "Access attestation", "Federation"], why: "Confirming someone is who they claim to be before issuing credentials is identity proofing." })
    v.push(BQ { id: "h133", o: "4.6", text: "Admins receive domain admin rights for two hours after a ticket is approved, and the rights expire automatically. Which concept is this?", opts: ["Just-in-time permissions", "Password vaulting", "Ephemeral credentials for services", "Role-based access control"], why: "JIT gives temporary privileged access when needed." })
    v.push(BQ { id: "h134", o: "4.7", text: "A company automates account creation so new hires get the exact same group memberships by role on day one. Which benefit is MOST direct?", opts: ["Enforcing consistent baselines", "Reducing technical debt", "Removing single points of failure", "Lowering complexity"], why: "Automation applies the same configuration every time." })
    v.push(BQ { id: "h135", o: "4.7", text: "A cloud policy automatically blocks anyone from creating a storage bucket with public read access. What is this?", opts: ["A guard rail", "Continuous integration", "A security group", "Ticket escalation"], why: "Guard rails prevent unsafe configurations before they happen." })
    v.push(BQ { id: "h136", o: "4.7", text: "Only one engineer understands the company's 80 automation scripts, and she's leaving. Which concern is this?", opts: ["Ongoing supportability", "Workforce multiplier", "Scaling securely", "Employee retention"], why: "If no one else can maintain the automation, it becomes a liability." })
    v.push(BQ { id: "h137", o: "4.7", text: "A SOAR workflow opens a ticket for every phishing report and pages a senior analyst if no one responds in 15 minutes. Which use case is this?", opts: ["Ticket creation and escalation", "Resource provisioning", "Guard rails", "Enabling and disabling services"], why: "Automatic ticketing with timed escalation." })
    v.push(BQ { id: "h138", o: "4.7", text: "Every code commit automatically triggers a build, dependency scan and unit tests before it can be merged. What is this?", opts: ["Continuous integration", "Infrastructure as code", "User provisioning", "Ticket escalation"], why: "CI automatically builds and tests every change." })
    v.push(BQ { id: "h139", o: "4.7", text: "A team automated firewall changes with a complex script that now runs every change. When the script server failed, no firewall changes could be made at all. Which drawback does this show?", opts: ["Single point of failure", "Technical debt", "Increased cost", "Reduced reaction time"], why: "Everything depended on one automation server." })
    v.push(BQ { id: "h140", o: "4.7", text: "Which statement BEST explains why automation reduces reaction time during an incident?", opts: ["Predefined playbooks act in seconds without waiting for a person", "Automation eliminates the need for incident response plans", "Automated systems never produce false positives", "Automation guarantees that attacks are prevented"], why: "Automation runs predefined steps instantly; it doesn't remove the need for plans or prevent all attacks." })
    v.push(BQ { id: "h141", o: "4.8", text: "Ransomware is spreading through file shares. The team has confirmed which servers are infected. What should they do NEXT?", opts: ["Isolate the infected servers from the network", "Restore the servers from last night's backup", "Remove the ransomware with an antivirus scan", "Hold a lessons-learned meeting"], why: "After analysis comes containment. Restoring (recovery) or removing malware (eradication) before containment lets it keep spreading." })
    v.push(BQ { id: "h142", o: "4.8", text: "A forensic investigator must collect evidence from a running compromised server. In what order should she collect it?", opts: ["RAM, temp files, disk, backups", "Disk, RAM, backups, logs", "Backups, disk, RAM, logs", "Logs, backups, disk, RAM"], why: "Order of volatility: most volatile first (memory), least volatile last (backups/archives)." })
    v.push(BQ { id: "h143", o: "4.8", text: "Counsel tells IT that litigation is likely and that certain employees' data must not be deleted, even by normal retention jobs. What is this?", opts: ["Legal hold", "Chain of custody", "E-discovery", "Data retention policy"], why: "A legal hold suspends normal deletion." })
    v.push(BQ { id: "h144", o: "4.8", text: "A drive image collected as evidence is challenged in court because nobody can show who had it between Tuesday and Thursday. What process failed?", opts: ["Chain of custody", "Legal hold", "Order of volatility", "Root cause analysis"], why: "Chain of custody documents every handoff of evidence." })
    v.push(BQ { id: "h145", o: "4.8", text: "The team removed the malware, deleted the attacker's backdoor accounts and patched the exploited flaw. Servers are still offline. What phase comes next?", opts: ["Recovery", "Containment", "Eradication", "Preparation"], why: "Eradication is done; recovery brings systems back into service safely." })
    v.push(BQ { id: "h146", o: "4.8", text: "Analysts use new threat intelligence to search logs for an attacker technique that no current alert detects. What is this activity?", opts: ["Threat hunting", "Root cause analysis", "Tabletop exercise", "Digital forensics"], why: "Threat hunting proactively looks for undetected threats." })
    v.push(BQ { id: "h147", o: "4.8", text: "The team walks through a ransomware scenario around a table, discussing who would do what, without touching any systems. What is this?", opts: ["Tabletop exercise", "Full simulation", "Parallel processing test", "Failover test"], why: "A discussion-based walkthrough is a tabletop exercise." })
    v.push(BQ { id: "h148", o: "4.9", text: "An analyst must prove exactly which files were sent in a suspicious connection. Which data source can show this?", opts: ["Packet capture", "NetFlow records", "Firewall connection logs", "DNS query logs"], why: "Only packet captures include the actual contents. Flow and firewall logs show that a connection happened, not what was in it." })
    v.push(BQ { id: "h149", o: "4.9", text: "Firewall logs show an internal host making a small HTTPS connection to the same external IP every 60 seconds, all night. What is this MOST likely?", opts: ["Command-and-control beaconing", "Software update checks", "A misconfigured DHCP lease", "Normal web browsing"], why: "Steady, timed outbound connections at night are typical of malware beaconing. Update checks don't run every minute." })
    v.push(BQ { id: "h150", o: "4.9", text: "Which data source would show that a user ran PowerShell with an encoded command right before an alert fired?", opts: ["Endpoint process logs", "Firewall connection logs", "NetFlow records", "Vulnerability scan results"], why: "Process execution is recorded on the endpoint." })
    v.push(BQ { id: "h151", o: "4.9", text: "An investigator wants to know when a photo was taken and on what device, without examining the image itself. What should she look at?", opts: ["Metadata", "Packet capture", "Application logs", "IPS signatures"], why: "File metadata (like EXIF) records time, device and sometimes location." })
    v.push(BQ { id: "h152", o: "4.9", text: "Which source would BEST show that an attacker's exploit attempt was blocked at the network edge?", opts: ["IPS logs", "Windows application logs", "DHCP logs", "Vulnerability scan report"], why: "IPS logs record signature matches and blocked traffic." })
    v.push(BQ { id: "h153", o: "4.9", text: "A CISO wants a real-time view of open critical incidents, patch compliance and alert volume for weekly leadership meetings. What should the team build?", opts: ["A dashboard", "A packet capture archive", "A forensic image", "A legal hold notice"], why: "Dashboards summarize key metrics visually." })
    v.push(BQ { id: "h154", o: "4.9", text: "Authentication logs show 900 failed sign-ins across 900 different accounts from one IP in ten minutes, with one success at the end. What happened?", opts: ["Password spraying succeeded on one account", "A brute force attack on a single account", "Normal user typos", "A credential replay of one stolen session"], why: "One attempt per account across many accounts is spraying; the success means one account is compromised." })
    v.push(BQ { id: "h155", o: "5.1", text: "A document says, \"All encryption at rest must use AES-256.\" Another says, \"The company will protect customer data.\" A third lists steps for enabling BitLocker. Which is the standard?", opts: ["The AES-256 requirement", "The statement about protecting customer data", "The BitLocker steps", "None; all three are policies"], why: "Standards set specific mandatory requirements. The broad statement is a policy; the steps are a procedure." })
    v.push(BQ { id: "h156", o: "5.1", text: "A cloud provider stores and processes customer records only as instructed by a retailer. The retailer decides what data is collected and why. What is the provider's role?", opts: ["Data processor", "Data controller", "Data owner", "Data subject"], why: "The retailer is the controller; the provider acting on its instructions is the processor." })
    v.push(BQ { id: "h157", o: "5.1", text: "Which role is accountable for classifying a dataset and deciding who may access it?", opts: ["Data owner", "Data custodian", "Data processor", "System administrator"], why: "The owner (usually a business leader) decides classification and access. Custodians implement it." })
    v.push(BQ { id: "h158", o: "5.1", text: "A security team writes: \"Analysts should consider using a password manager.\" What type of document is this?", opts: ["Guideline", "Standard", "Policy", "Procedure"], why: "\"Should consider\" is a recommendation: a guideline." })
    v.push(BQ { id: "h159", o: "5.1", text: "An analyst follows a documented checklist for responding to a reported phishing email: verify, block sender, search mailboxes, purge, notify. What is this checklist?", opts: ["Playbook", "Policy", "Standard", "Guideline"], why: "A playbook gives specific response actions for an incident type." })
    v.push(BQ { id: "h160", o: "5.1", text: "A company must follow different breach notification laws in each state where it has customers. Which governance consideration is this?", opts: ["Regional legal requirements", "Industry standards", "Internal monitoring and revision", "Centralized governance structure"], why: "State laws are regional legal and regulatory considerations." })
    v.push(BQ { id: "h161", o: "5.1", text: "Which policy would define how security is built into each phase of developing new software?", opts: ["SDLC policy", "Acceptable use policy", "Change management policy", "Business continuity policy"], why: "The software development life cycle policy covers building security into development." })
    v.push(BQ { id: "h162", o: "5.2", text: "A $$120,000 system loses 40% of its value in each incident, and incidents happen twice a year. What is the ALE?", opts: ["$$96,000", "$$48,000", "$$240,000", "$$24,000"], why: "SLE = 120,000 × 0.40 = 48,000. ALE = SLE × ARO = 48,000 × 2 = $$96,000." })
    v.push(BQ { id: "h163", o: "5.2", text: "A control costs $$30,000 a year and lowers a risk's ALE from $$50,000 to $$35,000. Based on cost alone, what should the company do?", opts: ["Not buy it, because it saves less than it costs", "Buy it, because it lowers the ALE", "Buy it, because $$30,000 is less than $$50,000", "Transfer the risk instead, regardless of cost"], why: "It reduces ALE by only $$15,000 but costs $$30,000 a year, so it isn't cost-justified." })
    v.push(BQ { id: "h164", o: "5.2", text: "A company keeps a legacy server running because replacing it costs more than the expected loss, and documents the decision with the risk owner's signature. Which strategy is this?", opts: ["Accept", "Avoid", "Transfer", "Mitigate"], why: "Knowingly keeping the risk is acceptance." })
    v.push(BQ { id: "h165", o: "5.2", text: "The board is willing to take on significant risk to enter new markets quickly. What is this risk appetite?", opts: ["Expansionary", "Conservative", "Neutral", "Risk tolerance"], why: "Seeking growth with more risk is expansionary. Tolerance is the acceptable variation around the appetite." })
    v.push(BQ { id: "h166", o: "5.2", text: "A metric shows the number of unpatched critical servers. When it passes 10, leadership is alerted. What is the metric?", opts: ["A key risk indicator", "A risk register entry", "A recovery point objective", "An exposure factor"], why: "KRIs warn when risk is rising past a threshold." })
    v.push(BQ { id: "h167", o: "5.2", text: "A team analyzes risk using dollar values for asset value, exposure factor and annual rate of occurrence. Which approach is this?", opts: ["Quantitative", "Qualitative", "Ad hoc", "Continuous"], why: "Number-based analysis is quantitative." })
    v.push(BQ { id: "h168", o: "5.2", text: "Which process determines that the payroll system can be down no more than 24 hours and can lose no more than 4 hours of data?", opts: ["Business impact analysis", "Risk register review", "Gap analysis", "Vulnerability assessment"], why: "A BIA sets RTO and RPO for critical functions." })
    v.push(BQ { id: "h169", o: "5.3", text: "A company wants the legal ability to inspect a cloud vendor's data center and records if a breach is suspected. What should be in the contract?", opts: ["A right-to-audit clause", "A service level agreement", "A non-disclosure agreement", "A memorandum of understanding"], why: "A right-to-audit clause grants inspection rights." })
    v.push(BQ { id: "h170", o: "5.3", text: "Two companies sign a master service agreement. For a new firewall migration project, which document defines the deliverables, timeline and price?", opts: ["Statement of work", "Memorandum of agreement", "Business partners agreement", "Service level agreement"], why: "Project-specific work is defined in an SOW (or work order) under the MSA." })
    v.push(BQ { id: "h171", o: "5.3", text: "Two universities write down their intent to share research facilities, but the document creates no legal obligations. What is it?", opts: ["Memorandum of understanding", "Memorandum of agreement", "Master service agreement", "Business partners agreement"], why: "An MOU states intent and isn't binding. An MOA is more formal and often binding." })
    v.push(BQ { id: "h172", o: "5.3", text: "Which agreement would specify that a vendor credits the customer 10% of the monthly fee if uptime falls below 99.9%?", opts: ["SLA", "NDA", "MOU", "BPA"], why: "Service levels and penalties belong in the SLA." })
    v.push(BQ { id: "h173", o: "5.3", text: "Before contracting a pen test firm, the company agrees in writing on testing hours, allowed techniques and systems that are off-limits. What is this?", opts: ["Rules of engagement", "Statement of work", "Right-to-audit clause", "Non-disclosure agreement"], why: "Rules of engagement set the boundaries for testing." })
    v.push(BQ { id: "h174", o: "5.3", text: "A vendor provides a SOC 2 Type II report from an independent auditor. What does this give the customer?", opts: ["An independent review of its controls over time", "Permission to pen test the vendor's systems", "A guarantee that the vendor won't be breached", "A legally binding service level agreement"], why: "A SOC 2 Type II is an independent assessment of controls operating over a period." })
    v.push(BQ { id: "h175", o: "5.3", text: "During vendor selection, the security team learns that the preferred vendor subcontracts data storage to another firm in a different country. What should the team examine more closely?", opts: ["Supply chain risk and data location", "The vendor's marketing materials", "The vendor's office locations only", "The vendor's total employee count"], why: "Subcontractors extend the supply chain and can affect data location." })
    v.push(BQ { id: "h176", o: "5.4", text: "An EU resident asks a retailer to erase all of her personal data. Which right is she exercising?", opts: ["Right to be forgotten", "Right to data portability", "Data sovereignty", "Data minimization"], why: "GDPR's right to erasure." })
    v.push(BQ { id: "h177", o: "5.4", text: "A merchant fails PCI DSS, and its card processor raises its transaction fees and threatens to end the agreement. What type of consequence is this?", opts: ["Contractual impact", "Regulatory fine", "Loss of license", "Government sanctions"], why: "PCI DSS is enforced through contracts with card brands and processors, not by a government regulator." })
    v.push(BQ { id: "h178", o: "5.4", text: "A company researches a vendor's breach history and certifications before signing. Later, it keeps monitoring the vendor's security every year. Which terms describe these two activities?", opts: ["Due diligence, then due care", "Due care, then due diligence", "Attestation, then acknowledgement", "Internal audit, then external audit"], why: "Due diligence is investigating before acting; due care is ongoing reasonable protection." })
    v.push(BQ { id: "h179", o: "5.4", text: "Each year, employees sign a statement confirming they've read the security policy. What is this?", opts: ["Acknowledgement", "Due diligence", "Internal audit", "Regulatory examination"], why: "Signing to confirm understanding is acknowledgement (a form of attestation)." })
    v.push(BQ { id: "h180", o: "5.4", text: "A company automatically checks cloud configurations against compliance rules every hour and creates tickets for violations. What is this?", opts: ["Automated compliance monitoring", "External audit by a third party", "Annual employee attestation", "Quarterly self-assessment"], why: "Automation continuously monitors compliance." })
    v.push(BQ { id: "h181", o: "5.4", text: "A government bars companies from doing business with an organization after a serious violation. What is this?", opts: ["Sanctions", "Contractual impacts", "Reputational damage", "Fines"], why: "Sanctions are government-imposed restrictions." })
    v.push(BQ { id: "h182", o: "5.4", text: "A privacy law requires a company to know what personal data it holds and delete it when no longer needed. Which practice supports this MOST?", opts: ["A data inventory with retention schedules", "Encrypting every database at rest", "Running annual phishing tests", "Signing NDAs with every vendor"], why: "You can't manage or delete data you haven't inventoried." })
    v.push(BQ { id: "h183", o: "5.5", text: "Pen testers are given network diagrams and a standard user account, but no admin credentials or source code. What type of test is this?", opts: ["Partially known", "Known environment", "Unknown environment", "Integrated testing"], why: "Some information but not full knowledge is partially known (gray box)." })
    v.push(BQ { id: "h184", o: "5.5", text: "Testers look up the company's employees on social media, check job postings for technology names and query public DNS, without sending traffic to company systems. What phase is this?", opts: ["Passive reconnaissance", "Active reconnaissance", "Exploitation", "Lateral movement"], why: "Gathering open information without touching the target is passive." })
    v.push(BQ { id: "h185", o: "5.5", text: "A red team attacks while the blue team defends, and they meet daily to share what worked so detections can be improved during the test. What is this?", opts: ["Integrated testing", "Offensive testing", "Defensive testing", "Unknown environment testing"], why: "Cooperative offensive and defensive work is integrated testing." })
    v.push(BQ { id: "h186", o: "5.5", text: "A bank's federal regulator arrives to review its security controls. What type of assessment is this?", opts: ["Regulatory examination", "Independent third-party audit", "Self-assessment", "Internal audit"], why: "A review by a government regulator is a regulatory examination." })
    v.push(BQ { id: "h187", o: "5.5", text: "The company's audit committee directs internal staff to verify that last year's audit findings were fixed. What is this?", opts: ["Internal audit", "External audit", "Regulatory examination", "Penetration test"], why: "Internal staff reviewing controls for the audit committee is an internal audit." })
    v.push(BQ { id: "h188", o: "5.5", text: "Testers run port scans and banner grabs against the company's public IP range. What phase is this?", opts: ["Active reconnaissance", "Passive reconnaissance", "Exploitation", "Reporting"], why: "Sending traffic to the target is active reconnaissance." })
    v.push(BQ { id: "h189", o: "5.5", text: "A company hires an outside firm to give an independent opinion on whether its controls meet a framework, to share with customers. What is this?", opts: ["Independent third-party audit", "Self-assessment", "Internal audit", "Regulatory examination"], why: "An outside firm's opinion is an independent third-party audit." })
    v.push(BQ { id: "h190", o: "5.6", text: "A security team wants to know if its awareness program is changing behavior. Which metric is BEST?", opts: ["Report rates up and click rates down", "Number of employees who finished the video", "Number of security policies published", "Average time spent on the training page"], why: "Behavior metrics show change; completion rates only show attendance." })
    v.push(BQ { id: "h191", o: "5.6", text: "An employee notices a coworker in accounting copying large amounts of customer data to a personal USB drive late at night. Which awareness topic covers what she should do?", opts: ["Reporting insider threat indicators", "Password management practices", "Situational awareness for tailgating", "Phishing recognition and reporting"], why: "Unusual data handling by an insider should be recognized and reported." })
    v.push(BQ { id: "h192", o: "5.6", text: "Remote workers are told not to take calls about customer accounts in public places and to use privacy screens on trains. Which topic is this?", opts: ["Hybrid/remote work", "Removable media and cables", "Password management", "Insider threat"], why: "Guidance specific to working outside the office." })
    v.push(BQ { id: "h193", o: "5.6", text: "A user receives an urgent email from the \"CEO\" asking for gift cards. The training taught her to verify through a separate channel. Which awareness area does this reflect?", opts: ["Social engineering response", "Removable media", "Operational security of badges", "Password management"], why: "Verifying unusual requests through another channel is a social engineering defense." })
    v.push(BQ { id: "h194", o: "5.6", text: "Employees are reminded not to post photos that show their badges, screens or whiteboards online. Which topic is this?", opts: ["Operational security", "Insider threat", "Password management", "Hybrid work"], why: "Avoiding leaks of useful details is operational security." })
    v.push(BQ { id: "h195", o: "5.6", text: "Which type of training is BEST for new hires before they get system access?", opts: ["Initial training as part of onboarding", "Recurring annual training only", "Training after their first phishing failure", "Training only for IT staff"], why: "Initial training happens at onboarding, before access." })
    v.push(BQ { id: "h196", o: "5.6", text: "An employee mistakenly sends a file to the wrong customer. How should this behavior be classified for awareness purposes?", opts: ["Unintentional", "Risky", "Malicious", "Unexpected but authorized"], why: "An honest mistake is unintentional behavior." })
    v
}

fn lessons() -> Vec<Lesson> {
    let v: Vec<Lesson> = []
    v.push(Lesson { o: "1.1", big: "Every security control has a category (who or what carries it out) and a type (what it does: prevent, detect, correct...). Exam questions describe a control and ask for one or the other.", body: "\n<h4>Categories: who or what does it</h4>\n<table><tr><th>Category</th><th>Meaning</th><th>Examples</th></tr>\n<tr><td><b>Technical</b></td><td>Done by technology</td><td>Firewalls, encryption, antivirus, MFA, OS settings</td></tr>\n<tr><td><b>Managerial</b></td><td>Planning and governance decisions</td><td>Policies, risk assessments, security planning</td></tr>\n<tr><td><b>Operational</b></td><td>Carried out by people day to day</td><td>Security guards, awareness training, configuration reviews</td></tr>\n<tr><td><b>Physical</b></td><td>Things you can touch that protect a place</td><td>Fences, locks, bollards, lighting, badge readers</td></tr></table>\n<h4>Types: what it does</h4>\n<table><tr><th>Type</th><th>Job</th><th>Examples</th></tr>\n<tr><td><b>Preventive</b></td><td>Stops an incident before it happens</td><td>Firewall rule, door lock, account lockout</td></tr>\n<tr><td><b>Deterrent</b></td><td>Discourages someone from trying</td><td>Warning signs, visible cameras, a sign-in banner</td></tr>\n<tr><td><b>Detective</b></td><td>Notices an incident during or after</td><td>Log review, IDS alerts, motion sensors, camera recordings</td></tr>\n<tr><td><b>Corrective</b></td><td>Fixes things after an incident</td><td>Restoring from backup, patching, rebuilding a server</td></tr>\n<tr><td><b>Compensating</b></td><td>A substitute when the normal control isn't possible</td><td>Isolating a system that can't be patched</td></tr>\n<tr><td><b>Directive</b></td><td>Tells people what to do</td><td>A policy, an \"Authorized personnel only\" sign</td></tr></table>\n<p>One control can have one category and one type at the same time. A firewall is <b>technical + preventive</b>. A security policy is <b>managerial + directive</b>. A guard is <b>operational + preventive/deterrent</b>.</p>",
        terms: [("Technical", "Done by technology (firewall, encryption)"), ("Managerial", "Policies and planning"), ("Operational", "Done by people (guards, training)"), ("Physical", "Fences, locks, bollards"), ("Preventive", "Stops it"), ("Deterrent", "Discourages it"), ("Detective", "Notices it"), ("Corrective", "Fixes it afterward"), ("Compensating", "Substitute control"), ("Directive", "Tells people what to do")],
        traps: ["A camera is detective (it records), but a sign saying \"you are being recorded\" is deterrent.", "Compensating means \"instead of the normal control\", not \"extra\".", "Policies are managerial (category) and directive (type)."], widget: "controls" })
    v.push(Lesson { o: "1.2", big: "The core ideas behind everything else: CIA, non-repudiation, AAA, Zero Trust, physical security and deception.", body: "\n<h4>CIA triad and non-repudiation</h4>\n<ul><li><b>Confidentiality:</b> only authorized people can see data (encryption, access control).</li>\n<li><b>Integrity:</b> data isn't changed without permission (hashing, digital signatures).</li>\n<li><b>Availability:</b> systems work when needed (redundancy, backups, DDoS protection).</li>\n<li><b>Non-repudiation:</b> proof someone did something, so they can't deny it (digital signatures).</li></ul>\n<h4>AAA</h4>\n<p><b>Authentication</b> proves identity (people with passwords and MFA; systems and devices with certificates). <b>Authorization</b> decides what you can do. <b>Accounting</b> records what you did (logs).</p>\n<h4>Gap analysis</h4><p>Compare current security against a goal or framework (like NIST or ISO 27001) to find what's missing.</p>\n<h4>Zero Trust: never trust, always verify</h4>\n<table><tr><th>Plane</th><th>Parts</th></tr>\n<tr><td><b>Control plane</b> (makes decisions)</td><td><b>Adaptive identity</b> (checks context like location and device), <b>threat scope reduction</b>, <b>policy-driven access</b>, <b>policy engine</b> (decides) and <b>policy administrator</b> (passes on the decision)</td></tr>\n<tr><td><b>Data plane</b> (carries traffic)</td><td><b>Subjects/systems</b> asking for access, the <b>policy enforcement point</b> (allows or blocks), and <b>implicit trust zones</b> (the area behind the enforcement point)</td></tr></table>\n<h4>Physical security</h4>\n<p><b>Bollards</b> (stop vehicles), <b>access control vestibules</b> (two doors, one person at a time, stops tailgating), fencing, video surveillance, guards, access badges, lighting, and sensors: <b>infrared</b> (body heat), <b>pressure</b> (weight), <b>microwave</b> and <b>ultrasonic</b> (movement).</p>\n<h4>Deception and disruption</h4>\n<table><tr><th>Decoy</th><th>What it is</th></tr>\n<tr><td><b>Honeypot</b></td><td>A fake system to attract and study attackers</td></tr>\n<tr><td><b>Honeynet</b></td><td>A network of honeypots</td></tr>\n<tr><td><b>Honeyfile</b></td><td>A fake file (\"passwords.xlsx\") that alerts when opened</td></tr>\n<tr><td><b>Honeytoken</b></td><td>Fake data, like a fake account or API key, that alerts when used</td></tr></table>",
        terms: [("Non-repudiation", "Can't deny an action (digital signature)"), ("Zero Trust", "Never trust, always verify"), ("Policy enforcement point", "Allows or blocks the connection"), ("Policy engine", "Makes the access decision"), ("Gap analysis", "Current state vs. goal"), ("Access control vestibule", "Two-door entry; stops tailgating"), ("Honeytoken", "Fake data that alerts when used")],
        traps: ["Policy engine decides; policy enforcement point enforces.", "Honeypot = fake system, honeyfile = fake file, honeytoken = fake data or credential.", "Bollards stop vehicles; vestibules stop people tailgating."], widget: "" })
    v.push(Lesson { o: "1.3", big: "Changes cause outages and security holes when they're rushed. Change management makes every change approved, tested, scheduled, reversible and documented.", body: "\n<h4>The business process</h4>\n<table><tr><th>Step</th><th>Purpose</th></tr>\n<tr><td><b>Approval process</b></td><td>A change advisory board (CAB) or manager approves first</td></tr>\n<tr><td><b>Ownership</b></td><td>One person is responsible for the change</td></tr>\n<tr><td><b>Stakeholders</b></td><td>Everyone affected is informed and consulted</td></tr>\n<tr><td><b>Impact analysis</b></td><td>What could break? What depends on this?</td></tr>\n<tr><td><b>Test results</b></td><td>Prove it works in a test environment first</td></tr>\n<tr><td><b>Backout plan</b></td><td>How to undo it if it fails</td></tr>\n<tr><td><b>Maintenance window</b></td><td>A scheduled time when downtime hurts least</td></tr>\n<tr><td><b>Standard operating procedure (SOP)</b></td><td>Step-by-step instructions for routine changes</td></tr></table>\n<h4>Technical implications to plan for</h4>\n<ul><li><b>Allow lists / deny lists</b> that need updating (a new app may be blocked)</li>\n<li><b>Restricted activities</b> during the change</li>\n<li><b>Downtime</b>, <b>service and application restarts</b></li>\n<li><b>Legacy applications</b> that may break, and <b>dependencies</b> between systems</li></ul>\n<h4>After the change</h4>\n<p><b>Update documentation:</b> network diagrams, policies and procedures. <b>Version control</b> (like Git) tracks every change to code and configuration files and allows rollback.</p>",
        terms: [("Backout plan", "How to undo a failed change"), ("Impact analysis", "What the change will affect"), ("Maintenance window", "Planned low-impact time for changes"), ("Stakeholders", "Everyone affected by the change"), ("Version control", "Tracks changes and allows rollback"), ("SOP", "Step-by-step routine procedure")],
        traps: ["Backout plan (undo) vs. impact analysis (predict effects).", "Documentation is updated after the change, and it's part of change management, not optional."], widget: "" })
    v.push(Lesson { o: "1.4", big: "Cryptography protects confidentiality (encryption), integrity (hashing) and non-repudiation (signatures). Know which key does what, and the tools that manage keys and certificates.", body: "\n<h4>Symmetric vs. asymmetric</h4>\n<table><tr><th></th><th>Symmetric</th><th>Asymmetric</th></tr>\n<tr><td>Keys</td><td>One shared secret key</td><td>A public/private key pair</td></tr>\n<tr><td>Speed</td><td>Fast, good for bulk data</td><td>Slow; used for key exchange and signatures</td></tr>\n<tr><td>Examples</td><td>AES</td><td>RSA, ECC, Diffie-Hellman (key exchange)</td></tr></table>\n<p><b>Which key?</b> Encrypt <i>to</i> someone with <b>their public key</b>; they decrypt with their private key. <b>Sign</b> with <b>your private key</b>; anyone verifies with your public key. Longer keys are stronger.</p>\n<h4>Hashing, salting and key stretching</h4>\n<ul><li><b>Hashing</b> (SHA-256): one-way fingerprint. Same input gives the same hash, which proves integrity.</li>\n<li><b>Salting:</b> a random value added to each password before hashing, so identical passwords get different hashes (defeats rainbow tables).</li>\n<li><b>Key stretching</b> (PBKDF2, bcrypt): hashes many times to slow down brute force.</li>\n<li><b>Digital signature:</b> a hash of the message encrypted with the sender's private key. Gives integrity, authentication and non-repudiation.</li></ul>\n<h4>Encryption levels and states</h4>\n<p>Full-disk, partition, volume, file, database and record-level encryption protect data at rest. <b>Transport/communication</b> encryption (TLS, VPNs) protects data in transit.</p>\n<h4>Key tools</h4>\n<table><tr><th>Tool</th><th>What it is</th></tr>\n<tr><td><b>TPM</b></td><td>A chip in a computer that stores keys (used by BitLocker)</td></tr>\n<tr><td><b>HSM</b></td><td>A dedicated hardware appliance that creates and protects keys for servers and CAs</td></tr>\n<tr><td><b>Key management system</b></td><td>Manages keys across their life (create, rotate, revoke)</td></tr>\n<tr><td><b>Secure enclave</b></td><td>A protected area of a processor for sensitive operations</td></tr>\n<tr><td><b>Key escrow</b></td><td>A trusted third party keeps a copy of keys for recovery</td></tr></table>\n<h4>Obfuscation</h4>\n<p><b>Steganography</b> hides data inside other data (an image). <b>Tokenization</b> swaps data for a random token, with the real value in a vault. <b>Data masking</b> hides part of a value (****1234).</p>\n<h4>PKI and certificates</h4>\n<ul><li>A <b>certificate authority (CA)</b> signs certificates; trust chains back to a <b>root of trust</b>. A <b>third-party</b> CA is trusted by browsers; a <b>self-signed</b> certificate isn't.</li>\n<li>To get a certificate, you create a <b>CSR</b> (certificate signing request).</li>\n<li>Revocation is checked with a <b>CRL</b> (a downloaded list) or <b>OCSP</b> (a real-time check).</li>\n<li>A <b>wildcard</b> certificate (*.example.com) covers all subdomains.</li></ul>\n<h4>Blockchain</h4><p>A distributed <b>open public ledger</b> where each block is chained by hashes, so past records can't be quietly changed.</p>",
        terms: [("AES", "Symmetric encryption standard"), ("RSA / ECC", "Asymmetric algorithms"), ("Salt", "Random value added before hashing"), ("Digital signature", "Signed with sender's private key"), ("TPM", "Key-storage chip in a device"), ("HSM", "Hardware appliance that protects keys"), ("OCSP", "Real-time certificate revocation check"), ("CSR", "Request sent to a CA for a certificate"), ("Tokenization", "Swap data for a token; real value in a vault"), ("Wildcard certificate", "Covers *.domain.com")],
        traps: ["Hashing isn't encryption: it can't be reversed with a key.", "Encrypt with the recipient's public key; sign with your own private key.", "TPM is inside the device; HSM is a separate appliance."], widget: "" })
    v.push(Lesson { o: "2.1", big: "Know who attacks, how capable they are, and why. Scenario clues (funding, skill, motive) point to the actor.", body: "\n<table><tr><th>Actor</th><th>Resources / skill</th><th>Typical motive</th></tr>\n<tr><td><b>Nation-state</b></td><td>Huge resources, very high skill; long, quiet campaigns (APTs)</td><td>Espionage, war, disruption</td></tr>\n<tr><td><b>Organized crime</b></td><td>Well funded, skilled</td><td>Money: ransomware, fraud, data theft</td></tr>\n<tr><td><b>Hacktivist</b></td><td>Varies</td><td>Ideology or a cause (defacements, leaks, DDoS)</td></tr>\n<tr><td><b>Insider threat</b></td><td>Already has access and knowledge</td><td>Revenge, money, or accidents</td></tr>\n<tr><td><b>Unskilled attacker</b></td><td>Low skill; uses others' tools</td><td>Bragging rights, chaos</td></tr>\n<tr><td><b>Shadow IT</b></td><td>Employees using unapproved tech</td><td>Convenience, not malice, but it creates risk</td></tr></table>\n<h4>Attributes</h4><p><b>Internal vs. external</b>, <b>resources/funding</b>, and <b>level of sophistication/capability</b>.</p>\n<h4>Motivations</h4>\n<p><b>Data exfiltration</b> (stealing data), <b>espionage</b>, <b>service disruption</b>, <b>blackmail</b>, <b>financial gain</b>, <b>philosophical/political beliefs</b>, <b>ethical</b> (\"white hat\" reporting flaws), <b>revenge</b>, <b>disruption/chaos</b>, and <b>war</b>.</p>",
        terms: [("Nation-state", "Government-backed; espionage; huge resources"), ("Organized crime", "Money-driven, well funded"), ("Hacktivist", "Attacks for a cause"), ("Insider threat", "Has legitimate access"), ("Unskilled attacker", "Uses ready-made tools"), ("Shadow IT", "Unapproved tech used by staff")],
        traps: ["\"Months of quiet data theft, very well funded\" means nation-state, not organized crime.", "Shadow IT is an insider risk without bad intent."], widget: "" })
    v.push(Lesson { o: "2.2", big: "A threat vector is the path in; the attack surface is everything that could be attacked. Social engineering is the most common vector.", body: "\n<h4>Vectors and attack surfaces</h4>\n<ul><li><b>Message-based:</b> email, SMS, instant messaging. <b>Image-based</b> and <b>file-based</b> (malicious attachments).</li>\n<li><b>Voice call</b> and <b>removable media</b> (infected USB drives left in parking lots).</li>\n<li><b>Vulnerable software</b> (client-based or agentless) and <b>unsupported systems and applications</b> (no more patches).</li>\n<li><b>Unsecure networks:</b> wireless, wired, Bluetooth. <b>Open service ports</b>. <b>Default credentials</b>.</li>\n<li><b>Supply chain:</b> managed service providers (MSPs), vendors and suppliers.</li></ul>\n<h4>Human vectors / social engineering</h4>\n<table><tr><th>Attack</th><th>How to spot it</th></tr>\n<tr><td><b>Phishing</b></td><td>Fake email</td></tr><tr><td><b>Vishing</b></td><td>Voice call</td></tr><tr><td><b>Smishing</b></td><td>SMS text</td></tr>\n<tr><td><b>Misinformation/disinformation</b></td><td>False information spread (disinformation is on purpose)</td></tr>\n<tr><td><b>Impersonation</b></td><td>Pretending to be someone (IT, a boss)</td></tr>\n<tr><td><b>Business email compromise (BEC)</b></td><td>A real or spoofed business account asks for payments or data</td></tr>\n<tr><td><b>Pretexting</b></td><td>A made-up story to get information</td></tr>\n<tr><td><b>Watering hole</b></td><td>Infecting a site the victims already visit</td></tr>\n<tr><td><b>Brand impersonation</b></td><td>Fake messages or sites that copy a real brand</td></tr>\n<tr><td><b>Typosquatting</b></td><td>Look-alike domains (examp1e.com)</td></tr></table>",
        terms: [("Smishing", "Phishing by SMS"), ("Vishing", "Phishing by voice call"), ("BEC", "Business email used to steal money"), ("Pretexting", "Invented story to get info"), ("Watering hole", "Infect a site victims visit"), ("Typosquatting", "Look-alike domain names"), ("Supply chain", "Attack through vendors or MSPs")],
        traps: ["Watering hole: the attacker waits at a site; phishing sends to the victim.", "BEC uses a real or convincing business account, often asking for a wire transfer."], widget: "" })
    v.push(Lesson { o: "2.3", big: "Know each vulnerability type well enough to recognize it from a short description or a snippet of input.", body: "\n<table><tr><th>Type</th><th>What it looks like</th></tr>\n<tr><td><b>SQL injection (SQLi)</b></td><td>Input like <code>' OR 1=1 --</code> changes a database query</td></tr>\n<tr><td><b>Cross-site scripting (XSS)</b></td><td><code>&lt;script&gt;</code> in input runs in other users' browsers</td></tr>\n<tr><td><b>Buffer overflow</b></td><td>Too much data overwrites memory; may run attacker code</td></tr>\n<tr><td><b>Memory injection</b></td><td>Malicious code inserted into another process's memory</td></tr>\n<tr><td><b>Race condition</b> (TOCTOU)</td><td>The gap between time-of-check and time-of-use is exploited</td></tr>\n<tr><td><b>Malicious update</b></td><td>A legitimate update channel delivers malware</td></tr>\n<tr><td><b>Operating system-based</b></td><td>Flaws in the OS itself; fixed by patching</td></tr>\n<tr><td><b>Hardware</b></td><td>Firmware flaws, end-of-life and legacy hardware with no updates</td></tr>\n<tr><td><b>Virtualization</b></td><td><b>VM escape</b> (break out to the host) and <b>resource reuse</b> (leftover data in shared memory or disk)</td></tr>\n<tr><td><b>Cloud-specific</b></td><td>Misconfigured storage, weak APIs, shared-tenant issues</td></tr>\n<tr><td><b>Supply chain</b></td><td>Compromised service, hardware or software providers</td></tr>\n<tr><td><b>Cryptographic</b></td><td>Weak or outdated algorithms, bad key handling</td></tr>\n<tr><td><b>Misconfiguration</b></td><td>Default settings, open buckets, unnecessary services</td></tr>\n<tr><td><b>Mobile device</b></td><td><b>Side loading</b> (apps from outside the store) and <b>jailbreaking/rooting</b> (removing OS restrictions)</td></tr>\n<tr><td><b>Zero-day</b></td><td>Unknown to the vendor; no patch exists yet</td></tr></table>",
        terms: [("SQL injection", "Input changes a database query"), ("XSS", "Script runs in other users' browsers"), ("Buffer overflow", "Too much data overwrites memory"), ("Race condition", "TOCTOU timing gap"), ("VM escape", "Breaking out of a VM to the host"), ("Side loading", "Apps from outside the official store"), ("Zero-day", "Unknown flaw, no patch")],
        traps: ["SQLi targets the database (server side); XSS targets other users' browsers.", "Jailbreaking removes OS restrictions; side loading is installing outside apps."], widget: "" })
    v.push(Lesson { o: "2.4", big: "Recognize attacks from their symptoms: what the malware does, what the logs show, what users notice.", body: "\n<h4>Malware</h4>\n<table><tr><th>Type</th><th>Clue</th></tr>\n<tr><td><b>Ransomware</b></td><td>Files encrypted, ransom note</td></tr>\n<tr><td><b>Trojan</b></td><td>Looks like useful software</td></tr>\n<tr><td><b>Worm</b></td><td>Spreads by itself across the network</td></tr>\n<tr><td><b>Virus</b></td><td>Needs a user to run an infected file</td></tr>\n<tr><td><b>Spyware / keylogger</b></td><td>Watches activity / records keystrokes</td></tr>\n<tr><td><b>Bloatware</b></td><td>Unwanted preinstalled software that adds attack surface</td></tr>\n<tr><td><b>Logic bomb</b></td><td>Waits for a date or event</td></tr>\n<tr><td><b>Rootkit</b></td><td>Hides deep in the OS with admin/root access</td></tr></table>\n<h4>Other attacks</h4>\n<ul><li><b>Physical:</b> brute force (forcing doors), <b>RFID cloning</b> (copying badges), environmental (cutting power or cooling).</li>\n<li><b>Network:</b> DDoS (amplified, reflected), DNS attacks, wireless attacks, <b>on-path</b> (man-in-the-middle), <b>credential replay</b>, malicious code.</li>\n<li><b>Application:</b> injection, buffer overflow, <b>replay</b> (resending captured data), <b>privilege escalation</b>, <b>forgery</b> (CSRF/SSRF), <b>directory traversal</b> (<code>../../</code>).</li>\n<li><b>Cryptographic:</b> <b>downgrade</b> (force weaker protocol), <b>collision</b> and <b>birthday</b> (two inputs with the same hash).</li>\n<li><b>Password:</b> <b>spraying</b> (one password, many accounts) and <b>brute force</b> (many passwords, one account).</li></ul>\n<h4>Indicators of compromise</h4>\n<p><b>Account lockouts</b>, <b>concurrent session usage</b> (one account logged in from two places), <b>blocked content</b>, <b>impossible travel</b>, <b>resource consumption</b> (CPU or bandwidth spikes), <b>resource inaccessibility</b>, <b>out-of-cycle logging</b> (logs at odd times), <b>published/documented</b> (your data appears online), and <b>missing logs</b>.</p>",
        terms: [("Worm", "Self-spreading malware"), ("Trojan", "Disguised as legit software"), ("Rootkit", "Hides with root access"), ("Logic bomb", "Triggers on a condition"), ("Password spraying", "One password, many accounts"), ("Impossible travel", "Logins too far apart too quickly"), ("Downgrade attack", "Forces weaker encryption"), ("On-path attack", "Attacker sits between two parties")],
        traps: ["Spraying vs. brute force: spraying avoids lockouts by trying one password per account.", "Worm (spreads itself) vs. virus (needs a user)."], widget: "" })
    v.push(Lesson { o: "2.5", big: "Mitigations shrink the attack surface and limit damage. Match the technique to the problem in the scenario.", body: "\n<table><tr><th>Technique</th><th>What it does</th></tr>\n<tr><td><b>Segmentation</b></td><td>Splits the network so attackers can't move freely</td></tr>\n<tr><td><b>Access control</b></td><td>ACLs and permissions limit who reaches what</td></tr>\n<tr><td><b>Application allow list</b></td><td>Only approved apps can run</td></tr>\n<tr><td><b>Isolation</b></td><td>Cuts a risky or infected system off from everything else</td></tr>\n<tr><td><b>Patching</b></td><td>Fixes known vulnerabilities</td></tr>\n<tr><td><b>Encryption</b></td><td>Protects data if it's stolen</td></tr>\n<tr><td><b>Monitoring</b></td><td>Watches for attacks and misuse</td></tr>\n<tr><td><b>Least privilege</b></td><td>Only the access the job needs</td></tr>\n<tr><td><b>Configuration enforcement</b></td><td>Keeps systems at their secure baseline</td></tr>\n<tr><td><b>Decommissioning</b></td><td>Retires old systems properly (wipe, remove, disable accounts)</td></tr></table>\n<h4>Hardening techniques</h4>\n<p>Encryption, installing <b>endpoint protection</b>, <b>host-based firewalls</b>, <b>host-based intrusion prevention (HIPS)</b>, <b>disabling unused ports and protocols</b>, <b>changing default passwords</b>, and <b>removing unnecessary software</b>.</p>",
        terms: [("Segmentation", "Divide the network"), ("Allow list", "Only approved apps run"), ("Isolation", "Cut off a risky system"), ("Least privilege", "Minimum access needed"), ("Decommissioning", "Retire systems properly"), ("HIPS", "Blocks attacks on one host")],
        traps: ["Allow list (only these) is stricter than deny list (all except these).", "Isolation is for one system; segmentation divides the whole network."], widget: "" })
    v.push(Lesson { o: "3.1", big: "Each architecture model shifts who is responsible for security and brings its own risks. Know the models and the trade-offs.", body: "\n<h4>Cloud and the responsibility matrix</h4>\n<p>In the <b>shared responsibility model</b>, the provider secures more as you move from IaaS to PaaS to SaaS. The customer always keeps responsibility for <b>data, user accounts and access</b>. Also know <b>hybrid</b> (on-premises + cloud) and <b>third-party vendors</b>.</p>\n<h4>Models</h4>\n<table><tr><th>Model</th><th>Key idea</th></tr>\n<tr><td><b>Infrastructure as code (IaC)</b></td><td>Servers and networks defined in files: consistent, repeatable</td></tr>\n<tr><td><b>Serverless</b></td><td>Code runs as functions; the provider manages servers</td></tr>\n<tr><td><b>Microservices</b></td><td>An app split into small independent services with APIs</td></tr>\n<tr><td><b>Physical isolation (air gap)</b></td><td>No connection to other networks at all</td></tr>\n<tr><td><b>Logical segmentation</b></td><td>VLANs and firewalls separate traffic on shared hardware</td></tr>\n<tr><td><b>Software-defined networking (SDN)</b></td><td>Network controlled centrally in software</td></tr>\n<tr><td><b>On-premises</b></td><td>Your hardware, your building, all your responsibility</td></tr>\n<tr><td><b>Centralized vs. decentralized</b></td><td>One control point (easier to manage, single point of failure) vs. spread out</td></tr>\n<tr><td><b>Containerization</b></td><td>Apps share the host OS kernel; lighter than VMs</td></tr>\n<tr><td><b>Virtualization</b></td><td>Full VMs on a hypervisor</td></tr>\n<tr><td><b>IoT</b></td><td>Connected devices, often weak security, hard to update</td></tr>\n<tr><td><b>ICS/SCADA</b></td><td>Control physical processes (power, water); hard to patch</td></tr>\n<tr><td><b>RTOS</b></td><td>Real-time OS with strict timing (vehicles, medical devices)</td></tr>\n<tr><td><b>Embedded systems</b></td><td>Computers built into devices for one job</td></tr>\n<tr><td><b>High availability</b></td><td>Redundancy so services stay up</td></tr></table>\n<h4>Considerations</h4>\n<p>Availability, resilience, cost, responsiveness, scalability, ease of deployment, risk transference, ease of recovery, <b>patch availability</b> and <b>inability to patch</b> (common with ICS, IoT and embedded systems), power and compute.</p>",
        terms: [("Shared responsibility", "Provider and customer split security duties"), ("IaC", "Infrastructure defined in code"), ("Serverless", "Provider runs servers; you run functions"), ("Air gap", "Physically disconnected network"), ("SDN", "Network managed in software"), ("Containers", "Share the host kernel"), ("ICS/SCADA", "Controls industrial processes"), ("RTOS", "Real-time OS with strict timing")],
        traps: ["In every cloud model, the customer is still responsible for its data and user access.", "Air gap = physical separation; VLANs = logical separation."], widget: "" })
    v.push(Lesson { o: "3.2", big: "Put the right security devices in the right places, decide how they fail, and secure remote access.", body: "\n<h4>Placement and zones</h4>\n<p>Group systems into <b>security zones</b> by trust level. A <b>screened subnet (DMZ)</b> holds public servers between the internet and the internal network. Reduce the <b>attack surface</b> and control <b>connectivity</b> between zones.</p>\n<h4>Failure modes and device attributes</h4>\n<ul><li><b>Fail-closed:</b> blocks everything on failure (secure, but causes an outage). <b>Fail-open:</b> lets everything through (available, but unprotected).</li>\n<li><b>Active vs. passive:</b> active devices can block; passive ones only watch.</li>\n<li><b>Inline vs. tap/monitor:</b> inline devices sit in the traffic path (IPS); a tap or SPAN port sends copies (IDS).</li></ul>\n<h4>Network appliances</h4>\n<table><tr><th>Appliance</th><th>Job</th></tr>\n<tr><td><b>Jump server</b></td><td>Hardened entry point for admins into a secure zone</td></tr>\n<tr><td><b>Proxy server</b></td><td>Makes requests on users' behalf; filters and caches</td></tr>\n<tr><td><b>IPS / IDS</b></td><td>Block / detect attacks</td></tr>\n<tr><td><b>Load balancer</b></td><td>Spreads traffic across servers</td></tr>\n<tr><td><b>Sensors</b></td><td>Collect traffic data for monitoring</td></tr></table>\n<h4>Port security and firewalls</h4>\n<p><b>802.1X</b> with <b>EAP</b> authenticates devices before a switch port opens (usually through RADIUS). Firewall types: <b>WAF</b> (web apps, Layer 7), <b>UTM</b> (many security features in one box), <b>NGFW</b> (application-aware), <b>Layer 4</b> (ports and IPs) vs. <b>Layer 7</b> (application content).</p>\n<h4>Secure communication and access</h4>\n<ul><li><b>VPN</b> and remote access. <b>Tunneling</b> with <b>TLS</b> (common for remote users) or <b>IPsec</b> (network layer; common site-to-site).</li>\n<li><b>SD-WAN:</b> software-managed wide-area network across many sites.</li>\n<li><b>SASE:</b> cloud-delivered networking plus security (secure web gateway, Zero Trust access, firewall as a service).</li></ul>\n<p>Select <b>effective controls</b> based on the risk, not on what's newest.</p>",
        terms: [("Screened subnet", "DMZ for public-facing servers"), ("Fail-closed", "Blocks all traffic on failure"), ("Fail-open", "Allows all traffic on failure"), ("Jump server", "Admin entry point to a secure zone"), ("802.1X", "Port-based network access control"), ("WAF", "Firewall for web applications"), ("SASE", "Cloud-delivered network + security"), ("IPsec", "Layer 3 VPN, common site-to-site")],
        traps: ["IPS is inline (can block); IDS on a tap only alerts.", "Fail-closed favors security; fail-open favors availability."], widget: "" })
    v.push(Lesson { o: "3.3", big: "Protect data based on what it is, how it's classified, what state it's in and where it lives.", body: "\n<h4>Data types</h4>\n<p><b>Regulated</b> (HIPAA, PCI DSS), <b>trade secrets</b>, <b>intellectual property</b>, <b>legal information</b>, <b>financial information</b>, and <b>human-readable</b> vs. <b>non-human-readable</b> (machine data like binaries or encoded data).</p>\n<h4>Classifications</h4>\n<p>Common labels: <b>public</b> (no harm if shared), <b>private</b>, <b>sensitive</b>, <b>confidential</b>, <b>restricted</b> (most limited) and <b>critical</b> (needed to operate).</p>\n<h4>Data states</h4>\n<table><tr><th>State</th><th>Example</th><th>Protection</th></tr>\n<tr><td><b>At rest</b></td><td>On a drive or in a database</td><td>Full-disk, database or file encryption</td></tr>\n<tr><td><b>In transit</b></td><td>Moving across a network</td><td>TLS, VPN, IPsec</td></tr>\n<tr><td><b>In use</b></td><td>Being processed in RAM/CPU</td><td>Secure enclaves, access controls</td></tr></table>\n<h4>Location</h4>\n<p><b>Data sovereignty:</b> data is subject to the laws of the country where it's stored. <b>Geolocation</b> can determine where users or data are.</p>\n<h4>Methods to secure data</h4>\n<p><b>Geographic restrictions</b>, <b>encryption</b>, <b>hashing</b>, <b>masking</b>, <b>tokenization</b>, <b>obfuscation</b>, <b>segmentation</b> and <b>permission restrictions</b>.</p>",
        terms: [("Regulated data", "Controlled by law (health, cards)"), ("Trade secret", "Secret business advantage"), ("Data at rest", "Stored"), ("Data in use", "Being processed in memory"), ("Data sovereignty", "Data follows the laws where it's stored"), ("Masking", "Hide part of the value"), ("Geographic restrictions", "Limit access by location")],
        traps: ["Data in use (memory) is different from at rest (storage).", "Sovereignty is about laws by country, not who owns the data."], widget: "" })
    v.push(Lesson { o: "3.4", big: "Resilience keeps services running; recovery brings them back. Know the site types, high-availability options, testing methods and backup choices.", body: "\n<h4>High availability</h4>\n<p><b>Load balancing</b> spreads work across many servers. <b>Clustering</b> makes servers act as one, with automatic failover.</p>\n<h4>Recovery sites</h4>\n<table><tr><th>Site</th><th>Ready?</th><th>Cost</th></tr>\n<tr><td><b>Hot</b></td><td>Running now with current data; minutes to switch</td><td>Highest</td></tr>\n<tr><td><b>Warm</b></td><td>Hardware in place; needs data and setup (hours to days)</td><td>Medium</td></tr>\n<tr><td><b>Cold</b></td><td>Space and power only (days to weeks)</td><td>Lowest</td></tr></table>\n<p><b>Geographic dispersion</b> puts sites far enough apart that one disaster can't hit both.</p>\n<h4>Diversity and planning</h4>\n<p><b>Platform diversity</b> (different OSs or vendors so one flaw doesn't hit everything), <b>multi-cloud</b> (more than one provider), <b>continuity of operations</b>, and <b>capacity planning</b> for people, technology and infrastructure.</p>\n<h4>Testing</h4>\n<table><tr><th>Test</th><th>What happens</th></tr>\n<tr><td><b>Tabletop exercise</b></td><td>Talk through a scenario around a table</td></tr>\n<tr><td><b>Simulation</b></td><td>Practice a realistic scenario without real damage</td></tr>\n<tr><td><b>Failover</b></td><td>Actually switch to the backup system</td></tr>\n<tr><td><b>Parallel processing</b></td><td>Run the backup system alongside production to compare</td></tr></table>\n<h4>Backups</h4>\n<p><b>Onsite vs. offsite</b>, <b>frequency</b>, <b>encryption</b>, <b>snapshots</b> (point-in-time state), <b>recovery</b> testing, <b>replication</b> (continuous copy to another location) and <b>journaling</b> (logging changes so they can be replayed).</p>\n<h4>Power</h4><p>A <b>UPS</b> gives short battery power; <b>generators</b> provide long-term power.</p>",
        terms: [("Hot site", "Ready immediately; most expensive"), ("Warm site", "Hardware ready; needs data"), ("Cold site", "Space and power only; cheapest"), ("Load balancing", "Spread traffic across servers"), ("Clustering", "Servers act as one with failover"), ("Tabletop", "Discussion-based exercise"), ("Snapshot", "Point-in-time copy"), ("Replication", "Continuous copy elsewhere")],
        traps: ["Tabletop is discussion only; failover actually switches systems.", "Multi-cloud = several providers; hybrid = on-premises plus cloud."], widget: "" })
    v.push(Lesson { o: "4.1", big: "Secure every kind of device from a known-good baseline, then keep it there. Wireless, mobile and application security each have their own tools.", body: "\n<h4>Secure baselines</h4>\n<p><b>Establish</b> an approved secure configuration, <b>deploy</b> it everywhere, and <b>maintain</b> it as things change. Use benchmarks such as CIS.</p>\n<h4>Hardening targets</h4>\n<p>Mobile devices, workstations, switches, routers, cloud infrastructure, servers, <b>ICS/SCADA</b>, <b>embedded systems</b>, <b>RTOS</b> and <b>IoT</b>. The last four are often hard to patch, so segmentation and monitoring matter more.</p>\n<h4>Wireless</h4>\n<ul><li><b>Site survey</b> and <b>heat map</b>: measure coverage and interference before placing access points.</li>\n<li><b>WPA3</b> (the strongest), <b>RADIUS</b> for enterprise authentication, and secure protocols. Personal mode uses one shared passphrase; Enterprise mode gives every user their own login through 802.1X/RADIUS.</li></ul>\n<h4>Mobile solutions</h4>\n<table><tr><th>Model</th><th>Who owns the device?</th></tr>\n<tr><td><b>BYOD</b> (bring your own device)</td><td>The employee</td></tr>\n<tr><td><b>COPE</b> (corporate-owned, personally enabled)</td><td>The company; personal use allowed</td></tr>\n<tr><td><b>CYOD</b> (choose your own device)</td><td>The company, from an approved list</td></tr></table>\n<p><b>MDM</b> (mobile device management) enforces policies, encryption and remote wipe. Watch connection methods: cellular, Wi-Fi and Bluetooth.</p>\n<h4>Application security</h4>\n<ul><li><b>Input validation:</b> accept only expected data (blocks injection).</li>\n<li><b>Secure cookies:</b> Secure and HttpOnly flags keep cookies off plain HTTP and away from scripts.</li>\n<li><b>Static code analysis:</b> scans source code for flaws without running it.</li>\n<li><b>Code signing:</b> proves who published code and that it hasn't changed.</li></ul>\n<p><b>Sandboxing</b> runs untrusted code in isolation. <b>Monitoring</b> watches everything above for drift and attacks.</p>",
        terms: [("Secure baseline", "Approved standard configuration"), ("Site survey", "Measure Wi-Fi before placing APs"), ("BYOD", "Employee-owned device"), ("COPE", "Company-owned, personal use allowed"), ("MDM", "Manages and secures mobile devices"), ("Input validation", "Only accept expected input"), ("Code signing", "Proves publisher and integrity"), ("Sandbox", "Isolated place to run untrusted code")],
        traps: ["COPE vs. CYOD: both company-owned; CYOD means picking from a list.", "Static analysis reads code; dynamic analysis runs it."], widget: "" })
    v.push(Lesson { o: "4.2", big: "You can't protect what you don't know you have. Track every asset from purchase to secure disposal.", body: "\n<table><tr><th>Stage</th><th>What happens</th></tr>\n<tr><td><b>Acquisition/procurement</b></td><td>Security reviews products and vendors before buying</td></tr>\n<tr><td><b>Assignment/accounting</b></td><td>Each asset gets an <b>owner</b> (accountable) and a <b>classification</b></td></tr>\n<tr><td><b>Monitoring/tracking</b></td><td>An <b>inventory</b> of assets, plus <b>enumeration</b> (scanning to discover every device, including unknown ones)</td></tr>\n<tr><td><b>Disposal/decommissioning</b></td><td>Remove data securely and document it</td></tr></table>\n<h4>Disposal options</h4>\n<ul><li><b>Sanitization:</b> securely wipe data so the device can be reused.</li>\n<li><b>Destruction:</b> shredding, drilling, degaussing or incinerating. The device is gone.</li>\n<li><b>Certification:</b> a certificate of destruction or sanitization proves it was done (important when a vendor does it).</li>\n<li><b>Data retention:</b> keep data as long as laws or policy require, then dispose of it.</li></ul>\n<p>Deleting files or a quick format does <b>not</b> remove data; it can be recovered.</p>",
        terms: [("Procurement", "Buying, with security review"), ("Asset owner", "Person accountable for an asset"), ("Enumeration", "Discovering every device"), ("Sanitization", "Secure wipe; device reusable"), ("Destruction", "Physically destroy the media"), ("Certificate of destruction", "Proof data was destroyed"), ("Data retention", "How long data must be kept")],
        traps: ["Sanitization keeps the device; destruction doesn't.", "Deleting or formatting isn't secure disposal."], widget: "" })
    v.push(Lesson { o: "4.3", big: "Vulnerability management is a cycle: find weaknesses, rank them, fix or reduce them, confirm the fix, and report.", body: "\n<h4>1. Identify</h4>\n<p><b>Vulnerability scans</b> (credentialed scans log in and see more; non-credentialed see what an attacker sees), <b>application security</b> testing (static analysis, dynamic analysis, <b>package monitoring</b> for vulnerable libraries), <b>threat feeds</b> (<b>OSINT</b>, proprietary/third-party, information-sharing organizations, the <b>dark web</b>), <b>penetration testing</b>, <b>responsible disclosure programs</b> and <b>bug bounties</b>, and <b>system/process audits</b>.</p>\n<h4>2. Analyze</h4>\n<ul><li><b>False positive:</b> reported but not real. <b>False negative:</b> real but missed (more dangerous).</li>\n<li><b>CVE:</b> the ID for a known vulnerability. <b>CVSS:</b> its severity score (0–10).</li>\n<li><b>Prioritize</b> using classification, <b>exposure factor</b>, the environment, business impact and <b>risk tolerance</b>.</li></ul>\n<h4>3. Respond and remediate</h4>\n<p><b>Patching</b>, <b>insurance</b>, <b>segmentation</b>, <b>compensating controls</b> (when you can't patch yet) and <b>exceptions/exemptions</b> (formally accepting the risk for now).</p>\n<h4>4. Validate</h4><p><b>Rescanning</b>, audits and verification that the fix worked.</p>\n<h4>5. Report</h4><p>Share results and trends with management.</p>",
        terms: [("Credentialed scan", "Logs in for a detailed scan"), ("False positive", "Alert for a problem that isn't real"), ("False negative", "A real problem that was missed"), ("CVE", "ID for a known vulnerability"), ("CVSS", "Severity score 0–10"), ("OSINT", "Intelligence from public sources"), ("Bug bounty", "Rewards for reported flaws"), ("Rescan", "Confirms the fix worked")],
        traps: ["CVE identifies; CVSS scores.", "A false negative is worse than a false positive: the attack goes unnoticed."], widget: "" })
    v.push(Lesson { o: "4.4", big: "Monitoring collects data from systems, apps and the network, turns it into alerts, and drives a response. Know what each tool collects.", body: "\n<h4>What to monitor</h4><p><b>Systems</b>, <b>applications</b> and <b>infrastructure</b>.</p>\n<h4>Activities</h4>\n<p><b>Log aggregation</b> (collecting logs in one place), <b>alerting</b>, <b>scanning</b>, <b>reporting</b>, <b>archiving</b> (keeping logs for later), alert <b>response and remediation</b>, <b>quarantine</b> (isolating a system) and <b>alert tuning</b> (reducing false positives).</p>\n<h4>Tools</h4>\n<table><tr><th>Tool</th><th>What it does</th></tr>\n<tr><td><b>SIEM</b></td><td>Collects and correlates logs from everywhere; raises alerts</td></tr>\n<tr><td><b>SCAP</b></td><td>Standards for automatically checking configurations and vulnerabilities</td></tr>\n<tr><td><b>Benchmarks</b></td><td>Secure configuration guides (like CIS) to compare against</td></tr>\n<tr><td><b>Agents vs. agentless</b></td><td>Software on each host vs. remote collection</td></tr>\n<tr><td><b>Antivirus</b></td><td>Detects known malware on endpoints</td></tr>\n<tr><td><b>DLP</b></td><td>Stops sensitive data from leaving</td></tr>\n<tr><td><b>SNMP traps</b></td><td>Devices send alerts on their own (a fan failed)</td></tr>\n<tr><td><b>NetFlow</b></td><td>Traffic metadata: who talked to whom, when, how much</td></tr>\n<tr><td><b>Vulnerability scanners</b></td><td>Find known weaknesses</td></tr></table>",
        terms: [("SIEM", "Collects and correlates logs"), ("Log aggregation", "Logs gathered in one place"), ("Alert tuning", "Adjust rules to reduce false positives"), ("SNMP trap", "Device-initiated alert"), ("NetFlow", "Traffic metadata"), ("DLP", "Blocks sensitive data from leaving"), ("SCAP", "Automated configuration checks")],
        traps: ["NetFlow shows metadata, not packet contents.", "Too many false alerts? Tune the rules; don't turn monitoring off."], widget: "" })
    v.push(Lesson { o: "4.5", big: "Enterprise tools filter traffic, protect email, check devices and watch behavior. Know what each tool stops and where it sits.", body: "\n<h4>Firewalls and IDS/IPS</h4>\n<p>Firewall <b>rules</b> and <b>ACLs</b> allow or deny by IP, port and protocol; rules are read top-down with an implicit deny at the end. A <b>screened subnet</b> holds public servers. IDS/IPS use <b>signatures</b> (known patterns) and <b>trends</b>/anomalies.</p>\n<h4>Web and DNS filtering</h4>\n<p>Web filters can be <b>agent-based</b> or a <b>centralized proxy</b>, using <b>URL scanning</b>, <b>content categorization</b>, <b>block rules</b> and <b>reputation</b>. <b>DNS filtering</b> blocks bad domains by refusing to resolve them.</p>\n<h4>Operating system security</h4>\n<p><b>Group Policy</b> pushes settings to Windows computers. <b>SELinux</b> adds mandatory access control on Linux.</p>\n<h4>Secure protocols</h4>\n<p>Replace insecure protocols: <b>SSH</b> (22) instead of Telnet, <b>HTTPS</b> (443) instead of HTTP, <b>SFTP</b> instead of FTP, <b>LDAPS</b> (636), <b>SNMPv3</b>, <b>DNSSEC</b>. Use secure ports and transport methods.</p>\n<h4>Email security</h4>\n<table><tr><th>Tool</th><th>What it does</th></tr>\n<tr><td><b>SPF</b></td><td>DNS record listing which servers may send mail for the domain</td></tr>\n<tr><td><b>DKIM</b></td><td>Digital signature in each email proves it came from the domain and wasn't changed</td></tr>\n<tr><td><b>DMARC</b></td><td>Policy for messages that fail SPF/DKIM (none, quarantine, reject) plus reports</td></tr>\n<tr><td><b>Gateway</b></td><td>Filters spam, malware and phishing before delivery</td></tr></table>\n<h4>More capabilities</h4>\n<ul><li><b>File integrity monitoring (FIM):</b> alerts when important files change.</li>\n<li><b>DLP:</b> stops sensitive data from leaving.</li>\n<li><b>NAC:</b> checks devices before they join the network.</li>\n<li><b>EDR/XDR:</b> watches endpoint behavior and responds; XDR spans endpoints, network, cloud and email.</li>\n<li><b>User behavior analytics (UBA):</b> spots unusual activity compared with a normal baseline.</li></ul>",
        terms: [("SPF", "Lists allowed sending mail servers"), ("DKIM", "Signs each email"), ("DMARC", "Policy and reports for SPF/DKIM failures"), ("NAC", "Checks devices before network access"), ("FIM", "Alerts on changes to key files"), ("EDR", "Endpoint behavior detection and response"), ("DNS filtering", "Blocks bad domains"), ("Group Policy", "Pushes Windows settings")],
        traps: ["SPF = which servers; DKIM = signature; DMARC = what to do on failure.", "Firewall rules are processed top to bottom; the first match wins."], widget: "" })
    v.push(Lesson { o: "4.6", big: "Identity and access management decides who you are, what you can reach, and for how long, from the day an account is created until it's removed.", body: "\n<h4>Account lifecycle</h4>\n<p><b>Provisioning</b> (create access) and <b>de-provisioning</b> (remove it, right away when someone leaves). <b>Permission assignments</b> follow least privilege. <b>Identity proofing</b> verifies someone is who they say before creating an account. <b>Attestation</b> means managers regularly confirm their staff's access is still right.</p>\n<h4>Federation and single sign-on</h4>\n<table><tr><th>Technology</th><th>Use</th></tr>\n<tr><td><b>SSO</b></td><td>Log in once, use many apps</td></tr>\n<tr><td><b>Federation</b></td><td>Trust between organizations so one identity works across them</td></tr>\n<tr><td><b>SAML</b></td><td>XML-based SSO for web apps</td></tr>\n<tr><td><b>OAuth</b></td><td>Authorization: lets an app access your data with a token, not your password</td></tr>\n<tr><td><b>LDAP</b></td><td>Directory lookups (Active Directory)</td></tr></table>\n<p><b>Interoperability</b>: systems must support the same standards to work together.</p>\n<h4>Access control models</h4>\n<table><tr><th>Model</th><th>Access decided by</th></tr>\n<tr><td><b>Mandatory (MAC)</b></td><td>Labels and clearances set by the system (Secret, Top Secret)</td></tr>\n<tr><td><b>Discretionary (DAC)</b></td><td>The resource's owner</td></tr>\n<tr><td><b>Role-based (RBAC)</b></td><td>The user's job role</td></tr>\n<tr><td><b>Rule-based</b></td><td>Rules set by an admin (firewall-style)</td></tr>\n<tr><td><b>Attribute-based (ABAC)</b></td><td>Many attributes: department, location, device, time</td></tr>\n<tr><td><b>Time-of-day restrictions</b></td><td>When access is allowed</td></tr></table>\n<h4>Multifactor authentication</h4>\n<p>Factors: something you <b>know</b> (password, PIN), <b>have</b> (phone, hard/soft token, security key), <b>are</b> (biometrics) and <b>somewhere you are</b> (location). MFA needs <b>different categories</b>.</p>\n<h4>Passwords</h4>\n<p>Length, complexity, no reuse, expiration and age, <b>password managers</b>, and <b>passwordless</b> login (passkeys, biometrics).</p>\n<h4>Privileged access management</h4>\n<p><b>Just-in-time permissions</b> (admin rights only when needed), <b>password vaulting</b> (admin passwords locked in a vault and checked out) and <b>ephemeral credentials</b> (temporary, auto-expiring).</p>",
        terms: [("De-provisioning", "Removing access when someone leaves"), ("Federation", "Trust between organizations"), ("SAML", "XML-based web SSO"), ("OAuth", "Token-based authorization"), ("RBAC", "Access by job role"), ("MAC", "Labels and clearances"), ("ABAC", "Access by many attributes"), ("Just-in-time", "Admin rights only when needed")],
        traps: ["Password + PIN is not MFA (both are something you know).", "OAuth is authorization, not authentication.", "RBAC (role) vs. rule-based (admin rules)."], widget: "" })
    v.push(Lesson { o: "4.7", big: "Automation does security tasks the same way every time, faster than people can. It also adds complexity, cost and new single points of failure.", body: "\n<h4>Use cases</h4>\n<p>User and resource <b>provisioning</b>, <b>guardrails</b> (automatic limits that block insecure settings), <b>security groups</b>, <b>ticket creation</b>, <b>escalation</b>, <b>enabling/disabling services and access</b>, <b>continuous integration and testing</b>, and <b>APIs</b> that connect tools together.</p>\n<h4>Benefits</h4>\n<p>Efficiency and time saving, <b>enforced baselines</b>, <b>standard infrastructure configurations</b>, scaling securely, keeping employees (less boring work), faster <b>reaction time</b>, and acting as a <b>workforce multiplier</b>.</p>\n<h4>Other considerations</h4>\n<p><b>Complexity</b>, <b>cost</b>, <b>single point of failure</b>, <b>technical debt</b> (quick fixes that pile up) and <b>ongoing supportability</b>.</p>\n<p><b>Orchestration</b> ties many automated tasks into one workflow (for example, a SOAR platform that isolates a host, opens a ticket and notifies the team when an alert fires).</p>",
        terms: [("Guardrails", "Automatic limits on insecure changes"), ("Continuous integration", "Auto-build and test every change"), ("Workforce multiplier", "Automation multiplies what staff can do"), ("Technical debt", "Future cost of shortcuts"), ("Orchestration", "Many automated steps in one workflow")],
        traps: ["Automation reduces workload but doesn't remove cost, complexity or the need for staff."], widget: "" })
    v.push(Lesson { o: "4.8", big: "Incident response follows a fixed order. Digital forensics protects evidence so it holds up later.", body: "\n<h4>The process (in order)</h4>\n<ol><li><b>Preparation:</b> plans, tools, training and contacts ready before anything happens.</li>\n<li><b>Detection:</b> notice that something is happening (alerts, reports).</li>\n<li><b>Analysis:</b> confirm it's real, how bad it is, what's affected.</li>\n<li><b>Containment:</b> stop the spread (isolate hosts, disable accounts).</li>\n<li><b>Eradication:</b> remove the cause (malware, attacker access, the vulnerability).</li>\n<li><b>Recovery:</b> restore systems to normal and watch them.</li>\n<li><b>Lessons learned:</b> review what happened and improve.</li></ol>\n<h4>Training and testing</h4>\n<p>Train staff on their roles. Test with <b>tabletop exercises</b> (discussion) and <b>simulations</b> (realistic practice).</p>\n<h4>Other activities</h4>\n<p><b>Root cause analysis</b> finds the underlying cause. <b>Threat hunting</b> searches for attackers who haven't set off alerts.</p>\n<h4>Digital forensics</h4>\n<table><tr><th>Term</th><th>Meaning</th></tr>\n<tr><td><b>Legal hold</b></td><td>Preserve data that may matter for a lawsuit; suspend deletion</td></tr>\n<tr><td><b>Chain of custody</b></td><td>Record of who handled evidence, when and why</td></tr>\n<tr><td><b>Acquisition</b></td><td>Collecting evidence, most volatile first (memory before disk)</td></tr>\n<tr><td><b>Preservation</b></td><td>Work on verified copies (hashes) so the original stays unchanged</td></tr>\n<tr><td><b>Reporting</b></td><td>Documenting findings</td></tr>\n<tr><td><b>E-discovery</b></td><td>Finding and handing over electronic data for legal cases</td></tr></table>",
        terms: [("Containment", "Stop the spread"), ("Eradication", "Remove the cause"), ("Recovery", "Back to normal operation"), ("Lessons learned", "Review and improve"), ("Chain of custody", "Who handled evidence and when"), ("Legal hold", "Preserve data for legal reasons"), ("Root cause analysis", "Find the underlying cause"), ("Threat hunting", "Proactively search for attackers")],
        traps: ["Containment comes before eradication: stop the spread before cleaning up.", "Collect the most volatile evidence (RAM) first."], widget: "ir" })
    v.push(Lesson { o: "4.9", big: "Investigations depend on picking the right data source. Know what each log or tool can and can't show.", body: "\n<h4>Log data</h4>\n<table><tr><th>Log</th><th>Shows</th></tr>\n<tr><td><b>Firewall</b></td><td>Allowed and blocked connections by IP and port</td></tr>\n<tr><td><b>Application</b></td><td>Events inside an app (errors, user actions)</td></tr>\n<tr><td><b>Endpoint</b></td><td>Activity on a device (processes, EDR detections)</td></tr>\n<tr><td><b>OS-specific security</b></td><td>Logins, failed logins, privilege use (Windows Security log)</td></tr>\n<tr><td><b>IPS/IDS</b></td><td>Detected or blocked attacks and the signatures matched</td></tr>\n<tr><td><b>Network</b></td><td>Router and switch events, traffic flows</td></tr>\n<tr><td><b>Metadata</b></td><td>Data about data: timestamps, authors, GPS in photos, email headers</td></tr></table>\n<h4>Other sources</h4>\n<ul><li><b>Vulnerability scans:</b> which weaknesses existed.</li>\n<li><b>Automated reports</b> and <b>dashboards:</b> summaries and trends at a glance.</li>\n<li><b>Packet captures:</b> the full contents of network traffic (the most detail).</li></ul>",
        terms: [("Firewall log", "Allowed/denied connections"), ("OS security log", "Logins and failures"), ("IPS/IDS log", "Detected or blocked attacks"), ("Metadata", "Data about data"), ("Packet capture", "Full traffic contents"), ("Dashboard", "Visual summary")],
        traps: ["Need exact traffic contents? Packet capture, not NetFlow or firewall logs.", "Failed logins live in the OS security log."], widget: "" })
    v.push(Lesson { o: "5.1", big: "Governance is the rulebook: policies say what, standards say exactly how much, procedures say step by step, guidelines suggest. People in defined roles carry it out.", body: "\n<h4>The document types</h4>\n<table><tr><th>Type</th><th>Mandatory?</th><th>Examples</th></tr>\n<tr><td><b>Policies</b></td><td>Yes: high-level rules</td><td>Acceptable use (AUP), information security, business continuity, disaster recovery, incident response, software development lifecycle (SDLC), change management</td></tr>\n<tr><td><b>Standards</b></td><td>Yes: specific requirements</td><td>Password (14+ characters), access control, physical security, encryption</td></tr>\n<tr><td><b>Procedures</b></td><td>Yes: step-by-step</td><td>Change management, onboarding/offboarding, playbooks</td></tr>\n<tr><td><b>Guidelines</b></td><td>No: recommendations</td><td>Best-practice advice</td></tr></table>\n<h4>External considerations</h4>\n<p>Regulatory, legal, industry, and local/regional, national and global requirements. Governance documents need regular <b>monitoring and revision</b>.</p>\n<h4>Governance structures</h4>\n<p>Boards, committees, government entities, and <b>centralized vs. decentralized</b> governance.</p>\n<h4>Roles for systems and data</h4>\n<table><tr><th>Role</th><th>Job</th></tr>\n<tr><td><b>Owner</b></td><td>Accountable; decides classification and who gets access</td></tr>\n<tr><td><b>Controller</b></td><td>Decides why and how personal data is processed</td></tr>\n<tr><td><b>Processor</b></td><td>Processes data for the controller</td></tr>\n<tr><td><b>Custodian/steward</b></td><td>Day-to-day care: backups, permissions, data quality</td></tr></table>",
        terms: [("Policy", "High-level mandatory rule"), ("Standard", "Specific mandatory requirement"), ("Procedure", "Step-by-step instructions"), ("Guideline", "Recommendation, not required"), ("AUP", "What users may do on company systems"), ("Data owner", "Accountable for data"), ("Data custodian", "Handles data day to day"), ("Processor", "Processes data for the controller")],
        traps: ["Guidelines are the only optional document type.", "Owner is accountable; custodian does the daily work."], widget: "" })
    v.push(Lesson { o: "5.2", big: "Risk management finds risks, measures them, and decides what to do. Know the formulas, the four strategies and the recovery metrics.", body: "\n<h4>The process</h4>\n<p><b>Identify</b> risks, <b>assess</b> them (ad hoc, recurring, one-time or continuous), <b>analyze</b> them, record them in a <b>risk register</b> (with key risk indicators, risk owners and thresholds), choose a strategy and <b>report</b>.</p>\n<h4>Qualitative vs. quantitative</h4>\n<p><b>Qualitative:</b> high/medium/low using judgment, likelihood and impact. <b>Quantitative:</b> dollar values.</p>\n<table><tr><th>Term</th><th>Meaning</th></tr>\n<tr><td><b>Exposure factor (EF)</b></td><td>Percent of the asset lost in one event</td></tr>\n<tr><td><b>SLE</b> (single loss expectancy)</td><td>Asset value × EF = cost of one event</td></tr>\n<tr><td><b>ARO</b> (annualized rate of occurrence)</td><td>How many times per year it's expected</td></tr>\n<tr><td><b>ALE</b> (annualized loss expectancy)</td><td><b>SLE × ARO</b> = expected yearly loss</td></tr></table>\n<h4>Appetite and tolerance</h4>\n<p><b>Risk appetite</b> is how much risk the organization wants to take (<b>expansionary</b>, <b>conservative</b> or <b>neutral</b>). <b>Risk tolerance</b> is how much variation from that it can accept.</p>\n<h4>Strategies</h4>\n<table><tr><th>Strategy</th><th>Example</th></tr>\n<tr><td><b>Transfer</b></td><td>Buy insurance or outsource</td></tr>\n<tr><td><b>Accept</b></td><td>Live with it (formally, with an <b>exemption</b> or <b>exception</b>)</td></tr>\n<tr><td><b>Avoid</b></td><td>Stop doing the risky thing</td></tr>\n<tr><td><b>Mitigate</b></td><td>Add controls to reduce it</td></tr></table>\n<h4>Business impact analysis (BIA)</h4>\n<table><tr><th>Metric</th><th>Meaning</th></tr>\n<tr><td><b>RTO</b> (recovery time objective)</td><td>How fast it must be back up</td></tr>\n<tr><td><b>RPO</b> (recovery point objective)</td><td>How much data loss (in time) is acceptable</td></tr>\n<tr><td><b>MTTR</b> (mean time to repair)</td><td>Average time to fix</td></tr>\n<tr><td><b>MTBF</b> (mean time between failures)</td><td>Average time it runs before failing</td></tr></table>",
        terms: [("SLE", "Asset value × exposure factor"), ("ARO", "Times per year expected"), ("ALE", "SLE × ARO"), ("Risk transfer", "Insurance or outsourcing"), ("Risk avoidance", "Stop the activity"), ("Risk register", "List of risks, owners, responses"), ("RTO", "Time to be back up"), ("RPO", "Acceptable data loss in time"), ("MTBF", "Average time between failures")],
        traps: ["RTO is about time to restore; RPO is about how much data you lose.", "ALE uses SLE × ARO, not asset value × ARO (unless EF is 100%)."], widget: "ale" })
    v.push(Lesson { o: "5.3", big: "Vendors can bring risk in with them. Check them before signing, put protections in the contract, and keep watching them.", body: "\n<h4>Vendor assessment</h4>\n<p><b>Penetration testing</b>, a <b>right-to-audit clause</b>, <b>evidence of internal audits</b>, <b>independent assessments</b> and <b>supply chain analysis</b>.</p>\n<h4>Vendor selection</h4>\n<p><b>Due diligence</b> (research before choosing) and checking for <b>conflicts of interest</b>.</p>\n<h4>Agreement types</h4>\n<table><tr><th>Agreement</th><th>Purpose</th></tr>\n<tr><td><b>SLA</b> (service-level agreement)</td><td>Measurable service targets (99.9% uptime) and penalties</td></tr>\n<tr><td><b>MOA</b> (memorandum of agreement)</td><td>Formal agreement on responsibilities, more binding than an MOU</td></tr>\n<tr><td><b>MOU</b> (memorandum of understanding)</td><td>Shared intent; usually not legally binding</td></tr>\n<tr><td><b>MSA</b> (master service agreement)</td><td>General terms for all future work</td></tr>\n<tr><td><b>SOW / work order</b></td><td>Specific tasks, deliverables and timeline for one job</td></tr>\n<tr><td><b>NDA</b> (non-disclosure agreement)</td><td>Keep shared information confidential</td></tr>\n<tr><td><b>BPA</b> (business partners agreement)</td><td>Terms of a business partnership</td></tr></table>\n<h4>Ongoing</h4>\n<p><b>Vendor monitoring</b>, <b>questionnaires</b>, and <b>rules of engagement</b> (what a tester or vendor may do, when and how).</p>",
        terms: [("SLA", "Measurable service levels"), ("MOU", "Non-binding statement of intent"), ("MSA", "General terms for future work"), ("SOW", "Details of one specific job"), ("NDA", "Keep information secret"), ("Right-to-audit", "Customer may inspect vendor controls"), ("Due diligence", "Research before choosing a vendor"), ("Rules of engagement", "Limits on what testers may do")],
        traps: ["MSA (general terms) vs. SOW (one project's details).", "MOU is usually not legally binding."], widget: "" })
    v.push(Lesson { o: "5.4", big: "Compliance means meeting laws, regulations and contracts, proving it, and protecting personal data the way privacy laws require.", body: "\n<h4>Reporting</h4><p><b>Internal</b> (to management and the board) and <b>external</b> (to regulators and partners).</p>\n<h4>Consequences of non-compliance</h4>\n<p><b>Fines</b>, <b>sanctions</b>, <b>reputational damage</b>, <b>loss of license</b> and <b>contractual impacts</b>.</p>\n<h4>Compliance monitoring</h4>\n<p><b>Due diligence/care</b>, <b>attestation and acknowledgement</b> (formally confirming requirements are met), internal and external checks, and <b>automation</b>.</p>\n<h4>Privacy</h4>\n<ul><li>Legal implications at local/regional, national and global levels (GDPR in the EU, for example).</li>\n<li><b>Data subject:</b> the person the data is about.</li>\n<li><b>Controller vs. processor:</b> the controller decides why and how; the processor acts for the controller.</li>\n<li><b>Ownership</b>, <b>data inventory and retention</b> (know what you hold and keep it only as long as needed).</li>\n<li><b>Right to be forgotten:</b> data subjects can ask for their data to be erased.</li></ul>",
        terms: [("Attestation", "Formal confirmation of compliance"), ("Data subject", "The person the data is about"), ("Right to be forgotten", "Ask for personal data to be erased"), ("Data inventory", "Record of what data you hold"), ("External reporting", "Reports to regulators/outsiders"), ("Sanctions", "Penalties for non-compliance")],
        traps: ["The data subject is the person, not the company.", "Controller decides; processor follows instructions."], widget: "" })
    v.push(Lesson { o: "5.5", big: "Audits check that controls exist and work; penetration tests try to break in. Know who does each and how much the tester is told.", body: "\n<h4>Attestation</h4><p>A formal statement, often by an auditor, that controls meet requirements.</p>\n<h4>Internal and external</h4>\n<ul><li><b>Internal:</b> compliance checks, the <b>audit committee</b> (oversees audits, reports to the board) and <b>self-assessments</b>.</li>\n<li><b>External:</b> <b>regulatory</b> audits, <b>examinations</b>, <b>assessments</b> and independent <b>third-party audits</b>.</li></ul>\n<h4>Penetration testing</h4>\n<table><tr><th>Type</th><th>Meaning</th></tr>\n<tr><td><b>Physical</b></td><td>Testing locks, guards, tailgating</td></tr>\n<tr><td><b>Offensive</b> (red team)</td><td>Attacks like a real adversary</td></tr>\n<tr><td><b>Defensive</b> (blue team)</td><td>Detects and responds to the attack</td></tr>\n<tr><td><b>Integrated</b> (purple team)</td><td>Offense and defense working together to improve</td></tr></table>\n<table><tr><th>Environment</th><th>Tester is given</th></tr>\n<tr><td><b>Known</b> (white box)</td><td>Full details: diagrams, code, credentials</td></tr>\n<tr><td><b>Partially known</b> (gray box)</td><td>Some information</td></tr>\n<tr><td><b>Unknown</b> (black box)</td><td>Nothing; like an outside attacker</td></tr></table>\n<h4>Reconnaissance</h4>\n<p><b>Passive:</b> gathering information without touching the target (public websites, social media, DNS lookups). <b>Active:</b> interacting with the target (port scans, vulnerability scans).</p>",
        terms: [("Known environment", "Tester gets full info (white box)"), ("Unknown environment", "Tester gets nothing (black box)"), ("Partially known", "Some info (gray box)"), ("Passive recon", "No contact with the target"), ("Active recon", "Touches the target (scans)"), ("Audit committee", "Oversees audits for the board"), ("Third-party audit", "Independent outside audit")],
        traps: ["Port scanning is active recon, not passive.", "Red = offense, blue = defense, purple = both together."], widget: "" })
    v.push(Lesson { o: "5.6", big: "People are the biggest target. Awareness programs teach them to spot and report attacks, and they measure whether behavior actually improves.", body: "\n<h4>Phishing</h4>\n<p><b>Campaigns</b> (simulated phishing emails), <b>recognizing</b> phishing attempts, and <b>responding to reported</b> suspicious messages. Employees should report through the official process, not forward, reply or click.</p>\n<h4>Anomalous behavior recognition</h4>\n<p>Spotting behavior that is <b>risky</b>, <b>unexpected</b> or <b>unintentional</b> (like a coworker suddenly copying large amounts of data at odd hours).</p>\n<h4>User guidance and training topics</h4>\n<p>Policy and handbooks, <b>situational awareness</b>, <b>insider threat</b>, <b>password management</b>, <b>removable media and cables</b> (don't plug in found USB drives or cables), <b>social engineering</b>, <b>operational security (OPSEC)</b>: not leaking small details such as badges in photos, and <b>hybrid/remote work environments</b>.</p>\n<h4>Reporting and monitoring</h4>\n<p><b>Initial</b> and <b>recurring</b> training and measurement. Good metrics: phishing click rates going down and report rates going up.</p>\n<h4>Program development and execution</h4>\n<p>Plan the program, run it on a schedule, and adjust based on results.</p>",
        terms: [("Phishing campaign", "Simulated phishing to train staff"), ("Anomalous behavior", "Risky, unexpected or unintentional actions"), ("OPSEC", "Protecting small details attackers could use"), ("Insider threat training", "Spotting risks from people inside"), ("Recurring training", "Repeated on a schedule")],
        traps: ["Best response to a suspicious email: report it through the official process.", "Success is measured by behavior (clicks and reports), not by how much training was given."], widget: "" })
    v
}

fn obj_list() -> Vec<(str, str)> {
    [("1.1", "Security controls"), ("1.2", "Fundamental security concepts"), ("1.3", "Change management"), ("1.4", "Cryptographic solutions"), ("2.1", "Threat actors and motivations"), ("2.2", "Threat vectors and attack surfaces"), ("2.3", "Vulnerability types"), ("2.4", "Indicators of malicious activity"), ("2.5", "Mitigation techniques"), ("3.1", "Architecture models"), ("3.2", "Securing enterprise infrastructure"), ("3.3", "Protecting data"), ("3.4", "Resilience and recovery"), ("4.1", "Securing computing resources"), ("4.2", "Asset management"), ("4.3", "Vulnerability management"), ("4.4", "Alerting and monitoring"), ("4.5", "Enterprise security capabilities"), ("4.6", "Identity and access management"), ("4.7", "Automation and orchestration"), ("4.8", "Incident response"), ("4.9", "Data sources for investigations"), ("5.1", "Security governance"), ("5.2", "Risk management"), ("5.3", "Third-party risk"), ("5.4", "Compliance"), ("5.5", "Audits and assessments"), ("5.6", "Security awareness")]
}

fn tips() -> Vec<(str, str)> {
    [("Every wrong answer looks right", "All four options are real security terms that fit the topic. You can't throw out answers because they sound silly. You have to know why the right one fits <i>this</i> scenario."),
     ("Most questions are scenarios", "Expect \"A security analyst notices…\" or \"A company wants to…\". Read the last sentence first so you know what's being asked, then read the scenario for clues."),
     ("Watch the key words: BEST, FIRST, MOST likely, NEXT", "Several answers can be true. The question wants the best one for this situation. In incident response the order matters, and in mitigation the best answer usually fixes the cause, not the symptom."),
     ("Find the clue words", "Scenarios hide a giveaway: \"can't deny\" means non-repudiation, \"from two countries ten minutes apart\" means impossible travel, \"cheapest after a disaster\" means a cold site. Underline them."),
     ("Expect performance-based questions (PBQs)", "The exam also has hands-on tasks: matching items, ordering steps, reading logs or firewall rules. They often come first. If one is slow, flag it and come back. The lessons' games and the ordering questions here are the best practice for them."),
     ("Don't leave anything blank", "There's no penalty for guessing. Answer every question."),
     ("Pace yourself", "Up to 90 questions in 90 minutes is about a minute each, and PBQs take longer. Flag anything slow and return at the end."),
     ("Know the score scale", "CompTIA reports a scaled score from 100 to 900, and 750 passes. It isn't a percentage, so aim for 85% or better in practice for a cushion.")]
}
