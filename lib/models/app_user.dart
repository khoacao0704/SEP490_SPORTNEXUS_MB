import 'user_role.dart';

class AppUser {
  final String id;

  /// Tên đăng nhập (BE chỉ cho đăng nhập bằng username, không đổi được).
  final String username;
  final String fullName;
  final String email;
  final String phone;
  final UserRole role;
  final int fairPlayScore;

  /// Ảnh đại diện; `null` khi chưa có ảnh (BE trả null hoặc chuỗi rỗng đều coi là chưa có).
  final String? avatarUrl;
  final bool isPhoneVerified;

  /// `false`: tài khoản tạo bằng Google / Facebook, chưa đặt mật khẩu (đổi mật khẩu → đặt mật khẩu).
  final bool hasPassword;
  final DateTime? createdAt;

  /// Giới thiệu bản thân (tối đa 500 ký tự).
  final String bio;

  /// Số trận đã chơi (BE tính theo số lần check-in).
  final int matchesPlayed;

  /// `false`: tài khoản bị Admin khóa (BE `isActive`). Owner bị khóa: cơ sở ngừng nhận đặt mới,
  /// không tạo cơ sở / giải mới, không rút tiền (như Web).
  final bool isActive;

  const AppUser({
    required this.id,
    this.username = '',
    required this.fullName,
    required this.email,
    required this.phone,
    required this.role,
    this.fairPlayScore = 100,
    this.avatarUrl,
    this.isPhoneVerified = false,
    this.hasPassword = true,
    this.createdAt,
    this.bio = '',
    this.matchesPlayed = 0,
    this.isActive = true,
  });

  /// Tài khoản tạo bằng Google / Facebook chưa có SĐT (BE: login trả null, /auth/me trả "") → phải thêm SĐT.
  bool get needsPhone => phone.trim().isEmpty;

  /// Chữ cái đầu của tên, hiện thay ảnh đại diện khi chưa có ảnh.
  String get initial {
    final name = fullName.trim().isNotEmpty ? fullName.trim() : username.trim();
    return name.isEmpty ? '?' : name.split(RegExp(r'\s+')).last[0].toUpperCase();
  }

  /// Đuôi email giả BE tạo cho tài khoản Facebook không có email (facebook_{id}@social.sportnexus.local).
  static const String _placeholderEmailDomain = '@social.sportnexus.local';

  /// Email thật của người dùng; email giả do BE tạo coi như chưa có email (không hiện, không mời xác thực).
  static String realEmail(Object? value) {
    final email = (value as String?)?.trim() ?? '';
    return email.toLowerCase().endsWith(_placeholderEmailDomain) ? '' : email;
  }

  static String? _avatar(Object? value) {
    final url = (value as String?)?.trim();
    return url == null || url.isEmpty ? null : url;
  }

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] as String,
      username: json['username'] as String? ?? '',
      fullName: json['fullName'] as String,
      email: realEmail(json['email']),
      phone: json['phone'] as String,
      role: UserRole.fromApi(json['role'] as String?),
      fairPlayScore: (json['fairPlayScore'] as num?)?.toInt() ?? 100,
      avatarUrl: _avatar(json['avatarUrl']),
      isPhoneVerified: json['isPhoneVerified'] as bool? ?? false,
      hasPassword: json['hasPassword'] as bool? ?? true,
      createdAt: json['createdAt'] == null ? null : DateTime.tryParse(json['createdAt'] as String)?.toLocal(),
      bio: json['bio'] as String? ?? '',
      matchesPlayed: (json['matchesPlayed'] as num?)?.toInt() ?? 0,
      isActive: json['isActive'] as bool? ?? true,
    );
  }

  /// Từ GET /api/auth/me của BE: role nằm ở "roleName", Fair Play là số thập phân, giờ có múi giờ (UTC).
  factory AppUser.fromProfileJson(Map<String, dynamic> json) {
    final createdAt = json['createdAt'] as String?;
    return AppUser(
      id: json['id'] as String,
      username: json['username'] as String? ?? '',
      fullName: json['fullName'] as String? ?? '',
      email: realEmail(json['email']),
      phone: json['phone'] as String? ?? '',
      role: UserRole.fromApi(json['roleName'] as String?),
      fairPlayScore: (json['fairPlayScore'] as num?)?.round() ?? 100,
      avatarUrl: _avatar(json['avatarUrl']),
      isPhoneVerified: json['isPhoneVerified'] as bool? ?? false,
      hasPassword: json['hasPassword'] as bool? ?? true,
      createdAt: createdAt == null ? null : DateTime.tryParse(createdAt)?.toLocal(),
      bio: json['bio'] as String? ?? '',
      matchesPlayed: (json['matchesPlayed'] as num?)?.toInt() ?? 0,
      isActive: json['isActive'] as bool? ?? true,
    );
  }

  AppUser copyWith({
    String? fullName,
    String? username,
    String? bio,
    String? phone,
    String? avatarUrl,
    bool clearAvatar = false,
    bool? hasPassword,
  }) => AppUser(
        id: id,
        username: username ?? this.username,
        fullName: fullName ?? this.fullName,
        email: email,
        phone: phone ?? this.phone,
        role: role,
        fairPlayScore: fairPlayScore,
        avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
        isPhoneVerified: isPhoneVerified,
        hasPassword: hasPassword ?? this.hasPassword,
        createdAt: createdAt,
        bio: bio ?? this.bio,
        matchesPlayed: matchesPlayed,
        isActive: isActive,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'fullName': fullName,
        'email': email,
        'phone': phone,
        'role': role.apiValue,
        'fairPlayScore': fairPlayScore,
        'avatarUrl': avatarUrl,
        'isPhoneVerified': isPhoneVerified,
        'hasPassword': hasPassword,
        'createdAt': createdAt?.toUtc().toIso8601String(),
        'bio': bio,
        'matchesPlayed': matchesPlayed,
        'isActive': isActive,
      };
}
