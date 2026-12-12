String formatTeacherDate(DateTime date, {bool includeYear = true}) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return includeYear ? '$day/$month/${date.year}' : '$day/$month';
}
