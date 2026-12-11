import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/models/config_models.dart';
import 'package:obsidianscout_app/services/scouting_draft_service.dart';
import 'package:obsidianscout_app/widgets/dynamic_field_widget.dart';

void main() {
  group('ScoutingConfigModel serialization round-trip', () {
    test('preserves analytics fieldId and unknown keys', () {
      final raw = {
        'version': 2,
        'title': 'Test Form',
        'customTopKey': 'keep-me',
        'fields': [
          {
            'id': 'f1',
            'label': 'Field 1',
            'type': 'timer',
            'mode': 'cycle',
            'customFieldKey': 42,
          }
        ],
        'analytics': [
          {
            'id': 'avg_f1',
            'title': 'Avg Field 1',
            'type': 'avg',
            'fieldId': 'f1',
            'customWidgetKey': true,
          }
        ],
      };

      final parsed = ScoutingConfigModel.fromJson(raw);
      final encoded = parsed.toJson();

      expect(encoded['customTopKey'], 'keep-me');
      expect((encoded['fields'] as List).first['customFieldKey'], 42);
      expect((encoded['analytics'] as List).first['fieldId'], 'f1');
      expect((encoded['analytics'] as List).first['customWidgetKey'], true);
    });

    test('safely handles non-standard Map types in fields and analytics', () {
      final raw = <String, dynamic>{
        'fields': [
          <dynamic, dynamic>{'id': 'f1', 'label': 'F1', 'type': 'counter'},
        ],
        'analytics': [
          <dynamic, dynamic>{'id': 'a1', 'title': 'A1', 'type': 'count'},
        ],
      };

      final parsed = ScoutingConfigModel.fromJson(raw);
      expect(parsed.fields.length, 1);
      expect(parsed.analytics.length, 1);
    });
  });

  group('DynamicFieldWidget edge cases', () {
    testWidgets('Slider with min >= max and step == 0 renders without throwing', (tester) async {
      final field = ScoutingFieldModel(
        id: 'sl',
        label: 'Slider',
        type: 'slider',
        min: 15,
        max: 10,
        step: 0,
      );

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DynamicFieldWidget(
            field: field,
            currentValue: 12,
            onChanged: (_) {},
          ),
        ),
      ));

      expect(find.byType(Slider), findsOneWidget);
    });

    testWidgets('Rating with negative max renders safely', (tester) async {
      final field = ScoutingFieldModel(
        id: 'rt',
        label: 'Rating',
        type: 'rating',
        max: -3,
      );

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DynamicFieldWidget(
            field: field,
            currentValue: 1,
            onChanged: (_) {},
          ),
        ),
      ));

      expect(find.byType(IconButton), findsOneWidget);
    });

    testWidgets('Select with duplicate option values deduplicates without crashing', (tester) async {
      final field = ScoutingFieldModel(
        id: 'sel',
        label: 'Select',
        type: 'select',
        options: [
          ScoutingOptionModel(label: 'Opt A', value: 'dup'),
          ScoutingOptionModel(label: 'Opt B', value: 'dup'),
          ScoutingOptionModel(label: 'Opt C', value: 'unique'),
        ],
      );

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DynamicFieldWidget(
            field: field,
            currentValue: 'dup',
            onChanged: (_) {},
          ),
        ),
      ));

      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    });
  });

  group('ScoutingDraftService.hasMeaningfulData edge cases', () {
    test('detects fractional number changes and ignores zero timer', () {
      final config = ScoutingConfigModel(
        fields: [
          ScoutingFieldModel(id: 'num', label: 'Num', type: 'number', min: 0),
          ScoutingFieldModel(id: 'tm', label: 'Timer', type: 'timer'),
        ],
      );

      expect(
        ScoutingDraftService.hasMeaningfulData({'num': 0.5, 'tm': 0.0}, config),
        isTrue,
      );
      expect(
        ScoutingDraftService.hasMeaningfulData({'num': 0, 'tm': 0.0}, config),
        isFalse,
      );
    });
  });
}
