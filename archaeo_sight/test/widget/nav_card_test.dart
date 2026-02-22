// test/widget/nav_card_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Adjust the import to wherever NavCard/NavItem live.
import 'package:archaeo_sight/widgets/nav_cards.dart';

void main() {
  NavItem _sampleItem() => NavItem(
        'Merged Dataset',
        '3 CSVs • 240 Samples',
        Icons.folder,
        '/merged',
        (_) => const SizedBox.shrink(),
      );

  Widget _wrap(NavItem item, VoidCallback onOpenInline) {
    // Fixed size so LayoutBuilder has stable constraints for s/pad/icon sizes.
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 280,
            height: 180,
            child: NavCard(item: item, onOpenInline: onOpenInline),
          ),
        ),
      ),
    );
  }

  testWidgets('NavCard renders title, subtitle, and icons', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_wrap(_sampleItem(), () => taps++));

    // Title & subtitle
    expect(find.text('Merged Dataset'), findsOneWidget);
    expect(find.text('3 CSVs • 240 Samples'), findsOneWidget);

    // Leading icon and forward arrow button
    expect(find.byIcon(Icons.folder), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward_ios), findsOneWidget);

    // Subtitle maxLines is 4 per implementation
    final subtitleText =
        tester.widget<Text>(find.text('3 CSVs • 240 Samples'));
    expect(subtitleText.maxLines, 4);

    // No taps yet
    expect(taps, 0);
  });

  // test/widget/nav_card_test.dart (only the tap test needs changing)
  testWidgets('Tapping the card (InkWell) calls onOpenInline', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_wrap(_sampleItem(), () => taps++));

    // Tap the first InkWell *inside* the NavCard, not the IconButton’s ink.
    final cardInk = find.descendant(
      of: find.byType(NavCard),
      matching: find.byType(InkWell),
    ).first;

    await tester.tap(cardInk);
    await tester.pump();
    expect(taps, 1);
  });


  testWidgets('Pressing the arrow IconButton calls onOpenInline', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_wrap(_sampleItem(), () => taps++));
    // Find by tooltip to be robust
    final openButton = find.byTooltip('Open');
    expect(openButton, findsOneWidget);

    await tester.tap(openButton);
    await tester.pump();
    expect(taps, 1);
  });
}
