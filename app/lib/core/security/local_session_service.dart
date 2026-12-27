import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../constants/enums.dart';

/// Non-secret cached metadata for offline shared-phone user switching (`N6, N7`).
class CachedUserProfile {
  const CachedUserProfile({
    required this.userId,
    required this.fullName,
    required this.role,
    required this.schoolIds,
    required this.assignedClassIds,
  });

  final String userId;
  final String fullName;
  final AppRole role;
  final List<String> schoolIds;
  final List<String> assignedClassIds;

  Map<String, dynamic> toJson() => {
        'user_id': userId,
        'full_name': fullName,
        'app_role': role.wireValue,
        'school_ids': schoolIds,
        'assigned_class_ids': assignedClassIds,
      };

  static CachedUserProfile fromJson(Map<String, dynamic> m) => CachedUserProfile(
        userId: m['user_id'] as String,
        fullName: m['full_name'] as String,
        role: AppRole.fromWire(m['app_role'] as String?),
        schoolIds: (m['school_ids'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        assignedClassIds:
            (m['assigned_class_ids'] as List<dynamic>? ?? const [])
                .map((e) => e.toString())
                .toList(),
      );

  /// Deterministic local test profiles matching `supabase/seed.sql` UUIDs. Only
  /// here, the Super Admin also has a second sample school, so that the school
  /// picker can be tried on a phone.
  static List<CachedUserProfile> seedProfiles() => const [
        CachedUserProfile(
          userId: '11111111-1111-4111-8111-111111111111',
          fullName: 'Super Admin (Test)',
          role: AppRole.superAdmin,
          schoolIds: [
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
          ],
          assignedClassIds: [],
        ),
        CachedUserProfile(
          userId: '11111111-1111-4111-8111-111111111112',
          fullName: 'Headmaster (Test)',
          role: AppRole.schoolAdmin,
          schoolIds: ['aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'],
          assignedClassIds: [],
        ),
        CachedUserProfile(
          userId: '11111111-1111-4111-8111-111111111113',
          fullName: 'Class 3 Teacher (Test)',
          role: AppRole.teacher,
          schoolIds: ['aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'],
          assignedClassIds: ['c0000003-0000-4000-8000-000000000003'],
        ),
      ];
}

class LocalSessionService {
  LocalSessionService({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const String _profilesKey = 'cached_user_profiles_v1';

  Future<List<CachedUserProfile>> loadProfiles() async {
    final raw = await _storage.read(key: _profilesKey);
    if (raw == null || raw.trim().isEmpty) {
      return CachedUserProfile.seedProfiles();
    }
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => CachedUserProfile.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return CachedUserProfile.seedProfiles();
    }
  }

  Future<void> saveProfiles(List<CachedUserProfile> profiles) async {
    final encoded = jsonEncode(profiles.map((p) => p.toJson()).toList());
    await _storage.write(key: _profilesKey, value: encoded);
  }
}
