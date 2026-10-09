enum CategoryType { income, expense }

final class Category {
  const Category({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.type,
  });

  final String id;
  final String ownerId;
  final String name;
  final CategoryType type;
}
