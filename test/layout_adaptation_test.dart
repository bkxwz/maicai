import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:li_cal/widgets/numpad.dart';

void main() {
  group('NumPad compact & large-text layout adaptation', () {
    testWidgets(
      'fits within tight Honor X70 viewport (320dp wide, 1.3x text) without overflow',
      (tester) async {
        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          errors.add(details);
        };
        addTearDown(() {
          FlutterError.onError = prevOnError;
        });

        var confirmed = false;
        var cleared = false;

        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 704),
                padding: EdgeInsets.only(top: 33, bottom: 34),
                textScaler: TextScaler.linear(1.3),
              ),
              child: Scaffold(
                body: SafeArea(
                  top: false,
                  bottom: true,
                  child: Column(
                    children: [
                      // 模拟顶部绿栏 + 九宫格 + 金额输入栏占用高度后的剩余空间
                      const SizedBox(height: 410),
                      Expanded(
                        child: NumPad(
                          onKeyTap: (_) {},
                          onBackspace: () {},
                          onClear: () => cleared = true,
                          onConfirm: () => confirmed = true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(errors, isEmpty);

        final confirmFinder = find.text('确认记账');
        final clearFinder = find.text('清零');
        expect(confirmFinder, findsOneWidget);
        expect(clearFinder, findsOneWidget);

        final confirmRect = tester.getRect(confirmFinder);
        final clearRect = tester.getRect(clearFinder);
        // 底部安全区上沿为 704 - 34 = 670，确认记账与清零必须完整位于导航栏之上
        expect(confirmRect.bottom, lessThanOrEqualTo(670.0));
        expect(clearRect.bottom, lessThanOrEqualTo(670.0));
        expect(confirmRect.right, lessThanOrEqualTo(320.0));

        await tester.tap(confirmFinder);
        await tester.tap(clearFinder);
        expect(confirmed, isTrue);
        expect(cleared, isTrue);
      },
    );

    testWidgets(
      'renders cleanly on standard viewport (411x915, 1.0x text)',
      (tester) async {
        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          errors.add(details);
        };
        addTearDown(() {
          FlutterError.onError = prevOnError;
        });

        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(411, 915),
                padding: EdgeInsets.only(top: 28, bottom: 24),
              ),
              child: Scaffold(
                body: SafeArea(
                  child: Center(
                    child: SizedBox(
                      width: 411,
                      height: 360,
                      child: NumPad(
                        onKeyTap: (_) {},
                        onBackspace: () {},
                        onClear: () {},
                        onConfirm: () {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(errors, isEmpty);
        expect(find.text('确认记账'), findsOneWidget);
        expect(find.text('清零'), findsOneWidget);
      },
    );
  });
}
