import 'package:PiliPlus/utils/mpv_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android GPU activation stays owned by the video controller', () {
    final options = {'vo': 'gpu', 'hwdec': 'auto-safe', 'volume': '70'};
    expect(MpvUtils.nativePlayerOptions(options, android: true), {
      'hwdec': 'auto-safe',
      'volume': '70',
    });
    expect(options['vo'], 'gpu');
  });

  test('non-Android GPU and Android custom outputs remain unchanged', () {
    expect(
      MpvUtils.nativePlayerOptions({'vo': 'gpu'}, android: false),
      {'vo': 'gpu'},
    );
    for (final vo in ['null', 'mediacodec_embed', 'gpu-next']) {
      expect(MpvUtils.nativePlayerOptions({'vo': vo}, android: true), {
        'vo': vo,
      });
    }
    expect(MpvUtils.nativePlayerOptions({}, android: true), isEmpty);
  });
}
