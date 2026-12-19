package com.calora.calora;

import java.time.ZonedDateTime;
import java.util.TimeZone;

/** Standalone JVM check of the same clock calculations used by Android. */
public final class ReminderPlanTest {
    private static long at(String local) {
        return ZonedDateTime.parse(local + ":00+03:00[Europe/Istanbul]").toInstant().toEpochMilli();
    }

    private static void check(long actual, long expected) {
        if (actual != expected) throw new AssertionError(actual + " != " + expected);
    }

    public static void main(String[] args) {
        TimeZone.setDefault(TimeZone.getTimeZone("Europe/Istanbul"));
        long t = at("2026-03-28T09:00");
        long day = ReminderPlan.day(t);
        check(ReminderPlan.nextWater(t-1, 2, -1), t);
        check(ReminderPlan.nextWater(t, 2, -1), at("2026-03-28T11:00"));
        check(ReminderPlan.nextWater(t, 3, -1), at("2026-03-28T12:00"));
        check(ReminderPlan.nextWater(t, 1, day), at("2026-03-29T09:00"));
        check(ReminderPlan.nextWater(at("2026-03-28T21:00"), 1, -1), at("2026-03-29T09:00"));
        check(ReminderPlan.nextFastHour(t, 0, 16), 0);
        check(ReminderPlan.nextFastHour(t, t, 16), 4);
        check(ReminderPlan.nextFastHour(t+4*ReminderPlan.HOUR, t, 16), 12);
        check(ReminderPlan.nextFastHour(t+12*ReminderPlan.HOUR, t, 14), 14);
        check(ReminderPlan.nextFastHour(t+12*ReminderPlan.HOUR, t, 16), 16);
        check(ReminderPlan.nextFastHour(t+16*ReminderPlan.HOUR, t, 16), 0);
        check(ReminderPlan.nextFastHour(t+16*ReminderPlan.HOUR, t, 18), 18);
        check(ReminderPlan.nextFastHour(t+16*ReminderPlan.HOUR, t, 20), 20);
        TimeZone.setDefault(TimeZone.getTimeZone("Europe/Berlin"));
        long start = ZonedDateTime.parse("2026-03-28T22:00:00+01:00[Europe/Berlin]").toInstant().toEpochMilli();
        check(ReminderPlan.nextWater(start, 2, -1), start+10*ReminderPlan.HOUR);
        System.out.println("Reminder plan checks passed.");
    }
}
