const hasCoachModel = false;

Future<String> coachAvailability() async => 'unavailable';

Future<String> askCoach(
  String prompt, {
  required void Function(double) onDownload,
}) async => throw UnsupportedError('On-device AI is unavailable.');
