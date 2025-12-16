class Profile {
  final int id;
  final String baseCurrency; // CAD
  final String? name;

  const Profile({
    this.id = 1,
    required this.baseCurrency,
    this.name,
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'base_currency': baseCurrency,
    'name': name,
  };

  static Profile fromMap(Map<String, Object?> m) => Profile(
    id: m['id'] as int,
    baseCurrency: m['base_currency'] as String,
    name: m['name'] as String?,
  );
}
