import '../auth/app_user.dart';

/// A staff account. [active] is false when the administrator has
/// deactivated the account - a deactivated staff member cannot sign in.
class StaffRequest {
  final String uid;
  final String name;
  final String email;
  final DateTime requestedAt;
  final bool active;

  const StaffRequest({
    required this.uid,
    required this.name,
    required this.email,
    required this.requestedAt,
    this.active = true,
  });

  StaffRequest copyWith({bool? active}) => StaffRequest(
    uid: uid,
    name: name,
    email: email,
    requestedAt: requestedAt,
    active: active ?? this.active,
  );

  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'name': name,
      'email': email,
      'requestedAt': requestedAt.toIso8601String(),
      'active': active,
    };
  }

  factory StaffRequest.fromJson(Map<String, dynamic> json) {
    return StaffRequest(
      uid: json['uid'] as String? ?? '',
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      requestedAt:
          DateTime.tryParse(json['requestedAt'] as String? ?? '') ??
          DateTime.now(),
      active: json['active'] as bool? ?? true,
    );
  }

  factory StaffRequest.fromUser(AppUser user, DateTime requestedAt) {
    return StaffRequest(
      uid: user.uid,
      name: user.name,
      email: user.email,
      requestedAt: requestedAt,
    );
  }
}
