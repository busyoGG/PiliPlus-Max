import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Mount the consumer before the producer's first-frame acknowledgement.
class VideoTexture extends StatelessWidget {
  const VideoTexture({
    required this.id,
    this.filterQuality = FilterQuality.low,
    super.key,
  });

  final ValueListenable<int?> id;
  final FilterQuality filterQuality;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int?>(
    valueListenable: id,
    builder: (context, textureId, _) => textureId == null
        ? const SizedBox.shrink()
        : Texture(textureId: textureId, filterQuality: filterQuality),
  );
}
