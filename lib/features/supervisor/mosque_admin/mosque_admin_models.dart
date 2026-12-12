class MosqueTerm {
  const MosqueTerm({
    required this.id,
    required this.name,
    required this.isActive,
    this.startDate,
    this.endDate,
  });

  final String id;
  final String name;
  final bool isActive;

  final DateTime? startDate;
  final DateTime? endDate;
}

class MosqueCircle {
  const MosqueCircle({
    required this.id,
    required this.termId,
    required this.name,
    required this.isActive,
    this.logoUrl,
  });

  final String id;
  final String termId;
  final String name;
  final bool isActive;
  final String? logoUrl;
}

class MosqueMember {
  const MosqueMember({
    required this.id,
    required this.fullName,
    required this.username,
  });

  final String id;
  final String fullName;
  final String username;
}

class CircleMembers {
  const CircleMembers({
    required this.teachers,
    required this.students,
  });

  final List<MosqueMember> teachers;
  final List<MosqueMember> students;
}
