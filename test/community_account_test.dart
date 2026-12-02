import 'package:cricrise/main.dart';
import 'package:cricrise/services/community_api.dart';
import 'package:cricrise/services/progress_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Signed-out visitors can explore features without loading cricket data',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _AccountApi();
      await tester.pumpWidget(
        CricRiseApp(storage: _MemoryStorage(), communityApi: api),
      );
      await tester.pumpAndSettle();

      expect(find.text('What you can do on Overfield'), findsOneWidget);
      expect(find.text('Analyse'), findsOneWidget);
      expect(find.text('Organize'), findsOneWidget);
      expect(find.text('Welcome back'), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.tap(find.text('Explore features'));
      await tester.pumpAndSettle();
      expect(
        find.text('What you can do on Overfield').hitTestable(),
        findsOneWidget,
      );
      expect(api.communityRequests, 0);
      const helpAddress = 'overfieldcricket@gmail.com';
      expect(find.widgetWithText(TextButton, helpAddress), findsOneWidget);
      final about = find.widgetWithText(TextButton, 'About Overfield');
      await tester.ensureVisible(about);
      await tester.tap(about);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(TextButton, helpAddress),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Copy support email'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      for (final (store, instructions) in const [
        ('App Store', 'On iPhone or iPad'),
        ('Google Play', 'On Android'),
      ]) {
        final button = find.widgetWithText(OutlinedButton, store);
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('The $store listing is pending.'),
          findsOneWidget,
        );
        expect(find.textContaining(instructions), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
      }
      await _openSignIn(tester);

      final heading = find.text('Welcome back');
      expect(heading, findsOneWidget);
      expect(
        find.ancestor(of: heading, matching: find.byType(Scaffold)),
        findsOneWidget,
      );
      expect(find.widgetWithText(AppBar, 'Sign in'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Find your next match'), findsNothing);
      expect(ModalRoute.of(tester.element(heading))?.settings.name, '/sign-in');
      expect(find.text('Install the web app'), findsOneWidget);
      final terms = find.text('Terms and conditions');
      await tester.ensureVisible(terms);
      await tester.tap(terms);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining('Community conduct.'), findsOneWidget);
      expect(find.text('Find your next match'), findsNothing);
      expect(api.communityRequests, 0);
      expect(api.signedIn, isFalse);
    },
  );

  testWidgets(
    'Dashboard sign-in restores the session and displays private application statuses',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _AccountApi();

      Future<void> openApp() async {
        await tester.pumpWidget(
          CricRiseApp(storage: _MemoryStorage(), communityApi: api),
        );
        await tester.pumpAndSettle();
      }

      await openApp();
      await _openSignIn(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Email, phone, or username'),
        'captain',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Password'),
        'temporary-password',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
      expect(api.signedIn, isTrue);
      expect(find.text('Find your next match'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Account'));
      await tester.pumpAndSettle();
      expect(find.text('My applications'), findsOneWidget);
      expect(find.text('City Cup'), findsOneWidget);
      expect(find.text('accepted'), findsOneWidget);
      expect(find.text('My published tournaments'), findsOneWidget);
      expect(find.text('Club Cup'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await openApp();
      expect(find.widgetWithText(TextButton, 'Account'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
      await tester.pumpAndSettle();
      expect(api.signedIn, isFalse);
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(find.text('What you can do on Overfield'), findsOneWidget);
      expect(find.text('Find your next match'), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      expect(find.text('City Cup'), findsNothing);
    },
  );

  testWidgets('A new user can register from the public home', (tester) async {
    final api = _AccountApi();
    await tester.pumpWidget(
      CricRiseApp(storage: _MemoryStorage(), communityApi: api),
    );
    await tester.pumpAndSettle();

    await _openSignIn(tester);
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Sign in'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Public display name'),
      'New Captain',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Email address'),
      'captain@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password'),
      'temporary-password',
    );
    final register = find.widgetWithText(FilledButton, 'Register');
    await tester.ensureVisible(register);
    await tester.tap(register);
    await tester.pumpAndSettle();
    expect(api.registeredName, isNull);
    final accept = find.byType(CheckboxListTile);
    await tester.ensureVisible(accept);
    await tester.tap(accept);
    await tester.pumpAndSettle();
    await tester.ensureVisible(register);
    await tester.tap(register);
    await tester.pumpAndSettle();
    expect(api.registeredName, 'New Captain');
    expect(api.registeredContact, 'captain@example.com');
    expect(api.acceptedTerms, '2026-11-29');
    await tester.tap(find.widgetWithText(TextButton, 'Account'));
    await tester.pumpAndSettle();
    expect(find.text('captain@example.com'), findsOneWidget);
    expect(find.text('My applications'), findsOneWidget);
  });
}

Future<void> _openSignIn(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
  await tester.pumpAndSettle();
}

class _AccountApi extends CommunityApi {
  bool signedIn = false;
  int communityRequests = 0;
  String? acceptedTerms;
  String? registeredName;
  String? registeredContact;

  @override
  Future<CommunityRecord> get(String path) async {
    if (path == '/api/community') communityRequests++;
    return {
      'user': signedIn
          ? {
              'id': 9,
              'name': registeredName ?? 'Jamie',
              'username': registeredContact == null ? 'captain' : null,
              'contact': registeredContact,
              'contactType': registeredContact?.startsWith('+') == true
                  ? 'phone'
                  : 'email',
            }
          : null,
      'applications': [
        if (signedIn)
          {
            'name': 'City Cup',
            'team': 'City XI',
            'city': 'Pune',
            'date': '2027-03-14',
            'status': 'accepted',
          },
      ],
      'tournaments': [
        if (signedIn)
          {
            'name': 'Club Cup',
            'city': 'Pune',
            'date': '2027-03-15',
            'status': 'open',
          },
      ],
    };
  }

  @override
  Future<void> post(String path, [Map<String, Object?> data = const {}]) async {
    if (path == '/api/register') {
      acceptedTerms = data['termsVersion'] as String;
      registeredName = data['name'] as String;
      registeredContact = data['contact'] as String;
    }
    signedIn = path != '/api/logout';
  }
}

class _MemoryStorage implements ProgressStorage {
  @override
  Future<Set<String>> read() async => {};

  @override
  Future<void> write(Set<String> selections) async {}
}
