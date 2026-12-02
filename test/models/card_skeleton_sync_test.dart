import 'package:PiliPlus/common/skeleton/skeleton.dart';
import 'package:PiliPlus/common/skeleton/video_card_h.dart';
import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child) => MaterialApp(
  home: Center(
    child: SizedBox(
      width: child is VideoCardHSkeleton ? 360 : 160,
      height: child is VideoCardHSkeleton ? 110 : 230,
      child: child,
    ),
  ),
);

void main() {
  testWidgets('preview can disable shimmer and retain Max card ratio', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const VideoCardVSkeleton(skeleton: false, aspectRatio: 4 / 3),
      ),
    );
    expect(find.byType(Skeleton), findsNothing);
    expect(
      tester.widget<AspectRatio>(find.byType(AspectRatio)).aspectRatio,
      4 / 3,
    );
    await tester.pumpWidget(_host(const VideoCardHSkeleton(skeleton: false)));
    expect(find.byType(Skeleton), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading cards still animate by default', (tester) async {
    await tester.pumpWidget(_host(const VideoCardVSkeleton()));
    expect(find.byType(Skeleton), findsOneWidget);
    await tester.pumpWidget(_host(const VideoCardHSkeleton()));
    expect(find.byType(Skeleton), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
