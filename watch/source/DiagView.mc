using Toybox.WatchUi as Ui;
using Toybox.Graphics as Gfx;
using Toybox.System as Sys;

// Ajuda a descobrir por que o relógio e o celular não estão se falando.
class DiagView extends Ui.View {
    function initialize() { View.initialize(); }

    function onUpdate(dc) {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var L = gLink;
        var t = Sys.getTimer();
        dc.setColor(C_TXT, C_BG);
        dc.clear();
        var lines = [
            "CONEXÃO",
            "Recebidas: " + L.rxN + (L.rxN > 0 ? " (últ. " + L.rxType + ", há " + ((t - L.rxAt) / 1000) + " s)" : ""),
            "Enviadas ok: " + L.txOk + "  falhas: " + L.txFail,
            "Na fila: " + L.outbox.size() + "  sem confirmação: " + L.sent.size(),
            "Nº: " + L.seq + "  conf. celular: " + L.lastAk,
            "Treinos: " + gModel.plans.size() + (gModel.plansReady() ? " ok" : " incompletos"),
            "ID: " + L.sid
        ];
        var y = h * 40 / 240;
        for (var i = 0; i < lines.size(); i++) {
            dc.setColor(i == 0 ? C_ACC : C_TXT, Gfx.COLOR_TRANSPARENT);
            dc.drawText(w / 2, y, Gfx.FONT_XTINY, ellipsize(dc, lines[i], Gfx.FONT_XTINY, w - 30), Gfx.TEXT_JUSTIFY_CENTER | Gfx.TEXT_JUSTIFY_VCENTER);
            y += h * 24 / 240;
        }
        dc.setColor(C_DIM, Gfx.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 214 / 240, Gfx.FONT_XTINY, "START reenvia · DOWN limpa fila", Gfx.TEXT_JUSTIFY_CENTER | Gfx.TEXT_JUSTIFY_VCENTER);
    }
}

class DiagDelegate extends Ui.BehaviorDelegate {
    function initialize() { BehaviorDelegate.initialize(); }

    function onSelect() {
        gLink.nextTry = 0;
        gLink.fails = 0;
        if (gLink.sent.size() > 0) { gLink.resend(); } else { gLink.pump(); }
        gLink.hello();
        Ui.requestUpdate();
        return true;
    }

    // DOWN: apaga a fila de envio (mensagens velhas travando a conexão)
    function onNextPage() {
        gLink.clearAll();
        gLink.hello();
        Ui.requestUpdate();
        return true;
    }

    function onBack() { Ui.popView(Ui.SLIDE_DOWN); return true; }
}
