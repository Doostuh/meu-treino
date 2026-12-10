using Toybox.Timer;
using Toybox.System as Sys;
using Toybox.WatchUi as Ui;

// Só entra na compilação de demonstração (demo.jungle): percorre as telas para gerar capturas.
(:demo)
var gDemo = null;

(:demo)
function demoHook() {
    gLink.off = true;
    gDemo = new DemoRunner();
}

(:demo)
class DemoRunner {
    var t;
    var i = 0;

    function initialize() {
        t = new Timer.Timer();
        t.start(method(:next), 3000, true);
        scene(0);
    }

    function next() {
        i += 1;
        if (i > 13) { i = 13; }
        scene(i);
        Ui.requestUpdate();
    }

    function scene(n) {
        var md = gModel;
        var now = Sys.getTimer();
        md.demoHr = 128;
        if (n == 0) { md.plans = []; md.active = false; }
        else if (n == 1) {
            md.plans = [
                {"k" => "C", "n" => "Pernas · Glúteos · Core", "x" => [["Leg press 45", 500, 1, 1]], "q" => [["0#0", 0, 1, 3, 12000, 10, 90, 0]]},
                {"k" => "D", "n" => "Costas e bíceps · Lombar", "x" => [["Puxada alta frontal", 500, 1, 1, "", [], 8, 12], ["Prancha frontal", 250, 1, 1, "", [], 0, 0]],
                 "q" => [["0#0", 0, 1, 3, 5000, 10, 90, 0], ["0#1", 0, 2, 3, 5000, 10, 90, 0], ["0#2", 0, 3, 3, 5000, 10, 90, 0], ["1#0", 1, 1, 2, 0, 40, 30, 40]]}
            ];
            md.nextKey = "D"; md.pick = 1; gLink.lastOk = now;
        }
        else if (n == 2) { md.pick = 0; }
        else if (n == 3) { md.pick = 1; md.startPicked(); }
        else if (n == 4) { md.adjustKg(1); md.adjustKg(1); }
        else if (n == 5) { md.doneSet(null); md.rirVal = 3; md.demoHr = 142; }
        else if (n == 6) { md.rirVal = 3; md.confirmRir(); md.demoHr = 110; }
        else if (n == 7) { md.q = [["1#0", "Prancha frontal", 1, 2, 0, 40, 30, 40, 250, 1, 1]]; md.restEnd = 0; }
        else if (n == 8) { md.timedStart(); md.tm = T_RUN; md.tmT0 = now - 22000; }
        else if (n == 9) { md.tm = T_OVER; md.tmT0 = now - 6000; md.demoHr = 150; }
        else if (n == 10) { md.tm = T_NONE; md.q = []; md.done = 18; md.total = 18; }
        else if (n == 11) { md.painMode = true; md.pain = 2; }
        else if (n == 12) {
            md.painMode = false;
            md.sum = {"wk" => "D", "mi" => 41, "se" => 18, "vo" => 6240, "hr" => 124, "hx" => 163, "kc" => 312, "saved" => true};
        }
        else if (n == 13) {
            md.sum = null;
            var v = new ImgView("Puxada alta frontal", "Wide-Grip_Lat_Pulldown");
            Ui.pushView(v, new ImgDelegate(v), Ui.SLIDE_IMMEDIATE);
        }
    }
}
