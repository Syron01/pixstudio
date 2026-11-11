import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/ui/glass.dart';
import 'package:pixstudio/ui/l10n.dart';
import 'package:pixstudio/ui/theme.dart';

void main() {
  testWidgets('glass design system renders', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: Px.theme(const PxAppearance()),
        home: LocaleScope(
          model: LocaleModel('en'),
          child: Scaffold(
            body: Center(
              child: GlassPanel(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Builder(
                      builder: (context) =>
                          Text('PixStudio', style: Px.display(context, 24)),
                    ),
                    const SizedBox(height: 12),
                    PxPill(label: 'New project', onTap: () {}),
                    const SizedBox(height: 12),
                    PxSlider(
                      value: 24,
                      min: 1,
                      max: 400,
                      label: 'Size',
                      onChanged: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('PixStudio'), findsOneWidget);
    expect(find.text('New project'), findsOneWidget);
    expect(find.text('Size'), findsOneWidget);
  });

  testWidgets('turkish locale translates', (tester) async {
    final model = LocaleModel('tr');
    await tester.pumpWidget(
      MaterialApp(
        home: LocaleScope(
          model: model,
          child: Builder(
            builder: (context) => Text(tr(context, 'Layers')),
          ),
        ),
      ),
    );
    expect(find.text('Katmanlar'), findsOneWidget);
  });
}