/// The stretches of the day the bolus factors are suggested for.
///
/// Fixed rather than taken from the user's own schedule: a flat schedule has no
/// stretches at all, and the question worth asking is the classic one, whether
/// breakfast, lunch, dinner and the night need different factors. Each stretch
/// holds one main meal, so a month of data gives each its own few dozen windows.
enum DayBlock {
  night(0, 6),
  morning(6, 11),
  midday(11, 17),
  evening(17, 24);

  const DayBlock(this.startHour, this.endHour);

  /// First hour of the stretch, inclusive.
  final int startHour;

  /// Hour the stretch ends at, exclusive.
  final int endHour;

  List<int> get hours => [
    for (var hour = startHour; hour < endHour; hour++) hour,
  ];

  bool contains(DateTime moment) =>
      moment.hour >= startHour && moment.hour < endHour;

  String get labelKey => 'profile.tuning.period.$name';
}
