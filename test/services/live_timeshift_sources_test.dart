import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/format.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/stream.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/url_info.dart';
import 'package:PiliPlus/services/live_timeshift_sources.dart';
import 'package:flutter_test/flutter_test.dart';

CodecItem codec(String name, int qn, String path, String host) => CodecItem(
  codecName: name,
  currentQn: LiveQuality.fromCode(qn),
  acceptQn: [],
  baseUrl: path,
  urlInfo: [UrlInfo(host: host, extra: '?token=kept')],
);

void main() {
  test(
    'alternate hosts retain the selected codec, quality and stream path',
    () {
      final selected = codec('avc', 10000, '/a/index.m3u8', 'https://a');
      final streams = [
        Stream(
          format: [
            Format(
              formatName: 'fmp4',
              codec: [
                selected,
                codec('avc', 10000, '/a/index.m3u8', 'https://b'),
                codec('hevc', 10000, '/a/index.m3u8', 'https://wrong-codec'),
                codec('avc', 400, '/a/index.m3u8', 'https://wrong-quality'),
                codec('avc', 10000, '/other/index.m3u8', 'https://wrong-path'),
              ],
            ),
            Format(formatName: 'ts', codec: [selected]),
          ],
        ),
      ];
      expect(liveTimeshiftSources(streams, selected: selected), [
        'https://a/a/index.m3u8?token=kept',
        'https://b/a/index.m3u8?token=kept',
      ]);
      expect(
        liveTimeshiftSources(
          streams,
          selected: selected,
          hostOverride: 'https://override',
        ),
        everyElement(startsWith('https://override/')),
      );
    },
  );
}
