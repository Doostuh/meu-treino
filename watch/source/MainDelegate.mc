using Toybox.WatchUi as Ui;
using Toybox.System as Sys;
using Toybox.Lang;

// Botões, iguais ao treino de força nativo do Garmin:
//   BACK (volta da volta, embaixo à direita) = série feita / começar a próxima
//   START (em cima à direita)     = menu (pular exercício, encerrar, trocar treino)
//   UP / DOWN                     = ajustar carga (na série) ou corrigir reps (no descanso)
class MainDelegate extends Ui.BehaviorDelegate {
    var view;

    function initialize(v) {
        BehaviorDelegate.initialize();
        view = v;
    }

    // START
    function onSelect() {
        var md = gModel;
        var m = md.mode();
        if (m == M_SUM) { Sys.exit(); }
        else if (m == M_RIR) { md.confirmRir(); }
        else if (m == M_PICK) { md.startPicked(); }
        else if (m == M_PAIN) { md.sendFinish(md.pain); }
        else if (m == M_ALLDONE) { md.startFinish(); }
        else if (m == M_NOSYNC) { gLink.hello(); }
        else { openMenu(); }
        Ui.requestUpdate();
        return true;
    }

    // LAP / BACK
    function onBack() {
        var md = gModel;
        var m = md.mode();
        if (m == M_SUM) { Sys.exit(); return true; }
        if (m == M_PICK || m == M_NOSYNC) { return false; }
        if (m == M_RIR) { md.skipRir(); Ui.requestUpdate(); return true; }
        if (m == M_SET) {
            var it = md.cur();
            if (it != null && toInt(it[Q_TIME], 0) > 0) { md.timedStart(); } else { md.doneSet(null); }
        } else if (m == M_REST) {
            md.skipRest();
        } else if (m == M_TIMED) {
            md.timedPress();
        } else if (m == M_ALLDONE) {
            md.startFinish();
        } else if (m == M_PAIN) {
            md.sendFinish(md.pain);
        }
        Ui.requestUpdate();
        return true;
    }

    function onPreviousPage() { step(1); return true; }

    function onNextPage() { step(-1); return true; }

    function step(dir) {
        var md = gModel;
        var m = md.mode();
        if (m == M_PICK) { md.pick -= dir; }
        else if (m == M_RIR) {
            md.rirVal += dir;
            if (md.rirVal < 0) { md.rirVal = 0; }
            if (md.rirVal > 4) { md.rirVal = 4; }
        }
        else if (m == M_SET) { md.adjustKg(dir); }
        else if (m == M_REST) { md.fixReps(dir); }
        else if (m == M_PAIN) {
            md.pain += dir;
            if (md.pain < 0) { md.pain = 0; }
            if (md.pain > 10) { md.pain = 10; }
        }
        Ui.requestUpdate();
    }

    function onMenu() {
        var md = gModel;
        if (md.active) { openMenu(); return true; }
        if (md.mode() == M_NOSYNC) { Ui.pushView(new DiagView(), new DiagDelegate(), Ui.SLIDE_UP); return true; }
        if (md.mode() == M_PICK) {
            // ver os exercícios do treino escolhido antes de começar
            var p = md.planAt(md.pick);
            var x = p["x"];
            var up = [];
            for (var i = 0; i < x.size(); i++) {
                up.add([toStr(x[i][0], ""), x[i].size() > 4 ? toStr(x[i][4], "") : ""]);
            }
            var hm = new Ui.Menu2({:title => "Treino " + toStr(p["k"], "")});
            for (var u = 0; u < up.size(); u++) { hm.addItem(new Ui.MenuItem(up[u][0], "ver execução", u, {})); }
            hm.addItem(new Ui.MenuItem("Conexão", "diagnóstico", :diag, {}));
            Ui.pushView(hm, new HowMenuDelegate(up), Ui.SLIDE_UP);
        }
        return true;
    }

    function openMenu() {
        var md = gModel;
        var menu = new Ui.Menu2({:title => "Treino " + md.wk});
        menu.addItem(new Ui.MenuItem("Continuar", null, :resume, {}));
        if (md.q.size() > 0) {
            menu.addItem(new Ui.MenuItem("Ver execução", "desenho e passo a passo", :how, {}));
            menu.addItem(new Ui.MenuItem("Aparelho ocupado", "trocar ou fazer depois", :busy, {}));
            menu.addItem(new Ui.MenuItem("Pular exercício", null, :skipEx, {}));
        }
        menu.addItem(new Ui.MenuItem("Encerrar e salvar", null, :finish, {}));
        menu.addItem(new Ui.MenuItem("Trocar de treino", "descarta este", :change, {}));
        menu.addItem(new Ui.MenuItem("Descartar treino", null, :discard, {}));
        menu.addItem(new Ui.MenuItem("Conexão", "diagnóstico", :diag, {}));
        Ui.pushView(menu, new MainMenuDelegate(), Ui.SLIDE_UP);
    }
}

class MainMenuDelegate extends Ui.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        var md = gModel;
        var id = item.getId();
        Ui.popView(Ui.SLIDE_DOWN);
        if (id == :diag) {
            Ui.pushView(new DiagView(), new DiagDelegate(), Ui.SLIDE_UP);
            return;
        }
        if (id == :how) {
            var up = md.upcoming(4);
            var hm = new Ui.Menu2({:title => "Ver execução"});
            for (var u = 0; u < up.size(); u++) {
                hm.addItem(new Ui.MenuItem(up[u][0], u == 0 ? "agora" : (u == 1 ? "próximo" : "depois"), u, {}));
            }
            Ui.pushView(hm, new HowMenuDelegate(up), Ui.SLIDE_UP);
            return;
        }
        if (id == :busy) {
            var it2 = md.cur();
            var bm = new Ui.Menu2({:title => "Aparelho ocupado"});
            var alts = md.curAlts();
            for (var i = 0; i < alts.size(); i++) {
                var kg = toInt(alts[i][2], 0);
                bm.addItem(new Ui.MenuItem(toStr(alts[i][0], ""), kg > 0 ? "trocar · última " + fmtKg(kg) + " kg" : "trocar por este", i, {}));
            }
            bm.addItem(new Ui.MenuItem("Fazer depois", "faz o próximo e volta a este", :later, {}));
            Ui.pushView(bm, new BusyMenuDelegate(), Ui.SLIDE_UP);
            return;
        }
        if (id == :skipEx) { md.skipExercise(); }
        else if (id == :finish) { md.startFinish(); }
        else if (id == :change) { md.discard(); }
        else if (id == :discard) { md.discard(); Sys.exit(); }
        Ui.requestUpdate();
    }

    function onBack() {
        Ui.popView(Ui.SLIDE_DOWN);
    }
}

class BusyMenuDelegate extends Ui.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        var id = item.getId();
        Ui.popView(Ui.SLIDE_DOWN);
        if (id == :later) {
            if (!gModel.later()) {
                gModel.flash = "É o último";
                gModel.flashUntil = gModel.now() + 2500;
            }
        } else if (id instanceof Lang.Number) {
            gModel.swapTo(id);
        }
        Ui.requestUpdate();
    }

    function onBack() {
        Ui.popView(Ui.SLIDE_DOWN);
    }
}

class HowMenuDelegate extends Ui.Menu2InputDelegate {
    var up;

    function initialize(u) {
        Menu2InputDelegate.initialize();
        up = u;
    }

    function onSelect(item) {
        var i = item.getId();
        if (i == :diag) { Ui.pushView(new DiagView(), new DiagDelegate(), Ui.SLIDE_UP); return; }
        var v = new ImgView(up[i][0], up[i][1]);
        Ui.pushView(v, new ImgDelegate(v), Ui.SLIDE_UP);
    }

    function onBack() {
        Ui.popView(Ui.SLIDE_DOWN);
    }
}
