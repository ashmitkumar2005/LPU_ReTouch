import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/screens/fees_screen.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_service.dart';

const String _userId = 'SYN-USER';
const String _token = 'SYN-TOKEN';
const String _deviceId = 'flutter-syn-device';

ResponseBody _jsonBody(Object? body, {int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

class _FakeTransport implements HttpClientAdapter {
  final List<String> urls = [];
  late Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    urls.add(options.uri.toString());
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory tempDir;
  late _FakeTransport transport;

  Future<void> pumpFees(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: FeesScreen()));
    await tester.pumpAndSettle();
  }

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lpu_phase5b3_fees_');
    await CacheService().init(path: tempDir.path);
  });

  tearDownAll(() async {
    CacheService().debugResetClock();
    await CacheService().dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  setUp(() async {
    CacheService().debugWriteFault = null;
    await CacheService().invalidateAll();
    AuthService.resetForceLogout();
    FlutterSecureStorage.setMockInitialValues({
      'lpu_userId': _userId,
      'lpu_token': _token,
      'lpu_deviceId': _deviceId,
      'lpu_user': jsonEncode({
        'StudentName': 'Synthetic Student',
        'RegisterationNumber': 'SYN-REG-001',
      }),
    });
    await CacheService().set(
      'bearer_token',
      'Bearer SYN-JWT',
      ttl: CacheService.bearerTokenTTL,
    );
    CacheService().debugWriteFault = CacheWriteFault.returnFalse;
    transport = _FakeTransport();
    transport.handler = (_) async => _jsonBody([]);
    AuthService().rawDio.httpClientAdapter = transport;
  });

  group('Phase 05B.3 fee hub sanitized errors and stale statement guard', () {
    testWidgets('01. load failure is local and never renders raw exceptions',
        (tester) async {
      transport.handler = (_) async => _jsonBody(
            {
              'error':
                  'token=SYN-TOKEN RegNo 12345678 https://pay.example/?session=SYN '
                      'DioException stackTrace',
            },
            status: 500,
          );

      await pumpFees(tester);

      expect(
        find.text('Could not load fee data. Check your connection and try again.'),
        findsOneWidget,
      );
      expect(find.text('Try Again'), findsOneWidget);
      expect(find.textContaining('SYN-TOKEN'), findsNothing);
      expect(find.textContaining('12345678'), findsNothing);
      expect(find.textContaining('https://'), findsNothing);
      expect(find.textContaining('DioException'), findsNothing);
      expect(transport.urls, isNotEmpty);
    });

    testWidgets('02. statement failure shows local sanitized message',
        (tester) async {
      transport.handler = (options) async {
        final path = options.uri.path;
        if (path.contains('GetFinYearReceipt')) {
          return _jsonBody({
            'finYears': [
              {'YearName': '2025'},
              {'YearName': '2024'},
            ],
            'receiptNumbers': <dynamic>[],
          });
        }
        if (path.contains('StudentAccountStatmentForServiceNew') &&
            path.endsWith('/2024')) {
          return _jsonBody(
            {
              'error':
                  'token=SYN-TOKEN RegNo 12345678 https://pay.example/ '
                      'DioException stackTrace',
            },
            status: 500,
          );
        }
        if (path.contains('StudentAccountStatmentForServiceNew')) {
          return _jsonBody([
            {
              'YearName': '2025',
              'Narration': 'Synthetic tuition',
              'Balance': '100',
              'Date': '2026-01-01',
              'Amount': '50',
              'Type': 'Debit',
            },
          ]);
        }
        return _jsonBody([]);
      };

      await pumpFees(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, '2024'));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not load fee statement. Please try again.'),
        findsWidgets,
      );
      expect(find.textContaining('SYN-TOKEN'), findsNothing);
      expect(find.textContaining('12345678'), findsNothing);
      expect(find.textContaining('https://'), findsNothing);
      expect(find.textContaining('DioException'), findsNothing);
    });

    testWidgets('03. stale statement response cannot overwrite newer selection',
        (tester) async {
      final gate2024 = Completer<ResponseBody>();
      transport.handler = (options) {
        final path = options.uri.path;
        if (path.contains('GetFinYearReceipt')) {
          return Future<ResponseBody>.value(
            _jsonBody({
              'finYears': [
                {'YearName': '2025'},
                {'YearName': '2024'},
              ],
              'receiptNumbers': <dynamic>[],
            }),
          );
        }
        if (path.contains('StudentAccountStatmentForServiceNew') &&
            path.endsWith('/2024')) {
          return gate2024.future;
        }
        if (path.contains('StudentAccountStatmentForServiceNew') &&
            path.endsWith('/2025')) {
          return Future<ResponseBody>.value(
            _jsonBody([
              {
                'YearName': '2025',
                'Narration': 'Synthetic 2025',
                'Balance': '100',
                'Date': '2026-01-01',
                'Amount': '50',
                'Type': 'Debit',
              },
            ]),
          );
        }
        return Future<ResponseBody>.value(_jsonBody([]));
      };

      await pumpFees(tester);
      expect(find.text('Synthetic 2025'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, '2024'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, '2025'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Synthetic 2025'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      gate2024.complete(_jsonBody([
        {
          'YearName': '2024',
          'Narration': 'Synthetic 2024',
          'Balance': '200',
          'Date': '2025-01-01',
          'Amount': '75',
          'Type': 'Debit',
        },
      ]));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Synthetic 2025'), findsOneWidget);
      expect(find.text('Synthetic 2024'), findsNothing);
    });
  });
}
