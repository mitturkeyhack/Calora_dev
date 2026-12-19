package com.calora.calora;

import android.app.*;
import android.content.*;
import android.os.Build;
import io.flutter.plugin.common.MethodCall;
import java.util.Calendar;
import java.util.HashMap;
import java.util.Map;

public final class ReminderReceiver extends BroadcastReceiver {
    static final String WATER = "calora_water";
    static final String FAST = "calora_fasting";
    private static final String PREFS = "calora_reminders";
    private static final int WATER_ID = 4070, FAST_ID = 4071, TEST_ID = 4072;

    static void configure(Context c, MethodCall call) {
        boolean tr = Boolean.TRUE.equals(call.argument("tr"));
        boolean water = Boolean.TRUE.equals(call.argument("water"));
        boolean fast = Boolean.TRUE.equals(call.argument("fasting"));
        Number interval = call.argument("interval");
        Number hours = call.argument("goalHours");
        Number start = call.argument("start");
        SharedPreferences prefs = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        long oldStart = prefs.getLong("start", 0);
        prefs.edit().putBoolean("tr", tr)
            .putBoolean(WATER, water).putBoolean(FAST, fast)
            .putInt("interval", interval.intValue())
            .putInt("hours", hours.intValue()).putLong("start", start.longValue())
            .putInt("goalDay", Boolean.TRUE.equals(call.argument("hydrated"))
                    ? ReminderPlan.day(System.currentTimeMillis()) : -1).apply();
        NotificationManager nm = c.getSystemService(NotificationManager.class);
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(new NotificationChannel(WATER,
                tr ? "Su hatırlatmaları" : "Water reminders", NotificationManager.IMPORTANCE_DEFAULT));
            nm.createNotificationChannel(new NotificationChannel(FAST,
                tr ? "Oruç hatırlatmaları" : "Fasting reminders", NotificationManager.IMPORTANCE_DEFAULT));
            WorkoutService.createChannel(c, tr ? "Antrenman" : "Workout");
        }
        if (!water || Boolean.TRUE.equals(call.argument("hydrated"))) nm.cancel(WATER_ID);
        if (!fast || oldStart != start.longValue()) nm.cancel(FAST_ID);
        schedule(c, prefs, false, 0);
    }

    static boolean enabled(Context c, String channel) {
        NotificationManager nm = c.getSystemService(NotificationManager.class);
        if (Build.VERSION.SDK_INT >= 24 && !nm.areNotificationsEnabled()) return false;
        if (Build.VERSION.SDK_INT < 26 || channel == null) return true;
        NotificationChannel nc = nm.getNotificationChannel(channel);
        return nc == null || nc.getImportance() != NotificationManager.IMPORTANCE_NONE;
    }

    static Map<String, Boolean> status(Context c) {
        Map<String, Boolean> out = new HashMap<>();
        out.put("allowed", enabled(c, null));
        out.put("water", enabled(c, WATER));
        out.put("fasting", enabled(c, FAST));
        out.put("workout", enabled(c, WorkoutService.CHANNEL));
        return out;
    }

    private static void schedule(Context c, SharedPreferences prefs, boolean restore, int fired) {
        long now = System.currentTimeMillis();
        long start = prefs.getLong("start", 0);
        int hour = ReminderPlan.nextFastHour(now, start, prefs.getInt("hours", 0));
        long water = prefs.getBoolean(WATER, false) && enabled(c, WATER)
            ? ReminderPlan.nextWater(now, prefs.getInt("interval", 2), prefs.getInt("goalDay", -1)) : 0;
        long fast = prefs.getBoolean(FAST, false) && enabled(c, FAST) && hour > 0
            ? start + hour * ReminderPlan.HOUR : 0;
        if (fired != FAST_ID) arm(c, prefs, WATER_ID, water, restore);
        if (fired != WATER_ID) arm(c, prefs, FAST_ID, fast, restore);
    }

    private static void arm(Context c, SharedPreferences prefs, int id, long when, boolean restore) {
        String key = "due" + id;
        Intent intent = new Intent(c, ReminderReceiver.class).setAction(key).putExtra("id", id)
            .putExtra("when", when);
        AlarmManager alarms = c.getSystemService(AlarmManager.class);
        PendingIntent old = PendingIntent.getBroadcast(c, id, intent,
            PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_IMMUTABLE);
        if (old != null) {
            if (!restore && when != 0 && prefs.getLong(key, 0) == when) return;
            alarms.cancel(old);
            old.cancel();
        }
        prefs.edit().putLong(key, when).apply();
        if (when != 0) {
            PendingIntent alarm = PendingIntent.getBroadcast(c, id, intent,
                PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, when, alarm);
        }
    }

    @Override public void onReceive(Context c, Intent intent) {
        SharedPreferences prefs = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        int id = intent.getIntExtra("id", -1);
        if (id != WATER_ID && id != FAST_ID) {
            schedule(c, prefs, true, 0);
            return;
        }
        long due = intent.getLongExtra("when", 0);
        if (due == 0 || due != prefs.getLong("due" + id, 0)) return;
        boolean tr = prefs.getBoolean("tr", true);
        long now = System.currentTimeMillis();
        long delay = now - due;
        if (id == WATER_ID && prefs.getBoolean(WATER, false) && delay >= 0
                && delay < ReminderPlan.HOUR && Calendar.getInstance().get(Calendar.HOUR_OF_DAY) < 22
                && prefs.getInt("goalDay", -1) != ReminderPlan.day(now)) {
            post(c, WATER, id, tr ? "Su molası" : "Water break",
                tr ? "Su içtiysen miktarı kaydet." : "Log your water when you drink.");
        } else if (id == FAST_ID && prefs.getBoolean(FAST, false) && delay >= 0) {
            long start = prefs.getLong("start", 0);
            int goal = prefs.getInt("hours", 0);
            int hour = (int)((due - start) / ReminderPlan.HOUR);
            boolean done = hour == goal;
            if (start > 0 && (done || delay < ReminderPlan.HOUR)) {
                String title = done ? (tr ? "Oruç hedefine ulaştın" : "Fasting goal reached")
                    : (tr ? "Yeni tahmini faz" : "New estimated phase");
                String body = tr ? hour + " saat tamamlandı." : hour + " hours completed.";
                post(c, FAST, id, title, body);
            }
        }
        schedule(c, prefs, false, id);
    }

    static boolean test(Context c, boolean tr) {
        return post(c, WorkoutService.CHANNEL, TEST_ID, "Calora",
            tr ? "Kilit ekranı bildirim denemesi" : "Lock screen notification test");
    }

    private static boolean post(Context c, String channel, int id, String title, String body) {
        if (!enabled(c, channel)) return false;
        Intent open = new Intent(c, MainActivity.class).setAction("calora.open." + id)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra("tab", id == FAST_ID ? 3 : id == WATER_ID ? 0 : 1);
        Notification.Builder b = Build.VERSION.SDK_INT >= 26
            ? new Notification.Builder(c, channel) : new Notification.Builder(c);
        b.setContentTitle(title).setContentText(body).setSmallIcon(R.drawable.ic_workout)
            .setColor(0xff059669).setAutoCancel(true)
            .setVisibility(id == TEST_ID ? Notification.VISIBILITY_PUBLIC : Notification.VISIBILITY_PRIVATE)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setContentIntent(PendingIntent.getActivity(c, id, open,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        if (Build.VERSION.SDK_INT >= 26) b.setTimeoutAfter(id == TEST_ID ? 60000 : ReminderPlan.HOUR);
        try {
            c.getSystemService(NotificationManager.class).notify(id, b.build());
            return true;
        } catch (SecurityException denied) {
            return false;
        }
    }
}
