import 'package:PiliPlus/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/stream.dart';

/// Alternate hosts must serve the same rendition and initialization segment.
List<String> liveTimeshiftSources(
  List<Stream> streams, {
  required CodecItem selected,
  String? hostOverride,
}) => [
  for (final stream in streams)
    for (final format in stream.format)
      if (format.formatName == 'fmp4')
        for (final codec in format.codec)
          if (codec.codecName == selected.codecName &&
              codec.currentQn == selected.currentQn &&
              codec.baseUrl == selected.baseUrl)
            for (final info in codec.urlInfo)
              (hostOverride ?? info.host) + codec.baseUrl + info.extra,
];
