import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../services/profile_photo.dart';
import '../services/progress_storage.dart';
import 'local_records.dart';
import 'record_editor.dart';
import 'save_progress.dart';

const tournamentFields = [
  (key: 'name', label: 'Tournament name', number: false),
  (key: 'format', label: 'Format', number: false),
  (key: 'teams', label: 'Teams', number: false),
  (key: 'schedule', label: 'Schedule or venue', number: false),
];

const groundFields = [
  (key: 'name', label: 'Ground name', number: false),
  (key: 'area', label: 'Address or area', number: false),
  (key: 'pitch', label: 'Pitch type', number: false),
  (key: 'facilities', label: 'Facilities', number: false),
  (key: 'coordinates', label: 'Latitude, longitude (optional)', number: false),
  (
    key: 'booking_url',
    label: 'Venue booking link (HTTPS, optional)',
    number: false,
  ),
];

const performanceFields = [
  (key: 'opponent', label: 'Opponent', number: false),
  (key: 'runs', label: 'Runs scored', number: true),
  (key: 'balls', label: 'Balls faced', number: true),
  (key: 'wickets', label: 'Wickets', number: true),
  (key: 'conceded', label: 'Runs conceded', number: true),
];

class PersonalStats extends StatelessWidget {
  const PersonalStats({super.key, required this.progress});

  final ProgressController progress;

  @override
  Widget build(BuildContext context) {
    return LocalRecords(
      progress: progress,
      document: 'performances',
      recordName: 'performance',
      fields: performanceFields,
      validate: (entry) {
        if (int.parse(entry['wickets']!) > 10) {
          return 'Enter between 0 and 10 wickets.';
        }

        return null;
      },
      summary: (records) {
        final runs = records.fold(
          0,
          (sum, entry) => sum + int.parse(entry['runs']!),
        );
        final wickets = records.fold(
          0,
          (sum, entry) => sum + int.parse(entry['wickets']!),
        );
        final balls = records.fold(
          0,
          (sum, entry) => sum + int.parse(entry['balls']!),
        );
        final rate = balls == 0 ? '—' : (runs * 100 / balls).toStringAsFixed(1);
        String count(int value, String unit, String plural) =>
            '$value ${value == 1 ? unit : plural}';
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '${count(records.length, 'match', 'matches')} · ${count(runs, 'run', 'runs')} · '
            '${count(wickets, 'wicket', 'wickets')} · Strike rate $rate',
          ),
        );
      },
    );
  }
}

const _profileFields = [
  (key: 'name', label: 'Name', number: false),
  (key: 'role', label: 'Role', number: false),
  (key: 'team', label: 'Team', number: false),
  (key: 'batting', label: 'Batting style', number: false),
  (key: 'bowling', label: 'Bowling style', number: false),
  (key: 'city', label: 'City (optional)', number: false),
  (key: 'bio', label: 'Short bio (optional)', number: false),
];

class LocalProfile extends StatefulWidget {
  const LocalProfile({super.key, required this.progress});

  final ProgressController progress;

  @override
  State<LocalProfile> createState() => _LocalProfileState();
}

class _LocalProfileState extends State<LocalProfile> {
  ProgressController get progress => widget.progress;
  bool _choosingPhoto = false;

  Future<void> _choosePhoto() async {
    setState(() => _choosingPhoto = true);
    try {
      final avatar = await chooseProfileAvatar();
      if (avatar == null || !mounted) return;
      await saveProgress(
        context,
        () => progress.saveDocuments({'profilePhoto': avatar}),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is FormatException
                ? error.message
                : 'Could not open that image. Try a JPG or PNG.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _choosingPhoto = false);
    }
  }

  Map<String, String> _profile() {
    final data = progress.document('profile') as Map?;
    return data == null ? const {} : Map<String, String>.from(data);
  }

  Future<void> _edit(BuildContext context) async {
    final result = await editFields(
      context,
      title: 'Edit player profile',
      fields: _profileFields,
      initial: _profile(),
      optional: const {'city', 'bio'},
    );
    if (result == null || !context.mounted) return;
    await saveProgress(
      context,
      () => progress.saveDocuments({'profile': result}),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: progress,
      builder: (context, child) {
        final profile = _profile();
        final photo = progress.document('profilePhoto') as String?;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipOval(
              child: SizedBox.square(
                dimension: 84,
                child: photo == null
                    ? const CircleAvatar(
                        child: Icon(Icons.person_outline, size: 34),
                      )
                    : Image.memory(
                        base64Decode(photo),
                        fit: BoxFit.cover,
                        semanticLabel: 'Profile photo',
                        errorBuilder: (_, _, _) => const CircleAvatar(
                          child: Icon(Icons.person_outline),
                        ),
                      ),
              ),
            ),
            if (canChooseProfilePhoto || photo != null)
              Wrap(
                spacing: 8,
                children: [
                  if (canChooseProfilePhoto)
                    TextButton(
                      onPressed: progress.ready && !_choosingPhoto
                          ? _choosePhoto
                          : null,
                      child: Text(
                        photo == null ? 'Add profile photo' : 'Change photo',
                      ),
                    ),
                  if (photo != null)
                    TextButton(
                      onPressed: progress.ready && !_choosingPhoto
                          ? () => saveProgress(
                              context,
                              () => progress.saveDocuments({
                                'profilePhoto': null,
                              }),
                            )
                          : null,
                      child: const Text('Remove photo'),
                    ),
                ],
              ),
            if (profile.isEmpty)
              const Text(
                'Create a profile to record your team and playing style.',
              )
            else ...[
              Text(
                profile['name']!,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text('${profile['role']} · ${profile['team']}'),
              Text('${profile['batting']} · ${profile['bowling']}'),
              if (profile['city'] case final String city when city.isNotEmpty)
                Text(city),
              if (profile['bio'] case final String bio when bio.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(bio),
                ),
            ],
            TextButton(
              onPressed: progress.ready ? () => _edit(context) : null,
              child: const Text('Edit profile'),
            ),
          ],
        );
      },
    );
  }
}
