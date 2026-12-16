import 'package:flutter/foundation.dart';

import '../../core/l10n/l10n.dart';

enum UserRole {
  lifeguard(Bilingual('Lifeguard', 'منقذ')),
  poolOwner(Bilingual('Pool Owner', 'مالك حمام سباحة')),
  parent(Bilingual('Parent', 'ولي أمر')),
  swimmer(Bilingual('Swimmer', 'سبّاح'));

  const UserRole(this.label);

  final Bilingual label;
}

/// What the user tells the app about themself: Firestore `users/{uid}`, with a
/// copy on the phone.
@immutable
class UserProfile {
  const UserProfile({
    this.name = '',
    this.age,
    this.role,
    this.email = '',
    this.emergencyPhone = '',
  });

  static const int minAge = 5;
  static const int maxAge = 100;

  final String name;
  final int? age;
  final UserRole? role;
  final String email;
  final String emergencyPhone;

  /// The setup step has been done.
  bool get isComplete => name.trim().isNotEmpty && age != null && role != null;

  /// Up to two letters for the avatar, or empty.
  String get initials {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words
        .take(2)
        .map((w) => String.fromCharCode(w.runes.first).toUpperCase())
        .join(' ');
  }

  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  UserProfile copyWith({
    String? name,
    int? age,
    UserRole? role,
    String? email,
    String? emergencyPhone,
  }) => UserProfile(
    name: name ?? this.name,
    age: age ?? this.age,
    role: role ?? this.role,
    email: email ?? this.email,
    emergencyPhone: emergencyPhone ?? this.emergencyPhone,
  );

  Map<String, Object?> toJson() => {
    'name': name.trim(),
    'age': age,
    'role': role?.name,
    'email': email,
    'emergencyPhone': emergencyPhone.trim(),
  };

  /// Tolerant: a document edited by hand in the console must not break the app.
  factory UserProfile.fromJson(Map<String, Object?> json) => UserProfile(
    name: json['name'] is String ? json['name']! as String : '',
    age: json['age'] is num ? (json['age']! as num).toInt() : null,
    role: UserRole.values.asNameMap()[json['role']],
    email: json['email'] is String ? json['email']! as String : '',
    emergencyPhone: json['emergencyPhone'] is String
        ? json['emergencyPhone']! as String
        : '',
  );

  @override
  bool operator ==(Object other) =>
      other is UserProfile &&
      other.name == name &&
      other.age == age &&
      other.role == role &&
      other.email == email &&
      other.emergencyPhone == emergencyPhone;

  @override
  int get hashCode => Object.hash(name, age, role, email, emergencyPhone);
}
