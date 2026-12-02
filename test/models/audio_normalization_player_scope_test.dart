import 'package:PiliPlus/models/common/audio_normalization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

class _VolumeControl with AudioNormalizationMixin {}

class _Player extends Fake implements Player {
  final filters = <String>[];
  final volumes = <double>[];

  @override
  void setProperty(String key, String value) {
    if (key == 'af') filters.add(value);
  }

  @override
  Future<void> setVolume(double value, {bool synchronized = true}) async {
    volumes.add(value);
  }
}

void main() {
  test('gain limiter follows each player, not the controller', () async {
    final control = _VolumeControl();
    final active = _Player();
    final standby = _Player();
    await control.setVolumeCapped(active, 2);
    await control.setVolumeCapped(standby, 2);
    expect(active.filters.single, contains('alimiter='));
    expect(standby.filters, active.filters);
    expect(active.volumes.single, 100);
    await control.setVolumeCapped(standby, 0);
    expect(standby.filters.last, '');
    await control.setVolumeCapped(active, 2);
    expect(active.filters, hasLength(1));
    expect(active.volumes.last, 100);
  });

  test('muted standby inherits boost only at committed handoff', () async {
    final control = _VolumeControl();
    final active = _Player();
    final standby = _Player();
    await control.setVolumeCapped(active, 2);
    await control.setVolumeCapped(standby, 0);
    expect(standby.filters, isEmpty);
    expect(standby.volumes.single, 0);
    control.transferVolumeBoost(active, standby);
    expect(standby.filters.single, active.filters.single);
    expect(standby.volumes.single, 0);
    await control.setVolumeCapped(standby, 1);
    expect(standby.filters.last, '');
    expect(standby.volumes.last, 100);
  });
}
