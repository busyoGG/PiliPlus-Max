import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/display_aspect_video.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/video_texture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

void main() {
  testWidgets('mounts the texture before any output rect or media dimensions', (
    tester,
  ) async {
    final player = _Player();
    final controller = _Controller(player)..id.value = 42;
    await tester.pumpWidget(
      _host(
        DisplayAspectVideo(
          controller: controller,
          fit: VideoFitType.contain,
        ),
      ),
    );
    expect(controller.rect.value, isNull);
    expect(tester.widget<Texture>(find.byType(Texture)).textureId, 42);
    await tester.pumpWidget(const SizedBox());
    await player.sizes.close();
  });

  testWidgets('media dimensions drive layout before a frame acknowledgement', (
    tester,
  ) async {
    final player = _Player();
    final controller = _Controller(player)..id.value = 42;
    await tester.pumpWidget(
      _host(
        DisplayAspectVideo(
          controller: controller,
          fit: VideoFitType.contain,
        ),
      ),
    );
    player.sizes.add((1920, 1080));
    await tester.pump();
    final textureSize = tester.getSize(find.byType(Texture));
    expect(textureSize.width / textureSize.height, closeTo(16 / 9, 0.001));
    expect(controller.rect.value, isNull);
    expect(find.byType(Texture), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await player.sizes.close();
  });

  testWidgets('follows late texture registration and replacement', (
    tester,
  ) async {
    final id = ValueNotifier<int?>(null);
    await tester.pumpWidget(
      _host(SizedBox(width: 320, height: 180, child: VideoTexture(id: id))),
    );
    expect(find.byType(Texture), findsNothing);
    id.value = 7;
    await tester.pump();
    expect(tester.widget<Texture>(find.byType(Texture)).textureId, 7);
    id.value = 9;
    await tester.pump();
    expect(tester.widget<Texture>(find.byType(Texture)).textureId, 9);
    id.value = null;
    await tester.pump();
    expect(find.byType(Texture), findsNothing);
    await tester.pumpWidget(const SizedBox());
    id.dispose();
  });

  testWidgets('switching controllers detaches old media subscriptions', (
    tester,
  ) async {
    final first = _Player();
    final second = _Player();
    final firstController = _Controller(first)..id.value = 1;
    final secondController = _Controller(second)..id.value = 2;
    await tester.pumpWidget(
      _host(
        DisplayAspectVideo(
          controller: firstController,
          fit: VideoFitType.contain,
        ),
      ),
    );
    expect(first.sizes.hasListener, isTrue);
    await tester.pumpWidget(
      _host(
        DisplayAspectVideo(
          controller: secondController,
          fit: VideoFitType.contain,
        ),
      ),
    );
    expect(first.sizes.hasListener, isFalse);
    expect(second.sizes.hasListener, isTrue);
    expect(tester.widget<Texture>(find.byType(Texture)).textureId, 2);
    await tester.pumpWidget(const SizedBox());
    expect(second.sizes.hasListener, isFalse);
    await first.sizes.close();
    await second.sizes.close();
  });
}

Widget _host(Widget child) => MaterialApp(
  home: Center(
    child: SizedBox(width: 320, height: 180, child: FittedBox(child: child)),
  ),
);

class _Player extends Fake implements Player {
  final sizes = StreamController<(int, int)>.broadcast(sync: true);
  @override
  PlayerState get state => PlayerState();
  @override
  PlayerStream get stream => _Streams(sizes.stream);
}

class _Streams extends Fake implements PlayerStream {
  _Streams(this.size);
  @override
  final Stream<(int, int)> size;
}

class _Controller extends VideoController {
  _Controller(Player player)
    : super(player, const VideoControllerConfiguration());
  @override
  Future<void>? setSize({int? width, int? height, bool waitForFrame = false}) =>
      null;
}
