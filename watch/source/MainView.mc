using Toybox.WatchUi as Ui;
using Toybox.Graphics as Gfx;
using Toybox.System as Sys;
using Toybox.Timer;
using Toybox.Lang;
using Toybox.Math;

class MainView extends Ui.View {
    var timer = null;
    var W = 240;
    var H = 240;
    var cx = 120;

    function initialize() {
        View.initialize();
    }

    function onShow() {
        if (timer == null) { timer = new Timer.Timer(); }
        timer.start(method(:onTick), 1000, true);
    }

    function onHide() {
        if (timer != null) { timer.stop(); }
    }

    function onTick() {
        gModel.tick();
        gLink.tick();
        Ui.requestUpdate();
    }

    function y(v) { return v * H / 240; }

    function onUpdate(dc) {
        W = dc.getWidth();
        H = dc.getHeight();
        cx = W / 2;
        dc.setColor(C_TXT, C_BG);
        dc.clear();
        var m = gModel.mode();
        if (m == M_SUM) { drawSum(dc); }
        else if (m == M_PAIN) { drawPain(dc); }
        else if (m == M_RIR) { drawRir(dc); }
        else if (m == M_NOSYNC) { drawNoSync(dc); }
        else if (m == M_PICK) { drawPick(dc); }
        else if (m == M_TIMED) { drawTimed(dc); }
        else if (m == M_REST) { drawRest(dc); }
        else if (m == M_ALLDONE) { drawAllDone(dc); }
        else { drawSet(dc); }
        drawFlash(dc);
    }

    // ---------- partes comuns ----------
    function text(dc, x, yy, font, s, color) {
        dc.setColor(color, Gfx.COLOR_TRANSPARENT);
        dc.drawText(x, yy, font, s, Gfx.TEXT_JUSTIFY_CENTER | Gfx.TEXT_JUSTIFY_VCENTER);
    }

    function textL(dc, x, yy, font, s, color) {
        dc.setColor(color, Gfx.COLOR_TRANSPARENT);
        dc.drawText(x, yy, font, s, Gfx.TEXT_JUSTIFY_LEFT | Gfx.TEXT_JUSTIFY_VCENTER);
    }

    // FC e hora no topo
    function status(dc) {
        var yy = y(27);
        var hr = gModel.hr;
        var hs = hr == null ? "--" : hr.format("%d");
        var clk = clockStr();
        var f = Gfx.FONT_TINY;
        var wh = dc.getTextWidthInPixels(hs, f);
        var wc = dc.getTextWidthInPixels(clk, f);
        var tot = 14 + wh + 14 + wc + 10;
        var x0 = cx - tot / 2;
        heart(dc, x0 + 6, yy, C_BAD);
        textL(dc, x0 + 14, yy, f, hs, hrColor(hr, gModel.zones));
        textL(dc, x0 + 14 + wh + 14, yy, f, clk, C_MUT);
        var st = gLink.status();
        dc.setColor(st == 0 ? C_OK : (st == 1 ? C_WARN : C_DIM), Gfx.COLOR_TRANSPARENT);
        dc.fillCircle(x0 + tot - 3, yy, 3);
    }

    function nameLines(dc, name, y0) {
        var f = Gfx.FONT_MEDIUM;
        var lines = wrapText(dc, name, f, W - 50, 2);
        if (lines.size() > 1 || lines.size() > 0 && lines[0].find("...") != null) {
            f = Gfx.FONT_SMALL;
            lines = wrapText(dc, name, f, W - 56, 2);
        }
        var lh = dc.getFontHeight(f);
        var yy = y0 - (lines.size() - 1) * lh / 2;
        for (var i = 0; i < lines.size(); i++) {
            text(dc, cx, yy + i * lh, f, lines[i], C_TXT);
        }
    }

    // dica do botão LAP (embaixo à direita) ou START (em cima à direita)
    function lapHint(dc, label) {
        btnMark(dc, -30, C_OK);
        text(dc, cx, y(212), Gfx.FONT_XTINY, label, C_OK);
    }

    function drawFlash(dc) {
        var md = gModel;
        if (md.flash != null && Sys.getTimer() < md.flashUntil) {
            dc.setColor(C_ACC, Gfx.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(cx - 60, y(190), 120, 30, 15);
            text(dc, cx, y(190) + 15, Gfx.FONT_SMALL, md.flash, C_BG);
        }
    }

    // ---------- escolher o treino ----------
    function drawPick(dc) {
        var md = gModel;
        var p = md.planAt(md.pick);
        ring(dc, 0.0, C_ACC, 7);
        status(dc);
        var k = toStr(p["k"], "");
        text(dc, cx, y(56), Gfx.FONT_XTINY, k.equals(md.nextKey) ? "PRÓXIMO DA FILA" : "ESCOLHA O TREINO", k.equals(md.nextKey) ? C_ACC : C_MUT);
        text(dc, cx, y(90), Gfx.FONT_LARGE, "Treino " + k, C_TXT);
        var lines = wrapText(dc, toStr(p["n"], ""), Gfx.FONT_TINY, W - 60, 2);
        var lh = dc.getFontHeight(Gfx.FONT_TINY);
        for (var i = 0; i < lines.size(); i++) {
            text(dc, cx, y(126) + i * lh, Gfx.FONT_TINY, lines[i], C_MUT);
        }
        var qq = p["q"];
        text(dc, cx, y(176), Gfx.FONT_XTINY, (qq instanceof Lang.Array ? qq.size() : 0) + " séries · segure UP: exercícios", C_DIM);
        // setinhas ao lado de UP e DOWN
        dc.setColor(C_MUT, Gfx.COLOR_TRANSPARENT);
        dc.fillPolygon([[14, y(120)], [22, y(108)], [30, y(120)]]);
        dc.fillPolygon([[24, y(152)], [32, y(164)], [40, y(152)]]);
        btnMark(dc, 30, C_OK);
        text(dc, cx, y(204), Gfx.FONT_XTINY, "START começa", C_OK);
    }

    function drawNoSync(dc) {
        ring(dc, 0.0, C_ACC, 7);
        text(dc, cx, y(62), Gfx.FONT_XTINY, "MEU TREINO", C_ACC);
        text(dc, cx, y(100), Gfx.FONT_SMALL, "Abra o app no", C_TXT);
        text(dc, cx, y(124), Gfx.FONT_SMALL, "celular uma vez", C_TXT);
        text(dc, cx, y(156), Gfx.FONT_XTINY, "perto do relógio para", C_MUT);
        text(dc, cx, y(174), Gfx.FONT_XTINY, "receber os treinos", C_MUT);
    }

    // ---------- série ----------
    function drawSet(dc) {
        var md = gModel;
        var it = md.cur();
        var frac = md.total > 0 ? md.done.toFloat() / md.total : 0.0;
        ring(dc, frac, C_ACC, 7);
        status(dc);
        text(dc, cx, y(52), Gfx.FONT_XTINY, "SÉRIE " + toInt(it[Q_SETNO], 1) + " DE " + toInt(it[Q_NSETS], 1) + "  ·  TREINO " + md.wk, C_MUT);
        nameLines(dc, it[Q_NAME], y(86));
        var timed = toInt(it[Q_TIME], 0);
        if (timed > 0) {
            text(dc, cx, y(146), Gfx.FONT_NUMBER_MEDIUM, fmtSec(timed), C_TXT);
            var holds = toInt(it[Q_HOLDS], 1);
            var sub = holds > 1 ? holds + " vezes" : (toInt(it[Q_SIDES], 1) == 2 ? "segundos por lado" : "segundos");
            text(dc, cx, y(180), Gfx.FONT_XTINY, sub, C_MUT);
            lapHint(dc, "BACK: começar");
            return;
        }
        var kg = md.curKg();
        var ks = fmtKg(kg);
        var fk = Gfx.FONT_NUMBER_MEDIUM;
        var wk = dc.getTextWidthInPixels(ks, fk);
        var wu = dc.getTextWidthInPixels(" kg", Gfx.FONT_SMALL);
        var x0 = cx - (wk + wu) / 2;
        textL(dc, x0, y(142), fk, ks, md.ov[it[Q_KEY]] != null ? C_ACC : C_TXT);
        textL(dc, x0 + wk, y(150), Gfx.FONT_SMALL, " kg", C_MUT);
        text(dc, cx, y(180), Gfx.FONT_MEDIUM, "x " + md.curReps() + " reps", C_TXT);
        lapHint(dc, "BACK: série feita");
    }

    // ---------- descanso ----------
    function drawRest(dc) {
        var md = gModel;
        var l = md.restLeft();
        var frac = md.restDur > 0 ? l.toFloat() / md.restDur : 0.0;
        ring(dc, frac, C_INFO, 9);
        status(dc);
        if (md.last != null) {
            text(dc, cx, y(54), Gfx.FONT_XTINY, ellipsize(dc, "feito " + fmtKg(md.last[2]) + "x" + md.last[3] + "  ·  +/- corrige", Gfx.FONT_XTINY, W - 84), C_MUT);
        } else {
            text(dc, cx, y(54), Gfx.FONT_XTINY, "DESCANSO", C_MUT);
        }
        text(dc, cx, y(100), Gfx.FONT_NUMBER_HOT, fmtMMSS(l), l <= 10 ? C_WARN : C_TXT);
        var it = md.cur();
        if (it != null) {
            text(dc, cx, y(146), Gfx.FONT_TINY, ellipsize(dc, toStr(it[Q_NAME], ""), Gfx.FONT_TINY, W - 70), C_TXT);
            var det = toInt(it[Q_TIME], 0) > 0 ? toInt(it[Q_TIME], 0) + " s" : fmtKg(md.curKg()) + " kg x " + md.curReps();
            text(dc, cx, y(168), Gfx.FONT_XTINY, "próx: " + det + "  ·  série " + toInt(it[Q_SETNO], 1) + "/" + toInt(it[Q_NSETS], 1), C_MUT);
        }
        lapHint(dc, "BACK: começar já");
    }

    // ---------- RIR em roda (como a pergunta de esforço do Garmin) ----------
    function drawRir(dc) {
        var md = gModel;
        var cols = [C_BAD, C_ACC, C_OK, C_INFO, 0x5555FF];
        var lbl = ["Falhou", "No limite", "Ideal", "Sobrou um pouco", "Muito leve"];
        var r = W / 2 - 10;
        // 5 faixas no lado esquerdo, perto do UP/DOWN: 0 embaixo, 4+ em cima
        for (var i = 0; i < 5; i++) {
            var a1 = 235 - i * 22;
            var a2 = a1 - 20;
            dc.setColor(cols[i], Gfx.COLOR_TRANSPARENT);
            dc.setPenWidth(i == md.rirVal ? 16 : 6);
            dc.drawArc(cx, H / 2, i == md.rirVal ? r - 5 : r, Gfx.ARC_CLOCKWISE, a1, a2);
            var am = Math.toRadians(a1 - 10);
            var lr = r - 26;
            text(dc, cx + (lr * Math.cos(am)).toNumber(), H / 2 - (lr * Math.sin(am)).toNumber(), Gfx.FONT_XTINY, i == 4 ? "4+" : i.format("%d"), i == md.rirVal ? C_TXT : C_DIM);
        }
        dc.setPenWidth(1);
        var c = cols[md.rirVal];
        text(dc, cx + 14, y(52), Gfx.FONT_XTINY, "QUANTAS SOBRARAM?", C_MUT);
        text(dc, cx + 14, y(108), Gfx.FONT_NUMBER_HOT, md.rirVal == 4 ? "4+" : md.rirVal.format("%d"), c);
        text(dc, cx + 14, y(150), Gfx.FONT_SMALL, lbl[md.rirVal], C_TXT);
        var a = md.rirAsk;
        if (a != null) {
            text(dc, cx + 14, y(174), Gfx.FONT_XTINY, fmtKg(a[2]) + " kg x " + a[3], C_MUT);
        }
        var l = md.restLeft();
        if (l > 0) { text(dc, cx + 14, y(194), Gfx.FONT_XTINY, "descanso " + fmtMMSS(l), C_INFO); }
        btnMark(dc, 30, C_OK);
        textR(dc, W - 24, y(62), Gfx.FONT_XTINY, "ok", C_OK);
        textR(dc, W - 22, y(186), Gfx.FONT_XTINY, "pular", C_DIM);
    }

    function textR(dc, x, yy, font, s, color) {
        dc.setColor(color, Gfx.COLOR_TRANSPARENT);
        dc.drawText(x, yy, font, s, Gfx.TEXT_JUSTIFY_RIGHT | Gfx.TEXT_JUSTIFY_VCENTER);
    }

    // ---------- exercício por tempo ----------
    function drawTimed(dc) {
        var md = gModel;
        var it = md.cur();
        var sec = toInt(it[Q_TIME], 30);
        var holds = toInt(it[Q_HOLDS], 1);
        var sides = toInt(it[Q_SIDES], 1);
        var t = Sys.getTimer();
        var label = "";
        var big = "";
        var frac = 0.0;
        var col = C_TXT;
        var rc = C_ACC;
        if (md.tm == T_COUNT) {
            label = "PREPARE-SE";
            var c = 3 - (t - md.tmT0) / 1000;
            big = (c < 1 ? 1 : c).format("%d");
            col = C_WARN;
        } else if (md.tm == T_RUN) {
            var el = (t - md.tmT0) / 1000;
            var left = sec - el;
            big = fmtSec(left < 0 ? 0 : left);
            frac = el.toFloat() / sec;
            label = holds > 1 ? "VEZ " + md.tmHold + " DE " + holds : (sides == 2 ? "LADO " + md.tmSide + " DE 2" : "SEGURE");
            if (left <= 3) { col = C_WARN; }
        } else if (md.tm == T_GAP) {
            var g = 5 - (t - md.tmT0) / 1000;
            big = (g < 0 ? 0 : g).format("%d");
            label = sides == 2 && md.tmSide == 1 ? "TROQUE DE LADO" : "DESCANSE";
            col = C_INFO;
        } else {
            big = "+" + ((t - md.tmT0) / 1000).format("%d");
            frac = 1.0;
            rc = C_OK;
            col = C_OK;
            label = "TEMPO BATIDO";
        }
        ring(dc, frac, rc, 9);
        status(dc);
        text(dc, cx, y(54), Gfx.FONT_XTINY, label, md.tm == T_OVER ? C_OK : C_MUT);
        text(dc, cx, y(76), Gfx.FONT_TINY, ellipsize(dc, toStr(it[Q_NAME], ""), Gfx.FONT_TINY, W - 60), C_TXT);
        text(dc, cx, y(130), Gfx.FONT_NUMBER_HOT, big, col);
        lapHint(dc, "BACK: concluir");
    }

    function drawAllDone(dc) {
        var md = gModel;
        ring(dc, 1.0, C_OK, 7);
        status(dc);
        check(dc, cx, y(80), 16, C_OK);
        text(dc, cx, y(120), Gfx.FONT_MEDIUM, "TUDO FEITO!", C_TXT);
        text(dc, cx, y(148), Gfx.FONT_XTINY, md.done + " séries", C_MUT);
        lapHint(dc, "BACK: concluir treino");
    }

    function drawPain(dc) {
        var md = gModel;
        var p = md.pain;
        var c = p <= 2 ? C_OK : (p <= 5 ? C_WARN : C_BAD);
        ring(dc, p / 10.0, c, 9);
        text(dc, cx, y(46), Gfx.FONT_XTINY, "COMO ESTÁ A LOMBAR?", C_MUT);
        text(dc, cx, y(112), Gfx.FONT_NUMBER_HOT, p.format("%d"), c);
        text(dc, cx, y(162), Gfx.FONT_XTINY, "0 sem dor  ·  10 dor forte", C_MUT);
        lapHint(dc, "BACK: confirmar");
    }

    function drawSum(dc) {
        var s = gModel.sum;
        ring(dc, 1.0, C_OK, 7);
        text(dc, cx, y(40), Gfx.FONT_XTINY, "TREINO " + toStr(s["wk"], "") + " CONCLUÍDO", C_OK);
        var mi = toInt(s["mi"], 0);
        text(dc, cx, y(78), Gfx.FONT_NUMBER_MEDIUM, mi.format("%d"), C_TXT);
        text(dc, cx, y(106), Gfx.FONT_XTINY, "minutos", C_MUT);
        var vo = toInt(s["vo"], 0);
        var vs = vo >= 1000 ? (vo / 1000.0).format("%.1f") + " t" : vo + " kg";
        text(dc, cx, y(132), Gfx.FONT_TINY, toInt(s["se"], 0) + " séries  ·  " + vs, C_TXT);
        var hr = toInt(s["hr"], 0);
        if (hr > 0) {
            text(dc, cx, y(156), Gfx.FONT_TINY, "FC " + hr + " méd  ·  " + toInt(s["hx"], 0) + " máx", C_TXT);
        }
        var kc = toInt(s["kc"], 0);
        if (kc > 0) { text(dc, cx, y(178), Gfx.FONT_TINY, kc + " kcal", C_TXT); }
        text(dc, cx, y(204), Gfx.FONT_XTINY, s["saved"] == true ? "Salvo no Garmin Connect" : "", C_MUT);
    }
}
