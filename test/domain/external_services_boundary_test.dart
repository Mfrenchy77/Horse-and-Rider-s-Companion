import 'dart:async';
import 'dart:convert';

import 'package:authentication_repository/authentication_repository.dart';
import 'package:database_repository/database_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horseandriderscompanion/App/Cubit/app_cubit.dart';
import 'package:horseandriderscompanion/CommonWidgets/smart_image.dart';
import 'package:horseandriderscompanion/MainPages/Resources/Dialogs/CreateResourceDialog/cubit/create_resource_dialog_cubit.dart';
import 'package:horseandriderscompanion/Utilities/SharedPreferences/shared_prefs.dart';
import 'package:horseandriderscompanion/Utilities/link_metadata_service.dart';
import 'package:horseandriderscompanion/Utilities/location_lookup_service.dart';
import 'package:horseandriderscompanion/Utilities/notifications/push_notification_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockMessagesRepository extends Mock implements MessagesRepository {}

class _MockSkillTreeRepository extends Mock implements SkillTreeRepository {}

class _MockResourcesRepository extends Mock implements ResourcesRepository {}

class _MockRiderProfileRepository extends Mock
    implements RiderProfileRepository {}

class _MockHorseProfileRepository extends Mock
    implements HorseProfileRepository {}

class _MockAuthenticationRepository extends Mock
    implements AuthenticationRepository {}

class _FakePushNotificationService extends NoOpPushNotificationService {
  final List<String> registeredEmails = [];

  @override
  Future<void> ensureRegistered(String userEmail) async {
    registeredEmails.add(userEmail);
  }
}

class _FakeLinkMetadataService implements LinkMetadataService {
  _FakeLinkMetadataService({this.result, this.resolvedImage});

  final LinkMetadataResult? result;
  final String? resolvedImage;
  final List<(String, String?)> resolveCalls = [];

  @override
  Future<LinkMetadataResult?> fetchMetadata(
    String url, {
    bool forceRefresh = false,
  }) async => result;

  @override
  Future<String?> resolveImage(String pageUrl, {String? imageHint}) async {
    resolveCalls.add((pageUrl, imageHint));
    return resolvedImage ?? imageHint;
  }
}

class _InMemoryApiKeyProvider implements ApiKeyProvider {
  const _InMemoryApiKeyProvider({
    this.zipKey = 'zip-key',
    this.locationKey = 'loc-key',
  });

  final String zipKey;
  final String locationKey;

  @override
  Future<String> getMapsApiKey() async => 'maps-key';

  @override
  Future<String> getZipCodeApiKey() async => zipKey;

  @override
  Future<String> getLocationApiKey() async => locationKey;

  @override
  Future<String> getJsonLinkApiKey() async => 'json-key';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('External service boundaries', () {
    test(
      'AppCubit delegates device registration to injected '
      'PushNotificationService',
      () async {
        SharedPreferences.setMockInitialValues({});
        await SharedPrefs().init();
        final authRepo = _MockAuthenticationRepository();
        final riderRepo = _MockRiderProfileRepository();
        final skillRepo = _MockSkillTreeRepository();
        final resourcesRepo = _MockResourcesRepository();
        final pushService = _FakePushNotificationService();

        const user = User(
          id: 'u1',
          email: 'rider@example.com',
          name: 'Rider',
          isGuest: false,
          emailVerified: true,
        );
        final userController = StreamController<User?>.broadcast();
        addTearDown(userController.close);

        when(() => authRepo.currentUser).thenReturn(User.empty);
        when(() => authRepo.user).thenAnswer((_) => userController.stream);
        when(skillRepo.getSkills).thenAnswer(
          (_) => const Stream<List<Skill>>.empty(),
        );
        when(resourcesRepo.getResources).thenAnswer(
          (_) => const Stream<List<Resource>>.empty(),
        );
        when(
          () => riderRepo.getRiderProfile(email: 'rider@example.com'),
        ).thenAnswer(
          (_) => Stream.value(
            RiderProfile(id: 'u1', name: 'Rider', email: 'rider@example.com'),
          ),
        );

        final cubit = AppCubit(
          messagesRepository: _MockMessagesRepository(),
          skillTreeRepository: skillRepo,
          resourcesRepository: resourcesRepo,
          riderProfileRepository: riderRepo,
          horseProfileRepository: _MockHorseProfileRepository(),
          authenticationRepository: authRepo,
          pushNotificationService: pushService,
        );
        addTearDown(cubit.close);

        userController.add(user);
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(pushService.registeredEmails, ['rider@example.com']);
      },
    );

    test(
      'CreateResourceDialogCubit uses injected LinkMetadataService',
      () async {
        final cubit = CreateResourceDialogCubit(
          isEdit: false,
          resource: null,
          skills: const [],
          usersProfile: RiderProfile(
            id: 'u1',
            name: 'Alex',
            email: 'alex@example.com',
          ),
          resourcesRepository: _MockResourcesRepository(),
          linkMetadataService: _FakeLinkMetadataService(
            result: const LinkMetadataResult(
              title: 'Equine Balance Guide',
              description: 'Core training principles',
              imageUrl: 'https://cdn.example.com/raw.jpg',
            ),
            resolvedImage: 'https://cdn.example.com/resolved.jpg',
          ),
        );
        addTearDown(cubit.close);

        cubit.urlChanged('https://example.com/guide');
        await cubit.getMetadata('https://example.com/guide');

        expect(cubit.state.title, 'Equine Balance Guide');
        expect(cubit.state.description, 'Core training principles');
        expect(cubit.state.imageUrl, 'https://cdn.example.com/resolved.jpg');
        expect(cubit.state.urlFetchedStatus, UrlFetchedStatus.fetched);
      },
    );

    test(
      'LocationLookupService works with an in-memory ApiKeyProvider',
      () async {
        final service = LocationLookupService(
          keysRepository: const _InMemoryApiKeyProvider(
            locationKey: 'custom-loc-key',
            zipKey: 'custom-zip-key',
          ),
        );

        expect(await service.getLocationApiKey(), 'custom-loc-key');
        expect(await service.getZipCodeApiKey(), 'custom-zip-key');
      },
    );

    testWidgets(
      'SmartImage delegates image recovery to injected LinkMetadataService',
      (tester) async {
        final service = _FakeLinkMetadataService();
        await tester.pumpWidget(
          MaterialApp(
            home: SmartImage(
              'https://broken.example.com/missing.jpg',
              resourceUrl: 'https://example.com/article',
              config: const SmartImageConfig(
                proxyMode: SmartImageProxyMode.none,
              ),
              linkMetadataService: service,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(service.resolveCalls, [
          (
            'https://example.com/article',
            'https://broken.example.com/missing.jpg',
          ),
        ]);
      },
    );

    test(
      'CloudFunctionsLinkMetadataService deduplicates concurrent calls, '
      'caches results, supports forceRefresh, and parses gallery candidates',
      () async {
        var httpCalls = 0;
        final service = CloudFunctionsLinkMetadataService();

        await http.runWithClient(
          () async {
            final results = await Future.wait([
              service.fetchMetadata('https://example.com/shoulder-in'),
              service.fetchMetadata('https://example.com/shoulder-in'),
            ]);
            expect(httpCalls, 1);
            expect(results[0]?.title, 'Shoulder-In Guide');
            expect(results[0]?.candidateImages, [
              'https://example.com/hero.jpg',
              'https://example.com/diagram.jpg',
            ]);
            expect(results[0]?.metadataSource, 'html+wordpress-rest');

            // Cached call avoids extra HTTP request
            final cached = await service.fetchMetadata(
              'https://example.com/shoulder-in',
            );
            expect(cached?.title, 'Shoulder-In Guide');
            expect(httpCalls, 1);

            // forceRefresh bypasses cache
            final refreshed = await service.fetchMetadata(
              'https://example.com/shoulder-in',
              forceRefresh: true,
            );
            expect(refreshed?.title, 'Shoulder-In Guide #2');
            expect(httpCalls, 2);
          },
          () => MockClient((request) async {
            httpCalls += 1;
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            final isRefresh = body['refresh'] == true;
            return http.Response(
              jsonEncode({
                'title': isRefresh
                    ? 'Shoulder-In Guide #2'
                    : 'Shoulder-In Guide',
                'image': 'https://example.com/hero.jpg',
                'images': [
                  'https://example.com/hero.jpg',
                  'https://wsrv.nl/?url=https%3A%2F%2Fexample.com%2Fdiagram.jpg',
                ],
                'imageValidated': true,
                'metadataSource': 'html+wordpress-rest',
              }),
              200,
            );
          }),
        );
      },
    );
  });
}
