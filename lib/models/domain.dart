enum AppRole { supervisor, teacher, student }

class Membership {
  Membership({
    required this.id,
    required this.mosqueId,
    required this.mosqueName,
    required this.profileId,
    required this.role,
  });

  final String id;
  final String mosqueId;
  final String mosqueName;
  final String profileId;
  final AppRole role;

  factory Membership.fromMap(Map<String, dynamic> map) {
    final mosque = (map['mosques'] as Map?)?.cast<String, dynamic>() ?? {};
    return Membership(
      id: map['id'].toString(),
      mosqueId: map['mosque_id'].toString(),
      mosqueName: mosque['name']?.toString() ?? 'المسجد',
      profileId: map['profile_id'].toString(),
      role: AppRole.values.firstWhere(
        (r) => r.name == map['role'],
        orElse: () => AppRole.student,
      ),
    );
  }
}

class JoinRequestItem {
  JoinRequestItem({
    required this.id,
    required this.fullName,
    required this.username,
    required this.role,
    required this.applicationData,
  });

  final String id;
  final String fullName;
  final String username;
  final String role;
  final Map<String, dynamic> applicationData;

  factory JoinRequestItem.fromMap(Map<String, dynamic> map) {
    final profile = (map['profiles'] as Map?)?.cast<String, dynamic>() ?? {};
    return JoinRequestItem(
      id: map['id'].toString(),
      fullName: profile['full_name']?.toString() ?? '',
      username: profile['username']?.toString() ?? '',
      role: map['requested_role'].toString(),
      applicationData:
          (map['application_data'] as Map?)?.cast<String, dynamic>() ?? {},
    );
  }
}
