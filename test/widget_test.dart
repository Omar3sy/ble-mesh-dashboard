import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mesh_sense/main.dart';

void main() {
  testWidgets('MeshSense smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const MeshSenseApp());

    // Basic check to see if the app starts
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
