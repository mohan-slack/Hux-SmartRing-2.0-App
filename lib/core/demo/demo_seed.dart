/// Made-up demo data for trying the whole app in mock mode: lab reports
/// and a prescription in Health Records, and a week of gym sessions.
///
/// Runs only when built with HUX_SOURCE=mock and HUX_DEMO_SEED=true, never
/// in release builds, and only once (it remembers it ran). Every record
/// is labelled "demo" so a screenshot can't be mistaken for real data.
library;

import '../gym/gym_log.dart';
import '../gym/progression.dart';
import '../storage/health_store.dart';
import '../vault/vault_models.dart';
import '../vault/vault_service.dart';

const demoSeedEnabled = bool.fromEnvironment('HUX_DEMO_SEED');

class DemoSeed {
  static const doneKey = 'demo_seed_v1';
  static const lab = 'Demo Diagnostics (made-up)';

  const DemoSeed._();

  /// Seeds once. Returns true when it added data this time.
  static Future<bool> run({required HealthStore store, VaultService? vault, DateTime? now}) async {
    if (await store.readSetting(doneKey) != null) return false;
    final at = now ?? DateTime.now();
    if (vault != null) await _records(vault, at);
    await _gym(GymLog(store), at);
    await store.writeSetting(doneKey, at.toUtc().toIso8601String());
    return true;
  }

  static String _text(List<LabValue> labs) => [
        for (final l in labs) '${l.test} ${l.valueLabel} ${l.rangeLabel ?? ''}',
      ].join('\n');

  static VaultDoc _labDoc(String id, DateTime date, List<LabValue> labs) => VaultDoc(
        id: id,
        type: VaultDocType.lab,
        title: 'Demo lab report',
        date: DateTime(date.year, date.month, date.day),
        source: lab,
        labs: labs,
        text: _text(labs),
        savedAt: date,
      );

  static Future<void> _records(VaultService vault, DateTime now) async {
    final june = now.subtract(const Duration(days: 180));
    final recent = now.subtract(const Duration(days: 21));
    await vault.save(_labDoc('demo_lab_1', june, const [
      LabValue(test: 'HbA1c', value: 5.9, unit: '%', low: 4.0, high: 5.6),
      LabValue(test: 'Fasting blood sugar', value: 104, unit: 'mg/dL', low: 70, high: 100),
      LabValue(test: 'Total cholesterol', value: 212, unit: 'mg/dL', high: 200),
      LabValue(test: 'LDL cholesterol', value: 138, unit: 'mg/dL', high: 130),
      LabValue(test: 'HDL cholesterol', value: 44, unit: 'mg/dL', low: 40),
      LabValue(test: 'TSH', value: 3.1, unit: 'µIU/mL', low: 0.27, high: 4.2),
      LabValue(test: 'Vitamin D', value: 18, unit: 'ng/mL', low: 30, high: 100),
      LabValue(test: 'Haemoglobin', value: 13.9, unit: 'g/dL', low: 13, high: 17),
    ]));
    await vault.save(_labDoc('demo_lab_2', recent, const [
      LabValue(test: 'HbA1c', value: 6.1, unit: '%', low: 4.0, high: 5.6),
      LabValue(test: 'Fasting blood sugar', value: 108, unit: 'mg/dL', low: 70, high: 100),
      LabValue(test: 'Total cholesterol', value: 198, unit: 'mg/dL', high: 200),
      LabValue(test: 'LDL cholesterol', value: 124, unit: 'mg/dL', high: 130),
      LabValue(test: 'HDL cholesterol', value: 46, unit: 'mg/dL', low: 40),
      LabValue(test: 'TSH', value: 2.8, unit: 'µIU/mL', low: 0.27, high: 4.2),
      LabValue(test: 'Vitamin D', value: 26, unit: 'ng/mL', low: 30, high: 100),
      LabValue(test: 'Haemoglobin', value: 14.1, unit: 'g/dL', low: 13, high: 17),
      LabValue(test: 'Potassium', value: 4.3, unit: 'mmol/L', low: 3.5, high: 5.1),
    ]));
    final rxDay = DateTime(recent.year, recent.month, recent.day);
    await vault.save(VaultDoc(
      id: 'demo_rx_1',
      type: VaultDocType.prescription,
      title: 'Demo prescription',
      date: rxDay,
      source: 'Demo Clinic (made-up)',
      savedAt: recent,
      medicines: [
        Medicine(
          name: 'Demo Metformin',
          strength: '500 mg',
          dose: const {DoseSlot.morning: 1, DoseSlot.night: 1},
          food: FoodTiming.after,
          start: rxDay,
        ),
        Medicine(
          name: 'Demo Vitamin D3',
          strength: '1000 IU',
          dose: const {DoseSlot.afternoon: 1},
          food: FoodTiming.after,
          days: 60,
          start: rxDay,
        ),
      ],
    ));
  }

  static Future<void> _gym(GymLog log, DateTime now) async {
    DateTime ago(int days) => now.subtract(Duration(days: days, hours: 2));
    List<SetLog> s(double? w, List<int> reps) => [for (final r in reps) SetLog(w, r)];
    await log.add(GymSession(at: ago(6), splitId: 'full_body', dayId: 'fb_a', sets: {
      'goblet_squat': s(16, [12, 12, 12]),
      'db_bench_press': s(12.5, [10, 9, 8]),
      'lat_pulldown': s(35, [12, 12, 12]),
      'db_romanian_deadlift': s(14, [10, 10, 9]),
      'plank': s(null, [30, 30, 25]),
    }));
    await log.add(GymSession(at: ago(4), splitId: 'full_body', dayId: 'fb_b', sets: {
      'leg_press': s(60, [15, 15, 15]),
      'db_shoulder_press': s(10, [8, 7, 6]),
      'seated_cable_row': s(30, [12, 11, 10]),
      'glute_bridge': s(null, [15, 15, 15]),
      'db_curl': s(7.5, [12, 12]),
    }));
    await log.add(GymSession(at: ago(2), splitId: 'full_body', dayId: 'fb_a', sets: {
      'goblet_squat': s(18.5, [10, 9, 9]),
      'db_bench_press': s(12.5, [10, 10, 9]),
      'lat_pulldown': s(40, [10, 9, 8]),
      'db_romanian_deadlift': s(14, [12, 11, 10]),
      'plank': s(null, [35, 30, 30]),
    }));
  }
}
