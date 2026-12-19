package com.calora.calora;

import android.content.Context;
import android.app.*;
import android.content.Intent;
import android.os.Build;
import android.os.IBinder;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodChannel;

/** The location stream belongs to Flutter. Keep it foreground only during a workout. */
public final class WorkoutService extends Service {
    static final String CHANNEL = "calora_workout";
    private static final int ID = 4021;
    private static WorkoutService running;
    private long startedAt;
    private boolean details;

    static void createChannel(Context c, String name) {
        if (Build.VERSION.SDK_INT < 26) return;
        NotificationChannel channel = new NotificationChannel(CHANNEL, name, NotificationManager.IMPORTANCE_LOW);
        channel.setShowBadge(false);
        channel.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
        c.getSystemService(NotificationManager.class).createNotificationChannel(channel);
    }

    public static void attach(Activity activity, BinaryMessenger messenger) {
        new MethodChannel(messenger, "calora/workout").setMethodCallHandler((call, result) -> {
            Intent intent = new Intent(activity, WorkoutService.class);
            try {
                switch (call.method) {
                    case "start":
                        String channel = call.argument("channel");
                        String title = call.argument("title");
                        String stats = call.argument("stats");
                        Number elapsed = call.argument("elapsed");
                        intent.putExtra("details", Boolean.TRUE.equals(call.argument("details")))
                              .putExtra("title", title).putExtra("stats", stats)
                              .putExtra("start", System.currentTimeMillis() - elapsed.longValue());
                        if (Build.VERSION.SDK_INT >= 26) {
                            createChannel(activity, channel);
                            activity.startForegroundService(intent);
                        } else {
                            activity.startService(intent);
                        }
                        result.success(true);
                        break;
                    case "update":
                        if (running != null) {
                            running.details = Boolean.TRUE.equals(call.argument("details"));
                            running.refresh(call.argument("title"), call.argument("stats"));
                        }
                        result.success(running != null);
                        break;
                    case "stop":
                        activity.stopService(intent);
                        result.success(null);
                        break;
                    default:
                        result.notImplemented();
                }
            } catch (RuntimeException e) {
                result.error("workout", e.getMessage(), null);
            }
        });
    }

    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        details = intent.getBooleanExtra("details", false);
        startedAt = intent.getLongExtra("start", System.currentTimeMillis());
        try {
            startForeground(ID, build(intent.getStringExtra("title"), intent.getStringExtra("stats")));
            running = this;
        } catch (SecurityException denied) {
            stopSelf(startId);
        }
        return START_NOT_STICKY;
    }

    private Notification build(String title, String stats) {
        Intent open = new Intent(this, MainActivity.class).putExtra("tab", 1);
        open.setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        PendingIntent tap = PendingIntent.getActivity(this, ID, open,
            PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
        Notification.Builder builder = Build.VERSION.SDK_INT >= 26
            ? new Notification.Builder(this, CHANNEL) : new Notification.Builder(this);
        if (Build.VERSION.SDK_INT >= 31) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE);
        }
        return builder.setSmallIcon(R.drawable.ic_workout)
            .setContentTitle(title).setContentText(stats)
            .setStyle(new Notification.BigTextStyle().bigText(stats))
            .setContentIntent(tap).setColor(0xff059669)
            .setVisibility(details ? Notification.VISIBILITY_PUBLIC : Notification.VISIBILITY_SECRET)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setOngoing(true).setOnlyAlertOnce(true)
            .setWhen(startedAt).setUsesChronometer(true).setShowWhen(true).build();
    }

    private void refresh(String title, String stats) {
        getSystemService(NotificationManager.class).notify(ID, build(title, stats));
    }

    @Override public void onDestroy() {
        running = null;
        stopForeground(true);
        super.onDestroy();
    }

    @Override public IBinder onBind(Intent intent) { return null; }
}
