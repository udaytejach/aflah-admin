import 'package:flutter/material.dart';

/// Account types. Stored as [name] in `users/{uid}.role`.
enum UserRole {
  customer('Customer', Color(0xFF2563EB)),
  business('Business owner', Color(0xFFB8862F)),
  admin('Admin', Color(0xFF7A1F24));

  const UserRole(this.label, this.color);
  final String label;
  final Color color;

  static UserRole parse(Object? v) => UserRole.values.firstWhere(
    (r) => r.name == v,
    orElse: () => UserRole.customer,
  );
}

/// A row of the `users` collection, keyed by Firebase Auth uid.
class AppUser {
  const AppUser({
    required this.uid,
    required this.role,
    required this.name,
    required this.email,
    this.phone = '',
    this.businessName = '',
    this.active = true,
    this.createdAt,
  });

  final String uid;
  final UserRole role;
  final String name;
  final String email;
  final String phone;
  final String businessName;
  final bool active;
  final DateTime? createdAt;

  AppUser copyWith({bool? active}) => AppUser(
    uid: uid,
    role: role,
    name: name,
    email: email,
    phone: phone,
    businessName: businessName,
    active: active ?? this.active,
    createdAt: createdAt,
  );
}

/// What the admin enters to create a business owner.
class NewBusinessOwner {
  const NewBusinessOwner({
    required this.businessName,
    required this.name,
    required this.email,
    required this.phone,
    required this.password,
  });

  final String businessName;
  final String name;
  final String email;
  final String phone;
  final String password;
}
