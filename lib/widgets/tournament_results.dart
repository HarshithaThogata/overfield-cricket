import 'package:material_ui/material_ui.dart';

import '../services/community_api.dart';

class TournamentResults extends StatelessWidget {
  const TournamentResults({super.key, required this.teams});

  final List<CommunityRecord> teams;

  @override
  Widget build(BuildContext context) {
    if (teams.isEmpty) {
      return const Card(
        child: ListTile(
          title: Text('Tournament results'),
          subtitle: Text(
            'Results appear after a scorer records an official outcome.',
          ),
        ),
      );
    }
    return Card(
      child: ExpansionTile(
        title: const Text('Tournament results'),
        subtitle: const Text('Team records from final scoreboards'),
        children: [
          for (final team in teams)
            ListTile(
              title: Text(team['team'] as String),
              subtitle: Text(
                "${team['matches']} total • "
                "${team['wins']} won • "
                "${team['losses']} lost • "
                "${team['ties']} tied • "
                "${team['no_results']} no result",
              ),
            ),
        ],
      ),
    );
  }
}
