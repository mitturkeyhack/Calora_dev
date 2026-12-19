import 'package:material_ui/material_ui.dart';
import '../core/i18n.dart';
import '../core/theme.dart';
import '../state/calora_state.dart';

class NotificationSettings extends StatelessWidget {
  final CaloraState state;
  const NotificationSettings({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final tr = CaloraI18n.isTR(state.region);
    final android = state.supportsAlerts;
    final allowed = state.alertsAllowed == true;
    final label = TextStyle(
        color: context.cInk, fontSize: 13.5, fontWeight: FontWeight.w700);
    final note = TextStyle(color: context.cInk2, fontSize: 12, height: 1.4);
    final blocked = tr ? 'Android ayarlarında kapalı' : 'Blocked by Android';
    Future<void> action(String name) async {
      final ok = name == 'request'
          ? await state.requestAlerts()
          : await state.notificationAction(name);
      if (!context.mounted || (ok && name != 'test')) return;
      final message = ok
          ? (tr
              ? 'Deneme bildirimi gönderildi. Ekranı kilitleyerek kontrol edebilirsin.'
              : 'Test sent. Lock your phone to check.')
          : (tr
              ? 'Bildirim iznini ve Android kanal ayarlarını kontrol et.'
              : 'Check notification permission and Android channels.');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }

    Widget toggle(
        String key, String title, String subtitle, bool value, bool channel) {
      return SwitchListTile(
        title: Text(title, style: label),
        subtitle: Text(allowed && !channel ? blocked : subtitle, style: note),
        activeThumbColor: CaloraColors.emerald,
        value: value,
        onChanged: !android
            ? null
            : (on) async {
                state.toggleBoolSetting(key);
                if (on && !allowed) await action('request');
              },
      );
    }

    return Material(
      color: context.cSurface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: context.cBorder)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 9, 16, 6),
              child: Row(children: [
                Icon(Icons.notifications_outlined,
                    size: 21, color: context.cEmerald),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(
                        tr
                            ? 'Bildirimler ve kilit ekranı'
                            : 'Notifications & lock screen',
                        style: label)),
              ]),
            ),
            Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                child: Text(
                    !android
                        ? (tr
                            ? 'Bildirimler Android uygulamasında kullanılabilir.'
                            : 'Available in the Android app.')
                        : allowed
                            ? (tr
                                ? 'Bildirim izni açık. Android, pil tasarrufunda uyarıları geciktirebilir.'
                                : 'Notifications allowed. Battery saving may delay reminders.')
                            : (tr
                                ? 'Bildirimler etkin değil. Aşağıdaki tercihler izin verildiğinde çalışır.'
                                : 'Notifications inactive. Allow them to apply your preferences.'),
                    style: note)),
            if (android)
              Wrap(alignment: WrapAlignment.spaceEvenly, children: [
                if (!allowed)
                  TextButton(
                      onPressed: () => action('request'),
                      child: Text(tr ? 'İzin ver' : 'Allow')),
                TextButton(
                    onPressed: () => action('settings'),
                    child: Text(tr ? 'Android ayarları' : 'Android settings')),
                if (allowed)
                  TextButton(
                      onPressed: () => action('test'),
                      child: Text(tr ? 'Bildirim dene' : 'Send test')),
              ]),
            Divider(height: 1, color: context.cBorder),
            toggle(
                'notifWater',
                tr ? 'Su hatırlatmaları' : 'Water reminders',
                state.waterMl >= state.targets.waterMl
                    ? (tr
                        ? 'Bugünkü hedef tamamlandı. Yarın devam eder.'
                        : 'Daily goal reached. Resumes tomorrow.')
                    : (tr
                        ? '09.00–21.00 arasında, hedefe ulaşana kadar.'
                        : 'From 09:00 to 21:00 until your daily goal.'),
                state.notifWater,
                state.waterAllowed),
            if (state.notifWater)
              Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Wrap(
                      spacing: 6,
                      children: [1, 2, 3, 4]
                          .map((h) => ChoiceChip(
                                label: Text(tr ? '$h sa' : '$h h',
                                    style: const TextStyle(fontSize: 12)),
                                showCheckmark: false,
                                selectedColor: context.cEmeraldSoft,
                                selected: state.waterInterval == h,
                                onSelected: android
                                    ? (_) => state.setWaterInterval(h)
                                    : null,
                              ))
                          .toList())),
            Divider(height: 1, color: context.cBorder),
            toggle(
                'notifFasting',
                tr ? 'Oruç hatırlatmaları' : 'Fasting reminders',
                tr
                    ? 'Tahmini faz geçişlerinde ve oruç hedefinde. Duraklatınca bildirim gelmez.'
                    : 'Estimated phase changes and goal. No alerts while paused.',
                state.notifFasting,
                state.fastAllowed),
            Divider(height: 1, color: context.cBorder),
            toggle(
                'lockDetails',
                tr
                    ? 'Kilit ekranında koşu verileri'
                    : 'Show workout details on lock screen',
                tr
                    ? 'Süre, mesafe, tempo ve aktif kalori. Android’in kilit ekranı ayarları geçerlidir.'
                    : 'Time, distance, pace and active calories. Android lock screen preferences apply.',
                state.lockDetails,
                state.workoutAllowed),
          ])),
    );
  }
}
