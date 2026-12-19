package com.calora.calora;

import java.util.Calendar;

/** Wall-clock reminders follow the device's local time. Fast durations are absolute. */
final class ReminderPlan {
    static final long HOUR = 3600000L;

    static long nextWater(long now, int interval, long goalReachedOn) {
        Calendar time = Calendar.getInstance();
        time.setTimeInMillis(now);
        if (interval < 1 || interval > 4) interval = 2;
        if (day(now) == goalReachedOn) time.add(Calendar.DAY_OF_MONTH, 1);
        time.set(Calendar.MINUTE, 0);
        time.set(Calendar.SECOND, 0);
        time.set(Calendar.MILLISECOND, 0);
        for (int h = 9; h <= 21; h += interval) {
            time.set(Calendar.HOUR_OF_DAY, h);
            if (time.getTimeInMillis() > now) return time.getTimeInMillis();
        }
        time.add(Calendar.DAY_OF_MONTH, 1);
        time.set(Calendar.HOUR_OF_DAY, 9);
        return time.getTimeInMillis();
    }

    static int day(long timestamp) {
        Calendar time = Calendar.getInstance();
        time.setTimeInMillis(timestamp);
        return time.get(Calendar.YEAR) * 1000 + time.get(Calendar.DAY_OF_YEAR);
    }

    static int nextFastHour(long now, long start, int goal) {
        if (start <= 0 || goal <= 0) return 0;
        for (int hour : new int[]{4, 12, 16, goal}) {
            if (hour <= goal && start + hour * HOUR > now) return hour;
        }
        return 0;
    }
}
