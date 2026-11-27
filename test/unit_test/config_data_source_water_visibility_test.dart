import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';

import '../helpers/hive_test_setup.dart';
import '../helpers/fake_hive_db_provider.dart';

void main() {
  late Box<ConfigDBO> box;
  late ConfigDataSource configs;

  setUp(() async {
    Hive.init('.');
    registerHiveAdaptersOnce();
    final tag = DateTime.now().microsecondsSinceEpoch;
    box = await Hive.openBox<ConfigDBO>('water_visibility_config_$tag');
    box.put('ConfigKey', ConfigDBO.empty());
    configs = ConfigDataSource(FakeHiveDBProvider(configBox: box));
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
  });

  test('water surfaces are shown on a device that never toggled them', () {
    // Null is what every existing install carries; it has to read as "on",
    // or upgrading would silently remove the chip people already use.
    expect(ConfigDBO.empty().showWaterTracking, isNull);
    expect(ConfigEntity.fromConfigDBO(ConfigDBO.empty()).showWaterTracking,
        isTrue);
  });

  test('hiding water is stored and read back', () async {
    await configs.setConfigShowWaterTracking(false);

    expect(box.get('ConfigKey')!.showWaterTracking, isFalse);
    expect(await configs.getConfig().then((c) => c.showWaterTracking), isFalse);
  });

  test('showing it again round-trips', () async {
    await configs.setConfigShowWaterTracking(false);
    await configs.setConfigShowWaterTracking(true);

    expect(box.get('ConfigKey')!.showWaterTracking, isTrue);
  });

  test('toggling water keeps the rest of the config', () async {
    await box.put('ConfigKey', ConfigDBO.empty()..selectedLocale = 'de');

    await configs.setConfigShowWaterTracking(false);

    expect(box.get('ConfigKey')!.selectedLocale, 'de');
  });
}
