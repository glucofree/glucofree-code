/// One scheduled delivery: when it arrives and how many units. Compared by
/// value, so a delivery read back from the store still matches the one the
/// editor shows.
class Delivery {
  const Delivery({required this.atEpochMs, required this.quantity});

  final int atEpochMs;
  final int quantity;

  DateTime get date => DateTime.fromMillisecondsSinceEpoch(atEpochMs);

  factory Delivery.fromJson(Map<String, dynamic> json) =>
      Delivery(atEpochMs: json['at'] as int, quantity: json['quantity'] as int);

  Map<String, dynamic> toJson() => {'at': atEpochMs, 'quantity': quantity};

  @override
  bool operator ==(Object other) =>
      other is Delivery &&
      other.atEpochMs == atEpochMs &&
      other.quantity == quantity;

  @override
  int get hashCode => Object.hash(atEpochMs, quantity);
}
