using Toybox.ActivityRecording as AR;
using Toybox.FitContributor as Fit;
using Toybox.Lang;

// Grava o treino como atividade "Musculação" no Garmin: FC, calorias,
// uma volta por série (com carga e repetições) e uma volta por descanso.
class Recorder {
    var s = null;
    var fKg = null;
    var fReps = null;
    var fVol = null;
    var fSets = null;
    var vol = 0.0;
    var sets = 0;

    function initialize() { }

    function isOn() { return s != null; }

    function start(name) {
        if (s != null) { return; }
        if (!(Toybox has :ActivityRecording)) { return; }
        try {
            s = AR.createSession({
                :name => name,
                :sport => AR.SPORT_TRAINING,
                :subSport => AR.SUB_SPORT_STRENGTH_TRAINING
            });
            fVol = s.createField("volume", 2, Fit.DATA_TYPE_FLOAT, {:mesgType => Fit.MESG_TYPE_SESSION, :units => "kg"});
            fSets = s.createField("series", 3, Fit.DATA_TYPE_UINT16, {:mesgType => Fit.MESG_TYPE_SESSION, :units => "x"});
            s.start();
            vol = 0.0;
            sets = 0;
        } catch (e) {
            s = null;
        }
    }

    function setLap(kg100, reps) {
        sets += 1;
        vol += kg100 * reps / 100.0;
        if (s == null) { return; }
        // sem addLap: cada volta fazia o Garmin Connect falar "volta terminada"
        try {
            fVol.setData(vol.toFloat());
            fSets.setData(sets);
        } catch (e) { }
    }

    function restLap() {
        if (s == null) { return; }

    }

    function finish(save) {
        if (s == null) { return; }
        try {
            if (s.isRecording()) { s.stop(); }
            if (save) { s.save(); } else { s.discard(); }
        } catch (e) { }
        s = null;
    }
}
