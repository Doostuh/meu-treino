using Toybox.WatchUi as Ui;
using Toybox.Graphics as Gfx;
using Toybox.Communications as Comm;
using Toybox.Timer;
using Toybox.Lang;

const IMG_BASE = "https://doostuh.github.io/meu-treino/img/";

// "Ver execução": desenho do exercício (duas posições alternando) e, com UP/DOWN, o passo a passo.
class ImgView extends Ui.View {
    var name;
    var img;
    var frames = [null, null];
    var shown = 0;
    var page = 0;          // 0 = desenho, 1 = passo a passo
    var state = 0;         // 0 carregando, 1 ok, 2 erro
    var timer = null;

    function initialize(n, i) {
        View.initialize();
        name = n;
        img = i;
    }

    function onShow() {
        if (timer == null) { timer = new Timer.Timer(); }
        timer.start(method(:flip), 900, true);
        if (frames[0] == null && img.length() > 0) { load(0); }
        if (img.length() == 0) { state = 2; page = 1; }
    }

    function onHide() {
        if (timer != null) { timer.stop(); }
    }

    function load(i) {
        var opts = {:maxWidth => 150, :maxHeight => 120};
        if (Comm has :IMAGE_DITHERING_FLOYD_STEINBERG) { opts[:dithering] = Comm.IMAGE_DITHERING_FLOYD_STEINBERG; }
        try {
            Comm.makeImageRequest(IMG_BASE + img + "/" + i + ".jpg", null, opts, i == 0 ? method(:onImg0) : method(:onImg1));
        } catch (e) {
            state = 2;
        }
    }

    function onImg0(code, data) {
        if (code == 200 && data != null) {
            frames[0] = data;
            state = 1;
            load(1);
        } else {
            state = 2;
        }
        Ui.requestUpdate();
    }

    function onImg1(code, data) {
        if (code == 200 && data != null) { frames[1] = data; }
        Ui.requestUpdate();
    }

    function flip() {
        if (frames[1] != null) {
            shown = 1 - shown;
            Ui.requestUpdate();
        }
    }

    function onUpdate(dc) {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        dc.setColor(C_TXT, C_BG);
        dc.clear();
        dc.setColor(C_ACC, Gfx.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 30 / 240, Gfx.FONT_XTINY, page == 0 ? "EXECUÇÃO" : "COMO FAZER", Gfx.TEXT_JUSTIFY_CENTER | Gfx.TEXT_JUSTIFY_VCENTER);
        dc.setColor(C_TXT, Gfx.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 50 / 240, Gfx.FONT_TINY, ellipsize(dc, name, Gfx.FONT_TINY, w - 70), Gfx.TEXT_JUSTIFY_CENTER | Gfx.TEXT_JUSTIFY_VCENTER);
        if (page == 0) {
            var b = frames[shown] != null ? frames[shown] : frames[0];
            if (b != null) {
                dc.drawBitmap(cx - b.getWidth() / 2, h * 66 / 240, b);
            } else {
                dc.setColor(C_MUT, Gfx.COLOR_TRANSPARENT);
                var msg = state == 2 ? "Sem conexão com o celular" : "Carregando desenho...";
                dc.drawText(cx, h / 2 + 6, Gfx.FONT_XTINY, msg, Gfx.TEXT_JUSTIFY_CENTER | Gfx.TEXT_JUSTIFY_VCENTER);
            }
            dc.setColor(C_DIM, Gfx.COLOR_TRANSPARENT);
            dc.drawText(cx, h * 210 / 240, Gfx.FONT_XTINY, "+/- passo a passo", Gfx.TEXT_JUSTIFY_CENTER | Gfx.TEXT_JUSTIFY_VCENTER);
        } else {
            var lines = gModel.howLines(name);
            var yy = h * 72 / 240;
            var f = Gfx.FONT_XTINY;
            var lh = dc.getFontHeight(f);
            if (lines == null) {
                dc.setColor(C_MUT, Gfx.COLOR_TRANSPARENT);
                dc.drawText(cx, h / 2, f, "Passo a passo vem do celular", Gfx.TEXT_JUSTIFY_CENTER | Gfx.TEXT_JUSTIFY_VCENTER);
            } else {
                var used = 0;
                for (var i = 0; i < lines.size() && used < 8; i++) {
                    var wl = wrapText(dc, (i == 0 ? "" : i + ". ") + toStr(lines[i], ""), f, w - 44, 8 - used);
                    for (var j = 0; j < wl.size(); j++) {
                        dc.setColor(i == 0 ? C_MUT : C_TXT, Gfx.COLOR_TRANSPARENT);
                        dc.drawText(cx, yy, f, wl[j], Gfx.TEXT_JUSTIFY_CENTER | Gfx.TEXT_JUSTIFY_VCENTER);
                        yy += lh;
                        used += 1;
                    }
                }
            }
        }
    }
}

class ImgDelegate extends Ui.BehaviorDelegate {
    var v;

    function initialize(view) {
        BehaviorDelegate.initialize();
        v = view;
    }

    function onNextPage() { v.page = 1 - v.page; Ui.requestUpdate(); return true; }

    function onPreviousPage() { v.page = 1 - v.page; Ui.requestUpdate(); return true; }

    function onSelect() { Ui.popView(Ui.SLIDE_DOWN); return true; }

    function onBack() { Ui.popView(Ui.SLIDE_DOWN); return true; }
}
