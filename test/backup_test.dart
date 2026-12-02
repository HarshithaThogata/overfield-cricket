import 'signed_in_api.dart';

import 'package:cricrise/main.dart';
import 'package:cricrise/services/backup_codec.dart';
import 'package:cricrise/services/progress_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'Backup decoder rejects malformed documents and preserves valid records',
    () {
      const saved = {
        'drill:straight-drives',
        'match:local-league-titans-warriors',
        'document:profile:{"name":"Sam","role":"Batter","team":"City","batting":"Right","bowling":"Left"}',
      };
      expect(decodeBackup(encodeBackup(saved)), saved);
      expect(
        () => decodeBackup(
          encodeBackup({
            'document:grounds:[{"name":"Pitch","area":"City","pitch":"Turf","facilities":"Nets","extra":{}}]',
          }),
        ),
        throwsFormatException,
      );
      expect(
        () => decodeBackup(
          encodeBackup({
            'document:practice-draft:{"firstTeam":"A","secondTeam":"B","overs":1.0,"first":[]}',
          }),
        ),
        throwsFormatException,
      );
      expect(() => decodeBackup('{"format":"missing"}'), throwsFormatException);
    },
  );

  testWidgets('Restore validates and asks before replacing existing data', (
    tester,
  ) async {
    final storage = _Storage();
    await tester.pumpWidget(
      CricRiseApp(storage: storage, communityApi: const SignedInTestApi()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Backup and restore'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'invalid');
    await tester.tap(find.text('Restore backup'));
    await tester.pumpAndSettle();
    expect(find.textContaining('could not be read'), findsOneWidget);
    expect(storage.data, {'drill:straight-drives'});

    await tester.enterText(
      find.byType(TextField),
      encodeBackup({'drill:ground-fielding'}),
    );
    await tester.tap(find.text('Restore backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(storage.data, {'drill:straight-drives'});

    await tester.tap(find.text('Restore backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replace data'));
    await tester.pumpAndSettle();
    expect(storage.data, {'drill:ground-fielding'});
    expect(find.text('Backup restored.'), findsOneWidget);
  });
}

class _Storage implements ProgressStorage {
  Set<String> data = {'drill:straight-drives'};

  @override
  Future<Set<String>> read() async => {...data};

  @override
  Future<void> write(Set<String> selections) async => data = {...selections};
}
