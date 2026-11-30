package br.adriano.meutreino;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.ContextWrapper;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;

import com.garmin.android.connectiq.ConnectIQ;
import com.garmin.android.connectiq.IQApp;
import com.garmin.android.connectiq.IQDevice;
import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.Iterator;
import java.util.List;
import java.util.Map;

/**
 * Conversa com o app Meu Treino no relógio Garmin pelo Garmin Connect (Connect IQ Mobile SDK).
 * O celular manda o estado do treino; o relógio manda as ações (série feita, RIR, descanso...).
 */
public class GarminLink {
    static final String APP_ID = "73ef4abd4afc428cb9b4df30cfd01c95";
    private static GarminLink inst;

    private final Context ctx;
    private final Handler main = new Handler(Looper.getMainLooper());
    private ConnectIQ ciq;
    private final IQApp app = new IQApp(APP_ID);
    private final List<IQDevice> devices = new ArrayList<>();
    private final Map<Long, String> devStatus = new HashMap<>();
    private boolean ready = false;
    private boolean initializing = false;
    private String error = "";
    private String lastSend = "";
    private long lastSendAt = 0;
    private long lastRecvAt = 0;
    private Object pending = null;
    private final java.util.LinkedList<Object[]> queue = new java.util.LinkedList<>();
    private String lastJson = "";
    private boolean sending = false;
    private String sendInfo = "";
    private final java.util.LinkedList<String> log = new java.util.LinkedList<>();

    synchronized void note(String m) {
        String t = new java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.US).format(new java.util.Date());
        log.addFirst(t + " " + m);
        while (log.size() > 15) log.removeLast();
    }

    static synchronized GarminLink get(Context c) {
        if (inst == null) inst = new GarminLink(c.getApplicationContext());
        return inst;
    }

    private GarminLink(Context c) { ctx = c; }

    void init() {
        if (ready || initializing) return;
        initializing = true;
        main.post(() -> {
            try {
                Context cc = new CiqContext(ctx);
                ciq = ConnectIQ.getInstance(cc, ConnectIQ.IQConnectType.WIRELESS);
                note("Android " + Build.VERSION.SDK_INT + ", iniciando SDK");
                ciq.initialize(cc, false, new ConnectIQ.ConnectIQListener() {
                    @Override public void onSdkReady() {
                        ready = true; initializing = false; error = ""; note("SDK pronto");
                        refreshDevices();
                        flush();
                    }
                    @Override public void onInitializeError(ConnectIQ.IQSdkErrorStatus status) {
                        ready = false; initializing = false; error = String.valueOf(status); note("SDK erro: " + status);
                    }
                    @Override public void onSdkShutDown() {
                        ready = false; initializing = false;
                    }
                });
            } catch (Throwable t) {
                initializing = false; error = String.valueOf(t.getMessage()); note("init falhou: " + t);
            }
        });
    }

    void refreshDevices() {
        if (!ready || ciq == null) return;
        try {
            List<IQDevice> known = ciq.getKnownDevices();
            if (known == null) { note("nenhum relógio conhecido"); return; }
            for (IQDevice d : known) {
                boolean have = false;
                for (IQDevice x : devices) if (x.getDeviceIdentifier() == d.getDeviceIdentifier()) have = true;
                if (have) continue;
                devices.add(d);
                note("relógio: " + d.getFriendlyName());
                try { devStatus.put(d.getDeviceIdentifier(), String.valueOf(ciq.getDeviceStatus(d))); } catch (Throwable ignored) { }
                try {
                    ciq.registerForDeviceEvents(d, (device, status) -> {
                        devStatus.put(device.getDeviceIdentifier(), String.valueOf(status));
                        note("status: " + status);
                        if (status == IQDevice.IQDeviceStatus.CONNECTED) { lastJson = ""; flush(); }
                        emitStatus();
                    });
                } catch (Throwable ignored) { }
                try {
                    ciq.registerForAppEvents(d, app, (device, iqApp, messages, status) -> {
                        note("recebido do relógio (" + status + ")");
                        if (messages == null) return;
                        lastRecvAt = System.currentTimeMillis();
                        for (Object m : messages) {
                            Object j = toJson(m);
                            if (j instanceof JSObject) note("  tipo " + ((JSObject) j).optString("t") + " id " + ((JSObject) j).optString("id"));
                            JSObject ev = new JSObject();
                            ev.put("type", "watch");
                            ev.put("m", j);
                            WorkoutNotifPlugin.emitWatch(ev);
                        }
                    });
                } catch (Throwable t) { note("registro falhou: " + t); }
            }
        } catch (Throwable t) {
            error = String.valueOf(t.getMessage()); note("dispositivos: " + t);
        }
    }

    private boolean connected(IQDevice d) {
        String s = devStatus.get(d.getDeviceIdentifier());
        return s == null || "CONNECTED".equals(s);
    }

    /** Envia o estado (JSON) para o relógio. Mensagens repetidas são ignoradas. */
    void send(JSONObject msg) {
        if (msg == null) return;
        String js = msg.toString();
        String info = msg.optString("t") + " " + js.length() + "B";
        if (!"s".equals(msg.optString("t"))) {
            // treinos, ping...: entram na fila, nenhum se perde
            synchronized (queue) { queue.add(new Object[]{toJava(msg), info}); }
            if (!ready) { init(); return; }
            flush();
            return;
        }
        if (js.equals(lastJson) && System.currentTimeMillis() - lastSendAt < 15000) return;
        sendInfo = info;
        pending = toJava(msg);
        lastJson = js;
        if (!ready) { init(); return; }
        flush();
    }

    private void flush() {
        main.post(() -> {
            if (!ready || ciq == null || sending) return;
            Object[] q0 = null;
            synchronized (queue) { if (!queue.isEmpty()) q0 = queue.removeFirst(); }
            if (q0 == null && pending == null) return;
            if (devices.isEmpty()) refreshDevices();
            final Object msg = q0 != null ? q0[0] : pending;
            final String info = q0 != null ? (String) q0[1] : sendInfo;
            if (q0 == null) pending = null;
            lastSendAt = System.currentTimeMillis();
            for (IQDevice d : devices) {
                if (!connected(d)) continue;
                try {
                    sending = true;
                    ciq.sendMessage(d, app, msg, (device, iqApp, status) -> {
                        sending = false;
                        lastSend = String.valueOf(status);
                        note("envio " + info + ": " + status);
                        flush();
                    });
                } catch (Throwable t) {
                    sending = false;
                    lastSend = "ERRO: " + t.getMessage(); note("envio falhou: " + t);
                }
            }
            // garante que não trava se nenhum callback vier
            main.postDelayed(() -> { if (sending && System.currentTimeMillis() - lastSendAt > 8000) { sending = false; flush(); } }, 9000);
        });
    }

    void openApp(final Runnable done) {
        main.post(() -> {
            if (!ready || ciq == null) { init(); if (done != null) done.run(); return; }
            if (devices.isEmpty()) refreshDevices();
            for (IQDevice d : devices) {
                if (!connected(d)) continue;
                try {
                    ciq.openApplication(d, app, (device, iqApp, status) -> lastSend = "ABRIR: " + status);
                } catch (Throwable t) {
                    lastSend = "ERRO ao abrir: " + t.getMessage();
                }
            }
            if (done != null) done.run();
        });
    }

    JSObject status() {
        JSObject o = new JSObject();
        o.put("ready", ready);
        o.put("error", error);
        o.put("lastSend", lastSend);
        o.put("lastSendAt", lastSendAt);
        o.put("lastRecvAt", lastRecvAt);
        JSArray arr = new JSArray();
        for (IQDevice d : devices) {
            JSObject x = new JSObject();
            x.put("name", d.getFriendlyName());
            String s = devStatus.get(d.getDeviceIdentifier());
            x.put("status", s == null ? "?" : s);
            arr.put(x);
        }
        o.put("devices", arr);
        JSArray lg = new JSArray();
        synchronized (this) { for (String x : log) lg.put(x); }
        o.put("log", lg);
        return o;
    }

    private void emitStatus() {
        JSObject ev = new JSObject();
        ev.put("type", "watchStatus");
        ev.put("s", status());
        WorkoutNotifPlugin.emitWatch(ev);
    }

    // ---------- conversão JSON <-> objetos que o SDK aceita ----------
    static Object toJava(Object v) {
        if (v == null || v == JSONObject.NULL) return null;
        if (v instanceof JSONObject) {
            JSONObject o = (JSONObject) v;
            HashMap<String, Object> m = new HashMap<>();
            Iterator<String> it = o.keys();
            while (it.hasNext()) {
                String k = it.next();
                Object x = toJava(o.opt(k));
                if (x != null) m.put(k, x);
            }
            return m;
        }
        if (v instanceof JSONArray) {
            JSONArray a = (JSONArray) v;
            ArrayList<Object> l = new ArrayList<>();
            for (int i = 0; i < a.length(); i++) {
                Object x = toJava(a.opt(i));
                l.add(x == null ? "" : x);
            }
            return l;
        }
        if (v instanceof Number) {
            Number n = (Number) v;
            double d = n.doubleValue();
            if (d == Math.rint(d) && Math.abs(d) < 2e9) return Integer.valueOf((int) d);
            return Float.valueOf((float) d);
        }
        return v;
    }

    static Object toJson(Object v) {
        if (v == null) return JSONObject.NULL;
        if (v instanceof Map) {
            JSObject o = new JSObject();
            for (Object e : ((Map<?, ?>) v).entrySet()) {
                Map.Entry<?, ?> en = (Map.Entry<?, ?>) e;
                o.put(String.valueOf(en.getKey()), toJson(en.getValue()));
            }
            return o;
        }
        if (v instanceof List) {
            JSArray a = new JSArray();
            for (Object x : (List<?>) v) a.put(toJson(x));
            return a;
        }
        return v;
    }

    /**
     * O SDK da Garmin registra receivers sem o flag exigido pelo Android 14+, e aí a
     * conexão falha calada. Este Context acrescenta RECEIVER_EXPORTED (o Garmin Connect
     * é outro app, então precisa ser exportado).
     */
    static class CiqContext extends ContextWrapper {
        CiqContext(Context base) { super(base); }

        @Override public Context getApplicationContext() { return this; }

        @Override public Intent registerReceiver(BroadcastReceiver r, IntentFilter f) {
            if (Build.VERSION.SDK_INT >= 33) return super.registerReceiver(r, f, Context.RECEIVER_EXPORTED);
            return super.registerReceiver(r, f);
        }

        @Override public Intent registerReceiver(BroadcastReceiver r, IntentFilter f, int flags) {
            if (Build.VERSION.SDK_INT >= 33 && (flags & (Context.RECEIVER_EXPORTED | Context.RECEIVER_NOT_EXPORTED)) == 0) flags |= Context.RECEIVER_EXPORTED;
            return super.registerReceiver(r, f, flags);
        }

        @Override public Intent registerReceiver(BroadcastReceiver r, IntentFilter f, String perm, android.os.Handler h) {
            if (Build.VERSION.SDK_INT >= 33) return super.registerReceiver(r, f, perm, h, Context.RECEIVER_EXPORTED);
            return super.registerReceiver(r, f, perm, h);
        }

        @Override public Intent registerReceiver(BroadcastReceiver r, IntentFilter f, String perm, android.os.Handler h, int flags) {
            if (Build.VERSION.SDK_INT >= 33 && (flags & (Context.RECEIVER_EXPORTED | Context.RECEIVER_NOT_EXPORTED)) == 0) flags |= Context.RECEIVER_EXPORTED;
            return super.registerReceiver(r, f, perm, h, flags);
        }
    }
}
