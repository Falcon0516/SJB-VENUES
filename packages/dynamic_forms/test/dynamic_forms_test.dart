import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dynamic_forms/dynamic_forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('evaluates visible_if rules and validates schema constraints', () {
    const condField = DynamicFieldSchema(
      key: 'gstin',
      type: DynamicFieldType.text,
      label: 'GSTIN',
      required: true,
      visibleIf: VisibilityRule(
        fieldKey: 'has_gst',
        op: VisibilityOp.eq,
        value: true,
      ),
    );

    expect(
      FormSchemaEngine.isFieldVisible(condField, const {'has_gst': false}),
      isFalse,
    );
    expect(
      FormSchemaEngine.isFieldVisible(condField, const {'has_gst': true}),
      isTrue,
    );
    expect(
      FormSchemaEngine.validateFieldValue(condField, const {'has_gst': false}),
      isNull,
    );
    expect(
      FormSchemaEngine.validateFieldValue(condField, const {'has_gst': true}),
      isNotNull,
    );

    const invalidSchema = DynamicFormSchema(
      key: FormKey.customiser,
      version: 1,
      title: 'Test',
      sections: [
        DynamicFormSectionSchema(
          id: 's1',
          title: 'S1',
          fields: [
            DynamicFieldSchema(
              key: 'choice_1',
              type: DynamicFieldType.singleChoice,
              label: 'Pick one',
            ),
          ],
        ),
      ],
    );
    expect(FormSchemaEngine.validateSchema(invalidSchema), isNotEmpty);
  });

  testWidgets('DynamicFormRenderer renders stepper mode and conditional field',
      (tester) async {
    var answers = <String, dynamic>{'has_gst': false};
    const schema = DynamicFormSchema(
      key: FormKey.profile,
      version: 1,
      title: 'Profile',
      sections: [
        DynamicFormSectionSchema(
          id: 'org',
          title: 'Organisation',
          fields: [
            DynamicFieldSchema(
              key: 'has_gst',
              type: DynamicFieldType.toggle,
              label: 'Registered for GST',
            ),
            DynamicFieldSchema(
              key: 'gstin',
              type: DynamicFieldType.text,
              label: 'GSTIN Number',
              visibleIf: VisibilityRule(
                fieldKey: 'has_gst',
                op: VisibilityOp.eq,
                value: true,
              ),
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: DynamicFormRenderer(
                schema: schema,
                answers: answers,
                mode: FormPresentationMode.stepperCards,
                onChanged: (next) => setState(() => answers = next),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('GSTIN Number'), findsNothing);
    await tester.tap(find.text('Registered for GST'));
    await tester.pumpAndSettle();
    expect(find.text('GSTIN Number'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '29AAACB1234F1Z5');
    await tester.pump();
    expect(answers['gstin'], '29AAACB1234F1Z5');
  });

  testWidgets('DynamicFormBuilder adds field and validates schema',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var schema = const DynamicFormSchema(
      key: FormKey.profile,
      version: 1,
      title: 'Profile',
      sections: [
        DynamicFormSectionSchema(
          id: 'org',
          title: 'Organisation',
          fields: [
            DynamicFieldSchema(
              key: 'org_name',
              type: DynamicFieldType.text,
              label: 'Organisation Name',
              required: true,
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(isDesktop: true),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: DynamicFormBuilder(
                schema: schema,
                onSchemaChanged: (next) => setState(() => schema = next),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Organisation Name'), findsWidgets);
    await tester.tap(find.text('toggle'));
    await tester.pumpAndSettle();
    expect(schema.sections.first.fields.length, 2);
  });

  testWidgets(
      'DynamicFormRenderer updates empty text controllers when external answers load',
      (tester) async {
    var answers = <String, dynamic>{};
    late StateSetter outerSetState;
    const schema = DynamicFormSchema(
      key: FormKey.profile,
      version: 1,
      title: 'Profile',
      sections: [
        DynamicFormSectionSchema(
          id: 'org',
          title: 'Organisation',
          fields: [
            DynamicFieldSchema(
              key: 'organisation',
              type: DynamicFieldType.text,
              label: 'Organisation / Institution name',
            ),
            DynamicFieldSchema(
              key: 'profession',
              type: DynamicFieldType.text,
              label: 'Role / Profession',
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              outerSetState = setState;
              return SingleChildScrollView(
                child: DynamicFormRenderer(
                  schema: schema,
                  answers: answers,
                  onChanged: (next) => setState(() => answers = next),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Akshay Robotics Lab'), findsNothing);

    outerSetState(() {
      answers = <String, dynamic>{
        'organisation': 'Akshay Robotics Lab',
        'profession': 'Founder',
      };
    });
    await tester.pumpAndSettle();

    expect(find.text('Akshay Robotics Lab'), findsOneWidget);
    expect(find.text('Founder'), findsOneWidget);
  });
}
