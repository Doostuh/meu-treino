using Toybox.Communications as Comm;
using Toybox.Application as App;
using Toybox.System as Sys;
using Toybox.WatchUi as Ui;
using Toybox.Lang;
using Toybox.Math;

// Fila de mensagens para o celular: envia uma de cada vez, guarda se o celular
// estiver fora de alcance e reenvia sozinho quando a conexão volta.
class PhoneLink {
    var outbox = [];
    var busy = false;
    var fails = 0;
    var nextTry = 0;
    var lastOk = 0;
    var lastHi = 0;
    var needHi = false;
    var off = false;
    var seq = 0;
    var sent = [];
    var lastAckAt = 0;
    var lastResend = 0;
    var sid = "";
    // diagnóstico
    var rxN = 0;
    var rxType = "-";
    var rxAt = 0;
    var txOk = 0;
    var txFail = 0;
    var lastAk = -1;
    var busyAt = 0;
    var lastTx = 0;
    var force = false;

    function initialize() {
        var ob = App.Storage.getValue("ob");
        if (ob instanceof Lang.Array) { outbox = ob; }
        var sn = App.Storage.getValue("sn");
        if (sn instanceof Lang.Array) { sent = sn; }
        seq = toInt(App.Storage.getValue("seq"), 0);
        sid = toStr(App.Storage.getValue("sid"), "");
        if (sid.length() == 0) {
            sid = (Sys.getTimer() % 100000).format("%d") + "-" + (Math.rand() % 100000).format("%d");
            try { App.Storage.setValue("sid", sid); } catch (e) { }
        }
        outbox = keepMine(outbox);
        sent = keepMine(sent);
        if (outbox.size() > 40) { outbox = outbox.slice(outbox.size() - 40, outbox.size()); }
        save();
        try {
            Comm.registerForPhoneAppMessages(method(:onPhone));
        } catch (e) { }
    }

    // só mensagens desta instalação; as antigas já foram tratadas ou perderam o sentido
    function keepMine(arr) {
        var k = [];
        for (var i = 0; i < arr.size(); i++) {
            var m = arr[i];
            if (m instanceof Lang.Dictionary && m["sid"] != null && m["sid"].equals(sid)) { k.add(m); }
        }
        return k;
    }

    function clearAll() {
        outbox = [];
        sent = [];
        busy = false;
        fails = 0;
        nextTry = 0;
        save();
    }

    function onPhone(msg) {
        var d = msg.data;
        rxN += 1;
        rxAt = Sys.getTimer();
        if (d instanceof Lang.Dictionary) {
            var t = d["t"];
            rxType = toStr(t, "?");
            if (t != null && t.equals("p")) { gModel.applyPlan(d); }
            if (t != null && t.equals("ping")) {
                send({"t" => "pong", "n" => d["n"]});
            } else if (t != null && t.equals("s")) {
                ack(d["ak"]);
                lastAk = toInt(d["ak"], -1);
                gModel.applyState(d, outbox.size() == 0 && sent.size() == 0);
                if (outbox.size() > 0) { needHi = true; }
            }
        }
        Ui.requestUpdate();
    }

    // o celular confirma até qual ação já aplicou; o que não foi confirmado é reenviado
    function ack(ak) {
        var t = Sys.getTimer();
        if (ak == null) { sent = []; save(); return; }
        var a = toInt(ak, 0);
        lastAckAt = t;
        var keep = [];
        for (var i = 0; i < sent.size(); i++) {
            if (toInt(sent[i]["id"], 0) > a) { keep.add(sent[i]); }
        }
        sent = keep;
        var ko = [];
        for (var j = 0; j < outbox.size(); j++) {
            if (toInt(outbox[j]["id"], 0) > a) { ko.add(outbox[j]); }
        }
        outbox = ko;
        if (sent.size() > 0 && t - lastResend > 15000) { resend(); }
        save();
    }

    function resend() {
        lastResend = Sys.getTimer();
        var n = [];
        for (var i = 0; i < sent.size(); i++) { n.add(sent[i]); }
        for (var j = 0; j < outbox.size(); j++) { n.add(outbox[j]); }
        outbox = n;
        sent = [];
        save();
        pump();
    }

    function send(m) {
        seq += 1;
        m["id"] = seq;
        m["sid"] = sid;
        m["_t"] = Sys.getTimer();
        outbox.add(m);
        force = true;
        if (outbox.size() > 60) { outbox = outbox.slice(outbox.size() - 60, outbox.size()); }
        save();
        pump();
    }

    function hello() {
        if (off) { return; }
        lastHi = Sys.getTimer();
        if (outbox.size() == 0 && !busy) {
            busy = true;
            busyAt = Sys.getTimer();
            try {
                Comm.transmit({"t" => "hi", "sid" => sid}, null, new LinkListener(self, false));
            } catch (e) {
                busy = false;
            }
        }
    }

    // Manda TODA a fila num pacote só. Não espera o aviso de entrega do Garmin (que
    // muitas vezes não vem): o que vale é a confirmação do celular (ak), que tira da fila.
    function pump() {
        if (off) { outbox = []; return; }
        if (outbox.size() == 0) { return; }
        var now = Sys.getTimer();
        if (busy && now - busyAt < 3000) { return; }
        if (!force && now - lastTx < 3000) { return; }
        lastTx = now;
        force = false;
        busy = true;
        busyAt = now;
        var n = outbox.size() > 20 ? 20 : outbox.size();
        var a = [];
        for (var i = 0; i < n; i++) {
            var m = outbox[i];
            var t0 = toInt(m["_t"], 0);
            var ago = (now - t0) / 1000;
            m["ago"] = ago > 0 && t0 > 0 ? ago : 0;
            a.add(m);
        }
        try {
            Comm.transmit({"t" => "b", "sid" => sid, "a" => a}, null, new LinkListener(self, false));
        } catch (e) {
            busy = false;
            onFail();
        }
    }

    function onOk(real) {
        busy = false;
        txOk += 1;
        fails = 0;
        nextTry = 0;
        lastOk = Sys.getTimer();
        if (real && outbox.size() > 0) {
            sent.add(outbox[0]);
            if (sent.size() > 80) { sent = sent.slice(sent.size() - 80, sent.size()); }
            outbox = outbox.slice(1, outbox.size());
            save();
        }
        if (outbox.size() == 0 && needHi) {
            needHi = false;
            hello();
        }
    }

    function onFail() {
        busy = false;
        txFail += 1;
        fails += 1;
        var wait = fails * 3000;
        if (wait > 30000) { wait = 30000; }
        nextTry = Sys.getTimer() + wait;
        Ui.requestUpdate();
    }

    // chamado a cada segundo pela tela
    function tick() {
        var t = Sys.getTimer();
        if (busy && t - busyAt > 3000) { busy = false; }
        if (sent.size() > 0) { resend(); }
        if (outbox.size() > 0) {
            pump();
        } else if (!busy && (!gModel.hasPhone && t - lastHi > 8000 || t - gModel.lastPhone > 60000 && t - lastHi > 30000)) {
            hello();
        }
    }

    // 0 = ok, 1 = enviando/pendente, 2 = sem celular
    function status() {
        if (outbox.size() > 0 || sent.size() > 0) { return fails > 1 ? 2 : 1; }
        if (fails > 1) { return 2; }
        if (gModel.hasPhone || lastOk > 0) { return 0; }
        return 1;
    }

    function save() {
        try {
            App.Storage.setValue("ob", outbox);
            App.Storage.setValue("sn", sent);
            App.Storage.setValue("seq", seq);
        } catch (e) { }
    }
}

class LinkListener extends Comm.ConnectionListener {
    var link;
    var real;

    function initialize(l, r) {
        ConnectionListener.initialize();
        link = l;
        real = r;
    }

    function onComplete() {
        link.onOk(real);
    }

    function onError() {
        link.onFail();
    }
}
