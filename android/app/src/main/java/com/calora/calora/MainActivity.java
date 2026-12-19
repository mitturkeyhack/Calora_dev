package com.calora.calora;

import android.Manifest;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public final class MainActivity extends FlutterActivity {
    private static final int PERMISSION = 4090;
    private MethodChannel notifications;
    private MethodChannel.Result pending;

    @Override public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        WorkoutService.attach(this, engine.getDartExecutor().getBinaryMessenger());
        notifications = new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "calora/notifications");
        notifications.setMethodCallHandler((call, result) -> {
            try {
                switch (call.method) {
                    case "sync":
                        ReminderReceiver.configure(this, call);
                        result.success(ReminderReceiver.status(this));
                        break;
                    case "request":
                        if (Build.VERSION.SDK_INT >= 33 &&
                                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)
                                    != PackageManager.PERMISSION_GRANTED) {
                            if (pending != null) {
                                result.error("pending", "Permission request already active", null);
                                return;
                            }
                            pending = result;
                            requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, PERMISSION);
                        } else {
                            result.success(ReminderReceiver.enabled(this, null));
                        }
                        break;
                    case "settings":
                        Intent settings = Build.VERSION.SDK_INT >= 26
                            ? new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, getPackageName())
                            : new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:" + getPackageName()));
                        startActivity(settings);
                        result.success(null);
                        break;
                    case "test":
                        result.success(ReminderReceiver.test(this, Boolean.TRUE.equals(call.argument("tr"))));
                        break;
                    case "initialTab":
                        result.success(consumeTab(getIntent()));
                        break;
                    default:
                        result.notImplemented();
                }
            } catch (RuntimeException e) {
                if (pending == result) pending = null;
                result.error("notifications", e.getMessage(), null);
            }
        });
    }

    private Integer consumeTab(Intent intent) {
        if (intent == null) return null;
        int tab = intent.getIntExtra("tab", -1);
        intent.removeExtra("tab");
        return tab == 0 || tab == 1 || tab == 3 ? tab : null;
    }

    @Override protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        Integer tab = consumeTab(intent);
        if (tab != null && notifications != null) notifications.invokeMethod("openTab", tab);
    }

    @Override public void onRequestPermissionsResult(int code, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(code, permissions, results);
        if (code == PERMISSION && pending != null) {
            pending.success(ReminderReceiver.enabled(this, null));
            pending = null;
        }
    }
}
