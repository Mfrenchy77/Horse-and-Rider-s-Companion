// ignore_for_file: lines_longer_than_80_chars

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/MainPages/Dictionary/firebase_dictionary_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  setUp(FirebaseDictionaryStore.resetAppCheckForTesting);
  tearDown(FirebaseDictionaryStore.resetAppCheckForTesting);

  group('FirebaseDictionaryStore verification handling', () {
    test(
      'falls back to production public reCAPTCHA key when unset, activates App Check once, and sends token for image and text submissions',
      () async {
        final requests = <http.Request>[];
        final activatedKeys = <String>[];
        var tokenCalls = 0;

        final client = MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode({
              'result': {'id': 'sub-1', 'status': 'submitted'},
            }),
            200,
          );
        });

        final store = FirebaseDictionaryStore(
          httpClient: client,
          isWebOverride: true,
          useEmulatorOverride: false,
          projectIdOverride: 'horse-and-riders-compani-d2bd4',
          recaptchaSiteKeyOverride: '',
          webHostOverride: 'horseandriderscompanion.com',
          idTokenProvider: () async => 'firebase-id-token',
          activateAppCheck: (siteKey) async {
            activatedKeys.add(siteKey);
          },
          getAppCheckToken: () async {
            tokenCalls++;
            return 'app-check-token-$tokenCalls';
          },
        );

        await store.executeAction('submitDictionarySuggestion', {
          'submissionId': 'sub-image-1234567890',
          'kind': 'image_contribution',
          'term': 'Training Pyramid',
          'termId': 'training-pyramid',
        });
        await store.executeAction('submitDictionarySuggestion', {
          'submissionId': 'sub-text-1234567890',
          'kind': 'correction',
          'term': 'Training Pyramid',
          'termId': 'training-pyramid',
        });

        expect(activatedKeys, ['6LeFXhwpAAAAAFgd08o3AW1cnwkGryOd6zzX1cVl']);
        expect(tokenCalls, 2);
        expect(requests, hasLength(2));
        expect(
          requests[0].url.toString(),
          'https://us-central1-horse-and-riders-compani-d2bd4.cloudfunctions.net/submitDictionarySuggestion',
        );
        expect(requests[0].headers['Authorization'], 'Bearer firebase-id-token');
        expect(requests[0].headers['X-Firebase-AppCheck'], 'app-check-token-1');
        expect(requests[1].headers['X-Firebase-AppCheck'], 'app-check-token-2');
      },
    );

    test(
      'explicit DICTIONARY_RECAPTCHA_SITE_KEY override takes precedence over production fallback',
      () async {
        final activatedKeys = <String>[];
        final client = MockClient(
          (_) async =>
              http.Response(jsonEncode({'result': <String, dynamic>{}}), 200),
        );
        final store = FirebaseDictionaryStore(
          httpClient: client,
          isWebOverride: true,
          useEmulatorOverride: false,
          projectIdOverride: 'horse-and-riders-compani-d2bd4',
          recaptchaSiteKeyOverride: 'override-site-key',
          webHostOverride: 'horseandriderscompanion.com',
          idTokenProvider: () async => 'id-tok',
          activateAppCheck: (siteKey) async {
            activatedKeys.add(siteKey);
          },
          getAppCheckToken: () async => 'app-check-tok',
        );

        await store.executeAction('submitDictionarySuggestion', {
          'submissionId': 'sub-override-123456',
          'kind': 'new_term',
          'term': 'Shoulder-in',
        });

        expect(activatedKeys, ['override-site-key']);
      },
    );

    test(
      'non-production project without site key fails closed with setup message before App Check or HTTP',
      () async {
        var activateCalled = false;
        var httpCalled = false;
        final store = FirebaseDictionaryStore(
          httpClient: MockClient((_) async {
            httpCalled = true;
            return http.Response('{}', 200);
          }),
          isWebOverride: true,
          useEmulatorOverride: false,
          projectIdOverride: 'staging-project',
          recaptchaSiteKeyOverride: '',
          webHostOverride: 'staging.example.com',
          idTokenProvider: () async => 'id-tok',
          activateAppCheck: (_) async {
            activateCalled = true;
          },
          getAppCheckToken: () async => 'tok',
        );

        await expectLater(
          store.executeAction('submitDictionarySuggestion', {
            'submissionId': 'sub-staging-123456',
            'kind': 'image_contribution',
          }),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              'Dictionary submissions are awaiting verification setup. '
                  'Please try again later.',
            ),
          ),
        );
        expect(activateCalled, isFalse);
        expect(httpCalled, isFalse);
      },
    );

    test(
      'activation failure does not latch activation state and allows clean retry',
      () async {
        var attempt = 0;
        var requests = 0;
        final store = FirebaseDictionaryStore(
          httpClient: MockClient((_) async {
            requests++;
            return http.Response(
              jsonEncode({'result': <String, dynamic>{}}),
              200,
            );
          }),
          isWebOverride: true,
          useEmulatorOverride: false,
          projectIdOverride: 'horse-and-riders-compani-d2bd4',
          recaptchaSiteKeyOverride: '',
          webHostOverride: 'horseandriderscompanion.com',
          idTokenProvider: () async => 'id-tok',
          activateAppCheck: (_) async {
            attempt++;
            if (attempt == 1) {
              throw Exception('reCAPTCHA script failed to load');
            }
          },
          getAppCheckToken: () async => 'recovered-token',
        );

        await expectLater(
          store.executeAction('submitDictionarySuggestion', {
            'submissionId': 'sub-retry-12345678',
            'kind': 'image_contribution',
          }),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              allOf(
                contains('Could not verify this submission right now'),
                isNot(contains('awaiting verification setup')),
              ),
            ),
          ),
        );
        expect(requests, 0);

        await store.executeAction('submitDictionarySuggestion', {
          'submissionId': 'sub-retry-12345678',
          'kind': 'image_contribution',
        });
        expect(attempt, 2);
        expect(requests, 1);
      },
    );

    test(
      'empty or throwing App Check token gives distinct localhost vs production-domain guidance',
      () async {
        final client = MockClient((_) async => http.Response('{}', 200));

        final localhostStore = FirebaseDictionaryStore(
          httpClient: client,
          isWebOverride: true,
          useEmulatorOverride: false,
          projectIdOverride: 'horse-and-riders-compani-d2bd4',
          webHostOverride: 'localhost',
          idTokenProvider: () async => 'id-tok',
          activateAppCheck: (_) async {},
          getAppCheckToken: () async => throw Exception('403 site key domain'),
        );

        await expectLater(
          localhostStore.executeAction('submitDictionarySuggestion', {
            'submissionId': 'sub-local-12345678',
          }),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              allOf(
                contains('localhost'),
                contains('authorized production domain'),
                isNot(contains('awaiting verification setup')),
              ),
            ),
          ),
        );

        final prodEmptyTokenStore = FirebaseDictionaryStore(
          httpClient: client,
          isWebOverride: true,
          useEmulatorOverride: false,
          projectIdOverride: 'horse-and-riders-compani-d2bd4',
          webHostOverride: 'horseandriderscompanion.com',
          idTokenProvider: () async => 'id-tok',
          activateAppCheck: (_) async {},
          getAppCheckToken: () async => '   ',
        );

        await expectLater(
          prodEmptyTokenStore.executeAction('submitDictionarySuggestion', {
            'submissionId': 'sub-empty-12345678',
          }),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              contains('Could not verify this submission right now'),
            ),
          ),
        );
      },
    );

    test(
      'translates generic 401 Unauthorized on submission to clear reload message while preserving specific server messages',
      () async {
        var callCount = 0;
        final store = FirebaseDictionaryStore(
          httpClient: MockClient((_) async {
            callCount++;
            if (callCount == 1) {
              return http.Response(
                jsonEncode({
                  'error': {'status': 'UNAUTHENTICATED', 'message': 'Unauthorized'},
                }),
                401,
              );
            }
            return http.Response(
              jsonEncode({
                'error': {
                  'status': 'RESOURCE_EXHAUSTED',
                  'message': 'Please try again tomorrow.',
                },
              }),
              429,
            );
          }),
          isWebOverride: true,
          useEmulatorOverride: false,
          projectIdOverride: 'horse-and-riders-compani-d2bd4',
          webHostOverride: 'horseandriderscompanion.com',
          idTokenProvider: () async => 'id-tok',
          activateAppCheck: (_) async {},
          getAppCheckToken: () async => 'tok',
        );

        await expectLater(
          store.executeAction('submitDictionarySuggestion', {
            'submissionId': 'sub-401-123456789',
          }),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              'App verification failed. Please reload the page and try again.',
            ),
          ),
        );

        await expectLater(
          store.executeAction('submitDictionarySuggestion', {
            'submissionId': 'sub-429-123456789',
          }),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              'Please try again tomorrow.',
            ),
          ),
        );
      },
    );

    test(
      'emulator mode and non-submission callables do not invoke App Check',
      () async {
        var activateCalled = false;
        var tokenCalled = false;
        final urls = <String>[];
        final client = MockClient((request) async {
          urls.add(request.url.toString());
          return http.Response(
            jsonEncode({'result': <String, dynamic>{}}),
            200,
          );
        });

        final emulatorStore = FirebaseDictionaryStore(
          httpClient: client,
          isWebOverride: true,
          useEmulatorOverride: true,
          projectIdOverride: 'demo-horse-rules',
          idTokenProvider: () async => 'emu-id-token',
          activateAppCheck: (_) async {
            activateCalled = true;
          },
          getAppCheckToken: () async {
            tokenCalled = true;
            return 'unexpected';
          },
        );

        await emulatorStore.executeAction('submitDictionarySuggestion', {
          'submissionId': 'sub-emu-123456789',
        });

        final prodAdminStore = FirebaseDictionaryStore(
          httpClient: client,
          isWebOverride: true,
          useEmulatorOverride: false,
          projectIdOverride: 'horse-and-riders-compani-d2bd4',
          idTokenProvider: () async => 'admin-id-token',
          activateAppCheck: (_) async {
            activateCalled = true;
          },
          getAppCheckToken: () async {
            tokenCalled = true;
            return 'unexpected';
          },
        );

        await prodAdminStore.executeAction('editDictionary', {
          'action': 'review',
          'id': 'sub-1',
          'status': 'approved',
        });

        expect(activateCalled, isFalse);
        expect(tokenCalled, isFalse);
        expect(urls, [
          'http://127.0.0.1:5001/demo-horse-rules/us-central1/submitDictionarySuggestion',
          'https://us-central1-horse-and-riders-compani-d2bd4.cloudfunctions.net/editDictionary',
        ]);
      },
    );

    test(
      'warmUpSubmissionVerification pre-activates and warms initial token once on production web domain',
      () async {
        var activateCount = 0;
        var tokenFetchCount = 0;
        final store = FirebaseDictionaryStore(
          httpClient: MockClient(
            (_) async =>
                http.Response(jsonEncode({'result': <String, dynamic>{}}), 200),
          ),
          isWebOverride: true,
          useEmulatorOverride: false,
          projectIdOverride: 'horse-and-riders-compani-d2bd4',
          webHostOverride: 'horseandriderscompanion.com',
          idTokenProvider: () async => 'id-tok',
          activateAppCheck: (_) async {
            activateCount++;
            await Future<void>.delayed(const Duration(milliseconds: 10));
          },
          getAppCheckToken: () async {
            tokenFetchCount++;
            return 'warm-token';
          },
        )
          ..warmUpSubmissionVerification()
          ..warmUpSubmissionVerification();
        await Future<void>.delayed(const Duration(milliseconds: 30));

        expect(activateCount, 1);
        expect(tokenFetchCount, 1);

        await store.executeAction('submitDictionarySuggestion', {
          'submissionId': 'sub-warm-123456789',
        });

        expect(activateCount, 1);
        expect(tokenFetchCount, 2);
      },
    );
  });
}
