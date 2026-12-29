package de.nicnocc.ascend;

import android.app.*;
import android.content.*;
import java.util.Calendar;

/** Einmal am Tag eine Mitteilung. Welche, steht für jeden Wochentag in den Einstellungen. */
public class Reminder extends BroadcastReceiver {
    static final String CHANNEL = "tag", FIRE = "de.nicnocc.ascend.FIRE";

    static SharedPreferences prefs(Context c) { return c.getSharedPreferences("reminder", Context.MODE_PRIVATE); }

    static void plan(Context c) {
        SharedPreferences p = prefs(c);
        AlarmManager am = c.getSystemService(AlarmManager.class);
        PendingIntent go = PendingIntent.getBroadcast(c, 1, new Intent(c, Reminder.class).setAction(FIRE), PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        am.cancel(go);
        if (!p.getBoolean("on", false)) return;
        Calendar t = Calendar.getInstance();
        t.set(Calendar.HOUR_OF_DAY, p.getInt("h", 16)); t.set(Calendar.MINUTE, p.getInt("m", 0)); t.set(Calendar.SECOND, 0);
        if (t.getTimeInMillis() <= System.currentTimeMillis() + 1000) t.add(Calendar.DATE, 1);
        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t.getTimeInMillis(), go);
    }

    @Override public void onReceive(Context c, Intent i) {
        if (FIRE.equals(i.getAction())) show(c);
        plan(c);
    }

    static void show(Context c) {
        SharedPreferences p = prefs(c);
        String[] week = p.getString("week", "").split("\\|", -1);
        int day = (Calendar.getInstance().get(Calendar.DAY_OF_WEEK) + 5) % 7;
        String text = day < week.length ? week[day] : "";
        // Heute schon alles erledigt: dann bleibt es still
        String today = String.format(java.util.Locale.ROOT, "%tF", Calendar.getInstance());
        if (text.isEmpty() || today.equals(p.getString("done", ""))) return;
        NotificationManager nm = c.getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel(CHANNEL, "Tägliche Erinnerung", NotificationManager.IMPORTANCE_DEFAULT));
        PendingIntent open = PendingIntent.getActivity(c, 2, new Intent(c, MainActivity.class), PendingIntent.FLAG_IMMUTABLE);
        nm.notify(1, new Notification.Builder(c, CHANNEL).setSmallIcon(R.drawable.note).setContentTitle("Ascend").setContentText(text)
            .setStyle(new Notification.BigTextStyle().bigText(text)).setContentIntent(open).setAutoCancel(true).build());
    }
}
