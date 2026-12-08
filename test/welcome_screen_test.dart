import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maypi/app/app.dart';
import 'package:maypi/app/citizen_entry.dart';
import 'package:maypi/features/home/presentation/citizen_home_screen.dart';
import 'package:maypi/features/map/views/citizen_map_screen.dart';
import 'package:maypi/features/welcome/views/welcome_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('welcome screen matches the onboarding content', (tester) async {
    tester.view.physicalSize = const Size(535, 1183);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final preferences = _TestPreferences();
    await tester.pumpWidget(_citizenApp(preferences));
    await tester.pumpAndSettle();

    expect(find.text('Tu ciudad limpia,\na tiempo'), findsOneWidget);
    expect(
      find.text('Recojo puntual y reciclaje inteligente en\nAbancay'),
      findsOneWidget,
    );
    expect(find.text('Continuar'), findsOneWidget);
    expect(find.bySemanticsLabel('Maypi'), findsOneWidget);
    expect(find.bySemanticsLabel('Página 1 de 3'), findsOneWidget);

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_citizenApp(preferences));
    await tester.pumpAndSettle();
    expect(preferences.values, isEmpty);
    expect(find.bySemanticsLabel('Página 1 de 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('completing welcome opens Inicio with access to the map', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final preferences = _TestPreferences();
    await tester.pumpWidget(_citizenApp(preferences));
    await tester.pumpAndSettle();

    for (final label in ['Continuar', 'Continuar', 'Comenzar']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(CitizenHomeScreen), findsOneWidget);
    expect(find.text('Hola 👋'), findsOneWidget);
    expect(find.text('Datos de demostración'), findsOneWidget);
    expect(find.text('8 min'), findsOneWidget);
    expect(find.text('Ruta activa'), findsOneWidget);

    await tester.tap(find.text('Horarios').first);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('disponibles en una futura etapa'),
      findsOneWidget,
    );
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('En vivo'));
    await tester.pumpAndSettle();
    expect(find.byType(CitizenMapScreen), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(CitizenHomeScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_citizenApp(preferences));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(CitizenHomeScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the menu opens conductor mode and returns to Inicio', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaypiApp(
        entry: CitizenHomeScreen(
          operatorBuilder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Ingreso de conductor')),
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Menú'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modo conductor'));
    await tester.pumpAndSettle();
    expect(find.text('Ingreso de conductor'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Hola 👋'), findsOneWidget);
  });

  testWidgets('the demo menu explains that conductor mode requires Supabase', (
    tester,
  ) async {
    await tester.pumpWidget(const MaypiApp(entry: CitizenHomeScreen()));
    await tester.tap(find.byTooltip('Menú'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modo conductor'));
    await tester.pumpAndSettle();
    expect(find.textContaining('conectada a Supabase'), findsOneWidget);
  });

  testWidgets('buttons advance through all three slides before starting', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var started = false;
    await tester.pumpWidget(
      MaterialApp(home: WelcomeScreen(onStart: () => started = true)),
    );
    await tester.pumpAndSettle();

    final button = find.byType(FilledButton);
    final buttonBounds = tester.getRect(button);

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Sigue el recorrido'), findsOneWidget);
    expect(find.text('Continuar'), findsOneWidget);
    expect(tester.getRect(button), buttonBounds);
    expect(find.bySemanticsLabel('Página 2 de 3'), findsOneWidget);
    expect(started, isFalse);

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Reporta acumulaciones'), findsOneWidget);
    expect(find.text('Comenzar'), findsOneWidget);
    expect(tester.getRect(button), buttonBounds);
    expect(find.bySemanticsLabel('Página 3 de 3'), findsOneWidget);
    expect(started, isFalse);

    await tester.tap(find.text('Comenzar'));
    await tester.pumpAndSettle();
    expect(started, isTrue);
  });

  testWidgets('swipe animates the dots while the footer stays fixed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_citizenApp(_TestPreferences()));
    await tester.pumpAndSettle();

    final button = find.byType(FilledButton);
    final landscape = find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image is AssetImage &&
          (widget.image as AssetImage).assetName ==
              'assets/images/welcome_landscape_green.png',
    );
    final buttonBounds = tester.getRect(button);
    final landscapeBounds = tester.getRect(landscape);
    final dots = find.descendant(
      of: find.bySemanticsLabel('Página 1 de 3'),
      matching: find.byType(Container),
    );
    final firstDotWidth = tester.getSize(dots.at(0)).width;
    final secondDotWidth = tester.getSize(dots.at(1)).width;

    final swipe = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    await swipe.moveBy(const Offset(-25, 0));
    await swipe.moveBy(const Offset(-100, 0));
    await tester.pump();

    expect(tester.getRect(button), buttonBounds);
    expect(tester.getRect(landscape), landscapeBounds);
    expect(tester.getSize(dots.at(0)).width, lessThan(firstDotWidth));
    expect(tester.getSize(dots.at(1)).width, greaterThan(secondDotWidth));

    await swipe.moveBy(const Offset(-180, 0));
    await swipe.up();
    await tester.pumpAndSettle();
    expect(find.text('Sigue el recorrido'), findsOneWidget);
    expect(tester.getRect(button), buttonBounds);
    expect(tester.getRect(landscape), landscapeBounds);

    await tester.drag(find.byType(PageView), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Página 1 de 3'), findsOneWidget);
    expect(find.text('Continuar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Widget _citizenApp(SharedPreferencesAsync preferences) =>
    MaypiApp(entry: CitizenEntry(preferences: preferences));

class _TestPreferences extends Fake implements SharedPreferencesAsync {
  final values = <String, bool>{};

  @override
  Future<bool?> getBool(String key) async => values[key];

  @override
  Future<void> setBool(String key, bool value) async {
    values[key] = value;
  }
}
