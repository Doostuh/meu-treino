using Toybox.Application as App;
using Toybox.System as Sys;
using Toybox.Activity as Act;
using Toybox.UserProfile as UP;
using Toybox.Attention as Att;
using Toybox.WatchUi as Ui;
using Toybox.Lang;
using Toybox.Time;

const M_NOSYNC = 0;
const M_PICK = 1;
const M_SET = 2;
const M_REST = 3;
const M_TIMED = 4;
const M_ALLDONE = 5;
const M_PAIN = 6;
const M_SUM = 7;
const M_RIR = 8;

// Índices de cada série da fila
const Q_KEY = 0;
const Q_NAME = 1;
const Q_SETNO = 2;
const Q_NSETS = 3;
const Q_KG = 4;
const Q_REPS = 5;
const Q_REST = 6;
const Q_TIME = 7;
const Q_STEP = 8;
const Q_SIDES = 9;
const Q_HOLDS = 10;
const Q_IMG = 11;
const Q_ALTS = 12;
const Q_LO = 13;
const Q_HI = 14;

const T_NONE = 0;
const T_COUNT = 2;
const T_RUN = 3;
const T_GAP = 4;
const T_OVER = 5;

class Model {
    var hasPhone = false;
    var lastPhone = 0;
    // treinos preparados pelo celular (A a E) e escolha na tela inicial
    var plans = [];
    var nextKey = "A";
    var pick = 0;
    var spine = false;
    // RIR: pergunta depois de cada série e ajusta a próxima na hora
    var askRir = true;
    var tr = 2;
    var rirAsk = null;   // [chave, slot, kg, reps, lo, hi, passo]
    var rirVal = 2;
    var rirNote = null;
    // treino em andamento
    var active = false;
    var wk = "";
    var q = [];
    var done = 0;
    var total = 0;
    var ov = {};
    // descanso
    var restEnd = 0;
    var restDur = 0;
    var warned10 = false;
    var last = null;      // última série feita: [chave, nome, kg, reps]
    // exercício por tempo
    var tm = T_NONE;
    var tmT0 = 0;
    var tmSide = 1;
    var tmHold = 1;
    var tmLast = -1;
    // FC
    var hr = null;
    var demoHr = null;
    var zones = null;
    var setHrSum = 0;
    var setHrN = 0;
    var setHrMax = 0;
    // fim
    var painMode = false;
    var pain = 0;
    var sum = null;
    var flash = null;
    var flashUntil = 0;
    // passo a passo do exercício atual (vem do celular)
    var hw = null;
    var hwName = "";

    function initialize() {
        try { zones = UP.getHeartRateZones(UP.HR_ZONE_SPORT_GENERIC); } catch (e) { zones = null; }
        var pl = App.Storage.getValue("pl");
        if (pl instanceof Lang.Array) { plans = pl; }
        var st = App.Storage.getValue("st2");
        if (st instanceof Lang.Dictionary) { restore(st); }
        pickNext();
    }

    function now() { return Sys.getTimer(); }

    function mode() {
        if (sum != null) { return M_SUM; }
        if (painMode) { return M_PAIN; }
        if (rirAsk != null && active) { return M_RIR; }
        if (!active) { return plansReady() ? M_PICK : M_NOSYNC; }
        if (tm != T_NONE) { return M_TIMED; }
        if (restEnd > now() && q.size() > 0) { return M_REST; }
        if (q.size() == 0) { return M_ALLDONE; }
        return M_SET;
    }

    function cur() { return q.size() > 0 ? q[0] : null; }

    function curKg() {
        var it = cur();
        if (it == null) { return 0; }
        var o = ov[it[Q_KEY]];
        return o != null ? o[0] : toInt(it[Q_KG], 0);
    }

    function curReps() {
        var it = cur();
        if (it == null) { return 0; }
        var o = ov[it[Q_KEY]];
        return o != null ? o[1] : toInt(it[Q_REPS], 0);
    }

    function adjustKg(dir) {
        var it = cur();
        if (it == null || toInt(it[Q_TIME], 0) > 0) { return; }
        var st = toInt(it[Q_STEP], 250);
        if (st <= 0) { st = 250; }
        var kg = curKg() + dir * st;
        if (kg < 0) { kg = 0; }
        ov[it[Q_KEY]] = [kg, curReps()];
    }

    function epoch() { return Time.now().value(); }

    // fim do descanso em hora "de relógio" (segundos desde 1970): igual no celular e no relógio
    function restEndEpoch() { return epoch() + restLeft(); }

    function restLeft() {
        var l = restEnd - now();
        return l > 0 ? (l + 999) / 1000 : 0;
    }

    function pickNext() {
        for (var i = 0; i < plans.size(); i++) {
            if (plans[i] != null && toStr(plans[i]["k"], "").equals(nextKey)) { pick = i; return; }
        }
        pick = 0;
    }

    function plansReady() {
        if (plans.size() == 0) { return false; }
        for (var k = 0; k < plans.size(); k++) { if (plans[k] == null) { return false; } }
        return true;
    }

    function planAt(i) {
        var n = plans.size();
        if (n == 0) { return null; }
        return plans[((i % n) + n) % n];
    }

    // ---------- estado vindo do celular (o celular sempre manda) ----------
    function applyState(d, outboxEmpty) {
        hasPhone = true;
        lastPhone = now();
        if (d["nk"] != null) { nextKey = toStr(d["nk"], nextKey); if (!active) { pickNext(); } }
        if (d["pl"] instanceof Lang.Array) {
            plans = d["pl"];
            try { App.Storage.setValue("pl", plans); } catch (e) { }
            if (!active) { pickNext(); }
        }
        if (d["sp"] != null) { spine = toInt(d["sp"], 0) == 1; }
        if (d["ar"] != null) { askRir = toInt(d["ar"], 1) == 1; }
        if (d["tr"] != null) { tr = toInt(d["tr"], 2); }
        var ac = toInt(d["ac"], 0) == 1;
        if (!ac) {
            if (active && outboxEmpty) {
                // concluído ou descartado no celular
                var fx = d["fx"];
                stopLocal();
                if (fx instanceof Lang.Dictionary) { finishLocal(fx, true); } else { gRec.finish(gRec.sets > 0); }
            }
            persist();
            return;
        }
        if (!outboxEmpty) { return; }
        var nwk = toStr(d["wk"], "");
        if (!active || !nwk.equals(wk)) {
            ov = {};
            restEnd = 0;
            tm = T_NONE;
            last = null;
            sum = null;
            painMode = false;
            if (active && gRec.isOn()) { gRec.finish(gRec.sets > 0); }
        }
        active = true;
        wk = nwk;
        done = toInt(d["dn"], 0);
        total = toInt(d["to"], 0);
        var nq = d["q"];
        var qh = d["qh"];
        if (!(nq instanceof Lang.Array) && qh instanceof Lang.Array && qh.size() > 0) {
            // só o começo da fila veio: encaixa na fila que o relógio já tem
            var k0 = qh[0][Q_KEY];
            var pos = -1;
            for (var i = 0; i < q.size(); i++) { if (q[i][Q_KEY].equals(k0)) { pos = i; break; } }
            if (pos < 0) {
                gLink.hello();
            } else {
                var oldK = q.size() > 0 ? q[0][Q_KEY] : null;
                if (pos > 0) { q = q.slice(pos, q.size()); }
                for (var h = 0; h < qh.size(); h++) {
                    for (var j = 0; j < q.size(); j++) {
                        if (q[j][Q_KEY].equals(qh[h][Q_KEY])) {
                            var it = qh[h];
                            var keep = q[j];
                            q[j] = [it[0], it[1], it[2], it[3], it[4], it[5], it[6], it[7], it[8], it[9], it[10],
                                    keep.size() > Q_IMG ? keep[Q_IMG] : "", keep.size() > Q_ALTS ? keep[Q_ALTS] : []];
                            break;
                        }
                    }
                }
                if (tm != T_NONE && (oldK == null || !oldK.equals(k0))) { tm = T_NONE; }
            }
        }
        if (nq instanceof Lang.Array) {
            var oldKey = q.size() > 0 ? q[0][Q_KEY] : null;
            q = nq;
            var newKey = q.size() > 0 ? q[0][Q_KEY] : null;
            if (tm != T_NONE && (newKey == null || oldKey == null || !newKey.equals(oldKey))) { tm = T_NONE; }
        }
        var rl = toInt(d["rl"], 0);
        if (d["re"] != null) { rl = toInt(d["re"], 0) - epoch(); if (rl < 0) { rl = 0; } }
        var mine = restLeft();
        if (rl > 0) {
            var df = mine - rl;
            if (df < 0) { df = -df; }
            if (mine == 0 || df > 1) {
                restEnd = now() + rl * 1000;
                restDur = toInt(d["rd"], rl);
                if (restDur < rl) { restDur = rl; }
                warned10 = rl <= 10;
            }
        } else if (mine > 0) {
            restEnd = 0;
        }
        if (d["hw"] instanceof Lang.Array) { hw = d["hw"]; }
        if (!gRec.isOn()) { gRec.start("Treino " + wk); }
        persist();
    }

    // um treino preparado por mensagem (mensagens pequenas passam melhor pelo Bluetooth)
    function applyPlan(d) {
        var i = toInt(d["i"], -1);
        var of = toInt(d["of"], 0);
        if (i < 0 || of <= 0) { return; }
        if (plans.size() != of) {
            var np = [];
            for (var j = 0; j < of; j++) { np.add(j < plans.size() ? plans[j] : null); }
            plans = np;
        }
        plans[i] = {"k" => d["k"], "n" => d["n"], "x" => d["x"], "q" => d["q"]};
        hasPhone = true;
        lastPhone = now();
        var ok = true;
        for (var k = 0; k < plans.size(); k++) { if (plans[k] == null) { ok = false; } }
        if (ok) {
            try { App.Storage.setValue("pl", plans); } catch (e) { }
            if (!active) { pickNext(); }
        }
    }

    function howLines(name) {
        if (hw == null) { return null; }
        for (var i = 0; i < hw.size(); i++) {
            var e = hw[i];
            if (e instanceof Lang.Array && e.size() > 1 && toStr(e[0], "").equals(name) && e[1] instanceof Lang.Array && e[1].size() > 0) { return e[1]; }
        }
        return null;
    }

    // exercícios que vêm pela frente (o atual primeiro), sem repetir: [nome, imagem]
    function upcoming(n) {
        var out = [];
        var names = {};
        for (var i = 0; i < q.size() && out.size() < n; i++) {
            var nm = toStr(q[i][Q_NAME], "");
            if (names[nm] == null) {
                names[nm] = true;
                out.add([nm, q[i].size() > Q_IMG ? toStr(q[i][Q_IMG], "") : ""]);
            }
        }
        return out;
    }

    function curImg() {
        var it = cur();
        if (it == null || it.size() <= Q_IMG) { return ""; }
        return toStr(it[Q_IMG], "");
    }

    function curAlts() {
        var it = cur();
        if (it == null || it.size() <= Q_ALTS || !(it[Q_ALTS] instanceof Lang.Array)) { return []; }
        return it[Q_ALTS];
    }

    function slotOf(key) { return key.substring(0, key.find("#")); }

    // aparelho ocupado: troca as séries que faltam deste exercício por um parecido
    function swapTo(i) {
        var it = cur();
        var alts = curAlts();
        if (it == null || i >= alts.size()) { return; }
        var a = alts[i];
        var key = it[Q_KEY];
        var slot = slotOf(key);
        for (var j = 0; j < q.size(); j++) {
            if (slotOf(q[j][Q_KEY]).equals(slot)) {
                var n = q[j];
                var nn = [n[0], a[0], n[2], n[3], toInt(a[2], 0), n[5], n[6], n[7], n[8], n[9], n[10], toStr(a[1], ""), []];
                q[j] = nn;
                ov.remove(n[0]);
            }
        }
        gLink.send({"t" => "swap", "wk" => wk, "k" => key, "to" => a[0]});
        flash = "Trocado";
        flashUntil = now() + 2000;
        persist();
    }

    // aparelho ocupado: faz o próximo exercício e volta a este depois
    function later() {
        var it = cur();
        if (it == null) { return false; }
        var key = it[Q_KEY];
        var slot = slotOf(key);
        var mine = [];
        var rest = [];
        for (var j = 0; j < q.size(); j++) {
            if (slotOf(q[j][Q_KEY]).equals(slot)) { mine.add(q[j]); } else { rest.add(q[j]); }
        }
        if (rest.size() == 0) { return false; }
        var ns = slotOf(rest[0][Q_KEY]);
        var nq = [];
        var placed = false;
        for (var k = 0; k < rest.size(); k++) {
            nq.add(rest[k]);
            var nextIsOther = k + 1 >= rest.size() || !slotOf(rest[k + 1][Q_KEY]).equals(ns);
            if (!placed && slotOf(rest[k][Q_KEY]).equals(ns) && nextIsOther) {
                for (var m = 0; m < mine.size(); m++) { nq.add(mine[m]); }
                placed = true;
            }
        }
        q = nq;
        tm = T_NONE;
        restEnd = 0;
        gLink.send({"t" => "later", "wk" => wk, "k" => key});
        persist();
        return true;
    }

    // ---------- ações ----------
    function startPicked() {
        var p = planAt(pick);
        if (p == null) { return; }
        var x = p["x"];
        var items = p["q"];
        var nq = [];
        for (var i = 0; i < items.size(); i++) {
            var it = items[i];
            var nm = x[toInt(it[1], 0)];
            nq.add([it[0], nm[0], it[2], it[3], it[4], it[5], it[6], it[7], nm[1], nm[2], nm[3],
                    nm.size() > 4 ? nm[4] : "", nm.size() > 5 ? nm[5] : [],
                    nm.size() > 6 ? nm[6] : 0, nm.size() > 7 ? nm[7] : 0]);
        }
        active = true;
        wk = toStr(p["k"], "");
        if (p["tr"] != null) { tr = toInt(p["tr"], 2); }
        rirAsk = null;
        q = nq;
        total = nq.size();
        done = 0;
        ov = {};
        restEnd = 0;
        tm = T_NONE;
        last = null;
        sum = null;
        painMode = false;
        gRec.start("Treino " + wk);
        gLink.send({"t" => "start", "wk" => wk});
        vibe([80, 150]);
        persist();
    }

    function doneSet(reps) {
        var it = cur();
        if (it == null) { return; }
        var key = it[Q_KEY];
        var kg = curKg();
        if (reps == null) { reps = curReps(); }
        var rest = toInt(it[Q_REST], 0);
        var avg = setHrN > 0 ? setHrSum / setHrN : 0;
        gLink.send({"t" => "done", "wk" => wk, "k" => key, "kg" => kg, "r" => reps, "rs" => rest, "re" => epoch() + rest, "hr" => avg, "hx" => setHrMax});
        gRec.setLap(kg, reps);
        // mudou a carga? as próximas séries do mesmo exercício já vêm com ela
        var ik = toInt(it[Q_KG], 0);
        if (kg != ik && toInt(it[Q_TIME], 0) == 0) {
            var slot = key.substring(0, key.find("#"));
            for (var i = 1; i < q.size(); i++) {
                var k2 = q[i][Q_KEY];
                if (k2.substring(0, k2.find("#")).equals(slot)) {
                    var o2 = ov[k2];
                    ov[k2] = [kg, o2 != null ? o2[1] : toInt(q[i][Q_REPS], 0)];
                }
            }
        }
        last = toInt(it[Q_TIME], 0) > 0 ? null : [key, it[Q_NAME], kg, reps];
        rirAsk = null;
        if (askRir && toInt(it[Q_TIME], 0) == 0 && it.size() > Q_HI && toInt(it[Q_HI], 0) > 0) {
            rirAsk = [key, key.substring(0, key.find("#")), kg, reps, toInt(it[Q_LO], 0), toInt(it[Q_HI], 0), toInt(it[Q_STEP], 250)];
            rirVal = tr;
        }
        q = q.slice(1, q.size());
        done += 1;
        ov.remove(key);
        tm = T_NONE;
        setHrSum = 0;
        setHrN = 0;
        setHrMax = 0;
        if (rest > 0 && q.size() > 0) {
            restEnd = now() + rest * 1000;
            restDur = rest;
            warned10 = false;
        } else {
            restEnd = 0;
        }
        vibe([60, 80]);
        persist();
    }

    // Mesma regra do celular (progressão dupla guiada pelo RIR), em centésimos de kg.
    function nextSet(kg, reps, rir, lo, hi, st) {
        var easy = rir - tr;
        if (kg <= 0) {
            var r0 = reps + (easy >= 2 ? 2 : (easy >= 1 ? 1 : (easy <= -2 ? -1 : 0)));
            return [0, r0 < 1 ? 1 : r0, easy >= 1 ? "mais reps" : (easy <= -2 ? "menos reps" : "repita")];
        }
        if (easy >= 1) {
            if (reps >= hi) {
                var steps = (rir >= 4 && kg / 10 >= 2 * st) ? 2 : 1;
                var big = st * 1000 / kg > 75;
                var nr = big ? lo : hi - 2;
                if (nr < lo) { nr = lo; }
                return [kg + steps * st, nr, "sobe a carga"];
            }
            var add = easy >= 2 ? 2 : 1;
            if (add > hi - reps) { add = hi - reps; }
            return [kg, reps + add, "mais reps"];
        }
        if (easy <= -2) {
            if (reps > lo) { return [kg, reps - 1 < lo ? lo : reps - 1, "segure as reps"]; }
            var nk = kg - st;
            return [nk < 0 ? 0 : nk, lo, "baixa a carga"];
        }
        var rr = reps < lo ? lo : (reps > hi ? hi : reps);
        return [kg, rr, "repita"];
    }

    function confirmRir() {
        var a = rirAsk;
        rirAsk = null;
        if (a == null) { return; }
        gLink.send({"t" => "rir", "wk" => wk, "k" => a[0], "v" => rirVal});
        // próxima série do mesmo exercício ajustada na hora
        for (var i = 0; i < q.size(); i++) {
            var k = q[i][Q_KEY];
            if (k.substring(0, k.find("#")).equals(a[1])) {
                var n = nextSet(a[2], a[3], rirVal, a[4], a[5], a[6]);
                ov[k] = [n[0], n[1]];
                rirNote = n[2] + ": " + fmtKg(n[0]) + " x " + n[1];
                flash = n[2];
                flashUntil = now() + 2500;
                break;
            }
        }
        persist();
    }

    function skipRir() { rirAsk = null; }

    // corrige as repetições da última série durante o descanso
    function fixReps(dir) {
        if (last == null) { return; }
        var r = toInt(last[3], 0) + dir;
        if (r < 0) { r = 0; }
        last[3] = r;
        gLink.send({"t" => "fix", "wk" => wk, "k" => last[0], "r" => r});
        persist();
    }

    function skipRest() {
        restEnd = 0;
        gRec.restLap();
        gLink.send({"t" => "rest", "wk" => wk, "rs" => 0});
        persist();
    }

    function skipExercise() {
        var it = cur();
        if (it == null) { return; }
        var key = it[Q_KEY];
        var slot = key.substring(0, key.find("#"));
        gLink.send({"t" => "skipx", "wk" => wk, "k" => key});
        var nq = [];
        var n = 0;
        for (var i = 0; i < q.size(); i++) {
            var k = q[i][Q_KEY];
            if (k.substring(0, k.find("#")).equals(slot)) { n += 1; } else { nq.add(q[i]); }
        }
        q = nq;
        done += n;
        tm = T_NONE;
        restEnd = 0;
        persist();
    }

    function discard() {
        gLink.send({"t" => "disc", "wk" => wk});
        stopLocal();
        gRec.finish(false);
        pickNext();
        persist();
    }

    function stopLocal() {
        active = false;
        q = [];
        restEnd = 0;
        tm = T_NONE;
        last = null;
        painMode = false;
    }

    function startFinish() {
        if (spine) { painMode = true; pain = 0; } else { sendFinish(-1); }
    }

    function sendFinish(p) {
        painMode = false;
        var info = Act.getActivityInfo();
        var avg = 0;
        var mx = 0;
        var kc = 0;
        if (info != null) {
            if (info.averageHeartRate != null) { avg = info.averageHeartRate; }
            if (info.maxHeartRate != null) { mx = info.maxHeartRate; }
            if (info.calories != null) { kc = info.calories; }
        }
        gLink.send({"t" => "fin", "wk" => wk, "p" => p, "hr" => avg, "hx" => mx, "kc" => kc});
        finishLocal(null, true);
        stopLocal();
        persist();
    }

    function finishLocal(fx, save) {
        var info = Act.getActivityInfo();
        var s = {"wk" => wk, "se" => gRec.sets, "vo" => gRec.vol.toNumber()};
        if (info != null) {
            if (info.elapsedTime != null) { s["mi"] = (info.elapsedTime / 60000).toNumber(); }
            if (info.averageHeartRate != null) { s["hr"] = info.averageHeartRate; }
            if (info.maxHeartRate != null) { s["hx"] = info.maxHeartRate; }
            if (info.calories != null) { s["kc"] = info.calories; }
        }
        if (fx != null) {
            var ks = ["mi", "se", "vo", "pr", "wk"];
            for (var i = 0; i < ks.size(); i++) { if (fx[ks[i]] != null) { s[ks[i]] = fx[ks[i]]; } }
        }
        s["saved"] = gRec.isOn() && save;
        gRec.finish(save);
        sum = s;
        vibe([100, 150, 0, 100, 100, 150, 0, 100, 100, 300]);
    }

    // ---------- exercício por tempo ----------
    function timedStart() {
        tm = T_COUNT;
        tmT0 = now();
        tmLast = -1;
        tmSide = 1;
        tmHold = 1;
    }

    function timedTick() {
        var it = cur();
        if (it == null) { tm = T_NONE; return; }
        var sec = toInt(it[Q_TIME], 30);
        var holds = toInt(it[Q_HOLDS], 1);
        var sides = toInt(it[Q_SIDES], 1);
        var t = now();
        if (tm == T_COUNT) {
            var l = 3 - (t - tmT0) / 1000;
            if (l <= 0) {
                tm = T_RUN;
                tmT0 = t;
                tmLast = -1;
                vibe([100, 300]);
            } else if (l != tmLast) {
                tmLast = l;
                vibe([50, 80]);
            }
        } else if (tm == T_RUN) {
            var left = sec - (t - tmT0) / 1000;
            if (left <= 0) {
                if ((holds > 1 && tmHold < holds) || (sides == 2 && tmSide == 1)) {
                    tm = T_GAP;
                    tmT0 = t;
                    vibe([80, 150, 0, 80, 80, 150]);
                } else {
                    tm = T_OVER;
                    tmT0 = t;
                    vibe([100, 400, 0, 150, 100, 400]);
                    tone(Att.TONE_INTERVAL_ALERT);
                    light();
                }
            } else if (left <= 3 && left != tmLast) {
                tmLast = left;
                vibe([40, 60]);
            }
        } else if (tm == T_GAP) {
            if ((t - tmT0) / 1000 >= 5) {
                if (sides == 2 && tmSide == 1) { tmSide = 2; } else { tmHold += 1; }
                tm = T_RUN;
                tmT0 = t;
                vibe([100, 300]);
            }
        }
    }

    // LAP durante o tempo: conclui a série
    function timedPress() {
        var it = cur();
        if (it == null) { return; }
        if (tm == T_COUNT) { tm = T_NONE; return; }
        var sec = toInt(it[Q_TIME], 30);
        var holds = toInt(it[Q_HOLDS], 1);
        var secs = sec;
        if (tm == T_OVER) {
            secs = holds > 1 ? holds : sec + (now() - tmT0) / 1000;
        } else if (tm == T_RUN) {
            var el = (now() - tmT0) / 1000;
            secs = holds > 1 ? tmHold - 1 + (el >= sec * 8 / 10 ? 1 : 0) : el;
        } else {
            secs = holds > 1 ? tmHold : sec;
        }
        tm = T_NONE;
        doneSet(secs);
    }

    // ---------- a cada segundo ----------
    function tick() {
        var info = Act.getActivityInfo();
        hr = info != null ? info.currentHeartRate : null;
        if (demoHr != null) { hr = demoHr; }
        var m = mode();
        if (hr != null && (m == M_SET || m == M_TIMED)) {
            setHrSum += hr;
            setHrN += 1;
            if (hr > setHrMax) { setHrMax = hr; }
        }
        if (tm != T_NONE) { timedTick(); }
        if (restEnd > 0) {
            var l = restLeft();
            if (l <= 0) {
                restEnd = 0;
                gRec.restLap();
                vibe([100, 400, 0, 150, 100, 400, 0, 150, 100, 600]);
                tone(Att.TONE_INTERVAL_ALERT);
                light();
                flash = "BORA!";
                flashUntil = now() + 2500;
                persist();
            } else if (!warned10 && l <= 10) {
                warned10 = true;
                vibe([60, 120, 0, 100, 60, 120]);
            }
        }
    }

    // ---------- persistência ----------
    function persist() {
        var st = {"ac" => active, "wk" => wk, "q" => q, "dn" => done, "to" => total, "ov" => ov,
                  "nk" => nextKey, "sp" => spine, "ls" => last};
        try { App.Storage.setValue("st2", st); } catch (e) { }
    }

    function restore(st) {
        active = st["ac"] == true;
        wk = toStr(st["wk"], "");
        if (st["q"] instanceof Lang.Array) { q = st["q"]; }
        done = toInt(st["dn"], 0);
        total = toInt(st["to"], 0);
        if (st["ov"] instanceof Lang.Dictionary) { ov = st["ov"]; }
        nextKey = toStr(st["nk"], "A");
        spine = st["sp"] == true;
        if (st["ls"] instanceof Lang.Array) { last = st["ls"]; }
    }
}
