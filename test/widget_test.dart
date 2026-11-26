import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uthmovil/ui/widgets.dart';

void main() {
  test('Puntos cardinales en español', () {
    expect(cardinalName(0), 'N');
    expect(cardinalName(359), 'N');
    expect(cardinalName(90), 'E');
    expect(cardinalName(225), 'SO');
    expect(cardinalName(300), 'NO');
  });

  test('La brújula gira por el camino más corto', () {
    expect(signedAngle(350, 10), closeTo(20, 1e-9));
    expect(signedAngle(10, 350), closeTo(-20, 1e-9));
    expect(signedAngle(0, 180), closeTo(180, 1e-9));
  });

  testWidgets('La brújula se dibuja y sigue el rumbo del sensor', (tester) async {
    final heading = ValueNotifier<double?>(null);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
        child: CompassDial(heading: heading, bearing: 90)))));
    expect(find.text('Esperando la brújula del teléfono…'), findsOneWidget);
    heading.value = 80;
    await tester.pump();
    heading.value = 95;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
