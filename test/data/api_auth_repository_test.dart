import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test1/core/strings/api_strings.dart';
import 'package:test1/core/strings/auth_strings.dart';
import 'package:test1/core/strings/profile_strings.dart';
import 'package:test1/core/utils/jwt_utils.dart';
import 'package:test1/data/api/api_auth_repository.dart';
import 'package:test1/data/api/api_client.dart';
import 'package:test1/data/api/token_store.dart';
import 'package:test1/data/push/push_service.dart';
import 'package:test1/data/repositories/auth_repository.dart';
import 'package:test1/data/repositories/phone_verifier.dart';
import 'package:test1/data/session_store.dart';
import 'package:test1/models/app_user.dart';
import 'package:test1/models/user_role.dart';

import '../helpers/fake_push_platform.dart';

/// Giả lập server: trả JSON theo "METHOD path", ghi lại request đã gửi. Không gọi mạng.
class _FakeServer implements HttpClientAdapter {
  final Map<String, (int, Object?)> routes = {};

  /// Phản hồi lần lượt cho cùng một route (hết hàng đợi thì dùng [routes]).
  final Map<String, List<(int, Object?)>> queued = {};
  final List<RequestOptions> requests = [];
  DioExceptionType? failWith;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    await requestStream?.drain<void>(); // đọc hết body (đóng file khi upload)
    if (failWith != null) throw DioException(requestOptions: options, type: failWith!);
    final key = '${options.method} ${options.path}';
    final queue = queued[key];
    final route = queue != null && queue.isNotEmpty ? queue.removeAt(0) : routes[key];
    if (route == null) return ResponseBody.fromString('', 404);
    final (status, body) = route;
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Firebase giả: mã đúng luôn là [code], token = `firebase-{SĐT}`.
class _FakePhoneVerifier implements PhoneVerifier {
  static const String code = '123456';

  final List<String> sent = [];
  String? _verified;
  AuthException? sendError;

  @override
  Future<void> sendCode(String phone) async {
    if (sendError != null) throw sendError!;
    sent.add(phone);
  }

  @override
  Future<String> verifyCode(String phone, String smsCode) async {
    if (_verified == phone) return 'firebase-$phone';
    if (!sent.contains(phone)) throw const AuthException(AuthStrings.otpExpired);
    if (smsCode != code) throw const AuthException(AuthStrings.wrongOtp);
    _verified = phone;
    return 'firebase-$phone';
  }

  @override
  bool isVerified(String phone) => _verified == phone;

  @override
  Stream<String> get verifiedPhones => const Stream.empty();

  @override
  void clear() => _verified = null;
}

/// JWT giả (chỉ payload có ý nghĩa với app).
String _jwt({required DateTime expiresAt}) {
  String part(Map<String, dynamic> m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'exp': expiresAt.millisecondsSinceEpoch ~/ 1000})}.signature';
}

void main() {
  const userId = '605f68be-505e-4179-b198-95f8c2e66fb8';
  const ownerId = '1a5c617e-0ddb-44a0-ac39-2d5b3c5aaa21';
  late _FakeServer server;
  late MemoryTokenStore tokens;
  late ApiClient api;
  late ApiAuthRepository repo;
  late _FakePhoneVerifier phone;
  late int unauthorizedCalls;
  final validToken = _jwt(expiresAt: DateTime.now().add(const Duration(days: 7)));

  Map<String, dynamic> account(String id, String username, String role) => {
    'id': id,
    'username': username,
    'fullName': role == 'Owner' ? 'Test Owner' : 'Test User',
    'phone': '0123456789',
    'email': '$username@example.com',
    'avatarUrl': null,
    'fairPlayScore': 100.00,
    'isActive': true,
    'roleId': '11111111-1111-1111-1111-111111111111',
    'roleName': role,
    'walletBalance': 0.00,
    'isPhoneVerified': false,
    'createdAt': '2026-10-06T17:43:31.770215+00:00',
    'modifiedAt': null,
  };

  void meReturns(Map<String, dynamic> profile) {
    server.routes['GET /api/auth/me'] = (200, {'statusCode': 200, 'message': 'OK', 'data': profile});
  }

  void loginReturns(String id, String role) {
    server.routes['POST /api/auth/login'] = (
      200,
      {
        'statusCode': 200,
        'message': 'Login successful',
        'data': {
          'token': validToken,
          'refreshToken': 'refresh-1',
          'expiresIn': 604800,
          'userId': id,
          'username': role == 'Owner' ? 'CourtOwner1' : 'User1',
          'fullName': 'Test',
          'role': role,
          'phone': '0123456789',
          'email': 'test@example.com',
          'isPhoneVerified': false,
        },
      },
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = _FakeServer();
    tokens = MemoryTokenStore();
    unauthorizedCalls = 0;
    final dio = Dio(BaseOptions(baseUrl: 'https://be.test', validateStatus: (_) => true))..httpClientAdapter = server;
    api = ApiClient(tokens: tokens, dio: dio, onUnauthorized: () => unauthorizedCalls++);
    phone = _FakePhoneVerifier();
    repo = ApiAuthRepository(api: api, tokens: tokens, phoneVerifier: phone);
  });

  group('đăng nhập', () {
    test('Người chơi: lưu cả 2 token, lấy hồ sơ qua /auth/me có gắn Bearer token, lưu phiên', () async {
      loginReturns(userId, 'Player');
      meReturns(account(userId, 'User1', 'Player'));

      final user = await repo.login(' User1 ', 'user1');

      expect(user.role, UserRole.player);
      expect(user.username, 'User1');
      expect(user.email, 'User1@example.com');
      expect(user.fairPlayScore, 100);
      expect(await tokens.read(), validToken);
      expect(await tokens.readRefreshToken(), 'refresh-1');
      expect(server.requests.last.path, '/api/auth/me');
      expect(server.requests.first.data, {'username': 'User1', 'password': 'user1'});
      expect(server.requests.first.headers['Authorization'], isNull);
      expect(server.requests.last.headers['Authorization'], 'Bearer $validToken');
      expect((await SessionStore.readUser())!.id, userId);
    });

    test('role "Owner" của BE là Chủ sân', () async {
      loginReturns(ownerId, 'Owner');
      meReturns(account(ownerId, 'CourtOwner1', 'Owner'));
      expect((await repo.login('CourtOwner1', 'x')).role, UserRole.courtOwner);
    });

    test('không lấy được hồ sơ vẫn vào app bằng thông tin từ kết quả đăng nhập', () async {
      loginReturns(ownerId, 'Owner');
      server.routes['GET /api/auth/me'] = (500, null);
      final user = await repo.login('CourtOwner1', 'x');
      expect(user.id, ownerId);
      expect(user.role, UserRole.courtOwner);
      expect(user.username, 'CourtOwner1');
      expect(user.phone, '0123456789');
      expect(user.email, 'test@example.com');
    });

    test('sai tài khoản: báo tiếng Việt, không coi là phiên hết hạn', () async {
      server.routes['POST /api/auth/login'] = (
        401,
        {'statusCode': 401, 'message': 'Invalid username or password', 'data': null},
      );
      await expectLater(
        repo.login('User1', 'sai'),
        throwsA(isA<AuthException>().having((e) => e.message, 'message', AuthStrings.wrongCredentials)),
      );
      expect(unauthorizedCalls, 0);
      expect(await tokens.read(), isNull);
    });

    test('mất mạng / server ngủ quá lâu', () async {
      server.failWith = DioExceptionType.connectionError;
      await expectLater(
        repo.login('User1', 'x'),
        throwsA(isA<AuthException>().having((e) => e.message, 'message', ApiStrings.noConnection)),
      );
      server.failWith = DioExceptionType.receiveTimeout;
      await expectLater(
        repo.login('User1', 'x'),
        throwsA(isA<AuthException>().having((e) => e.message, 'message', ApiStrings.timeout)),
      );
    });
  });

  group('đăng nhập Google / Facebook', () {
    Map<String, dynamic> session({bool hasPassword = true}) => {
      'statusCode': 200,
      'message': 'Đăng nhập thành công.',
      'data': {
        'token': validToken,
        'refreshToken': 'refresh-1',
        'userId': userId,
        'username': 'User1',
        'fullName': 'Test',
        'role': 'Player',
        'phone': null,
        'email': 'a@gmail.com',
        'isPhoneVerified': false,
        'isNewUser': !hasPassword,
        'needsPhone': true,
        'hasPassword': hasPassword,
        'needsConfirmation': false,
      },
    };
    const needsConfirmation = {
      'statusCode': 200,
      'message': 'Chưa có tài khoản liên kết. Vui lòng xác nhận để tạo tài khoản mới.',
      'data': {
        'needsConfirmation': true,
        'token': null,
        'fullName': 'Nguyễn Văn A',
        'email': 'a@gmail.com',
        'avatarUrl': 'https://lh3.googleusercontent.com/a.jpg',
        'hasPassword': false,
      },
    };
    Future<bool> neverAsked(SocialSignUpInfo _) async => fail('không được hỏi tạo tài khoản');

    test('email đã có tài khoản: vào thẳng, gửi token + role player', () async {
      server.routes['POST /api/auth/google'] = (200, session());
      meReturns(account(userId, 'User1', 'Player'));

      final user = await repo.exchangeSocialToken('/api/auth/google', 'id-token', rememberMe: true, confirmSignUp: neverAsked);

      expect(user!.id, userId);
      expect(server.requests.first.data, {'token': 'id-token', 'role': 'player'});
      expect(await tokens.read(), validToken);
    });

    test('email chưa có tài khoản: hỏi người dùng, đồng ý thì gọi lại kèm confirmCreate', () async {
      server.queued['POST /api/auth/google'] = [(200, needsConfirmation), (200, session(hasPassword: false))];
      meReturns({...account(userId, 'User1', 'Player'), 'phone': '', 'hasPassword': false});
      SocialSignUpInfo? asked;

      final user = await repo.exchangeSocialToken(
        '/api/auth/google',
        'id-token',
        rememberMe: true,
        confirmSignUp: (info) async {
          asked = info;
          return true;
        },
      );

      expect(asked!.fullName, 'Nguyễn Văn A');
      expect(asked!.email, 'a@gmail.com');
      expect(asked!.avatarUrl, 'https://lh3.googleusercontent.com/a.jpg');
      expect(server.requests[1].data, {'token': 'id-token', 'role': 'player', 'confirmCreate': true});
      expect(user!.hasPassword, isFalse);
      expect((await SessionStore.readUser())!.hasPassword, isFalse);
    });

    test('không đồng ý tạo tài khoản: không tạo, không lưu phiên', () async {
      server.routes['POST /api/auth/facebook'] = (200, needsConfirmation);
      final user = await repo.exchangeSocialToken(
        '/api/auth/facebook',
        'fb-token',
        rememberMe: true,
        confirmSignUp: (_) async => false,
      );
      expect(user, isNull);
      expect(server.requests, hasLength(1));
      expect(await tokens.read(), isNull);
    });

    test('409 email đã đăng ký nhưng chưa xác thực: hiện câu dễ hiểu thay cho câu có đường dẫn API', () async {
      server.routes['POST /api/auth/google'] = (
        409,
        {
          'statusCode': 409,
          'message': 'Email này đã được dùng ... (POST /api/auth/me/email/send-otp) ...',
          'data': null,
        },
      );
      await expectLater(
        repo.exchangeSocialToken('/api/auth/google', 'id-token', rememberMe: true, confirmSignUp: neverAsked),
        throwsA(isA<AuthException>().having((e) => e.message, 'message', AuthStrings.socialEmailUnverified)),
      );
    });

    test('BE không trả token: báo lỗi thay vì vào app', () async {
      server.routes['POST /api/auth/google'] = (200, {'statusCode': 200, 'message': 'OK', 'data': {'token': null}});
      await expectLater(
        repo.exchangeSocialToken('/api/auth/google', 'id-token', rememberMe: true, confirmSignUp: neverAsked),
        throwsA(isA<AuthException>().having((e) => e.message, 'message', AuthStrings.socialLoginFailed)),
      );
      expect(await tokens.read(), isNull);
    });
  });

  group('đăng ký', () {
    const request = RegisterRequest(
      username: 'nguyenvana',
      fullName: 'Nguyễn Văn A',
      email: 'a@gmail.com',
      phone: '0912345678',
      password: 'Matkhau123',
      role: UserRole.courtOwner,
    );

    Map<String, dynamic> ok(Object? data) => {'statusCode': 200, 'message': 'OK', 'data': data};
    Matcher authError(String message) => throwsA(isA<AuthException>().having((e) => e.message, 'message', message));
    Map<String, dynamic> fail400(String message) => {'statusCode': 400, 'message': message, 'data': null};

    // Mặc định: thông tin hợp lệ — gửi không kèm token thì BE chỉ đòi xác thực SĐT (bước kiểm tra trùng qua).
    setUp(() {
      server.routes['POST /api/auth/register'] = (400, fail400('Vui lòng xác thực số điện thoại trước khi đăng ký.'));
    });

    /// Kết quả của lần gửi đăng ký kế tiếp (lần có firebaseIdToken).
    void nextRegister(int status, Object? body) => (server.queued['POST /api/auth/register'] ??= []).add((status, body));

    test('bước 1: kiểm tra trùng trên BE (không kèm token, chưa tạo tài khoản), hợp lệ mới gửi SMS', () async {
      expect(repo.supportsOtp, isTrue);
      expect(await repo.register(request), isNull);
      expect(server.requests.single.path, '/api/auth/register');
      expect(server.requests.single.data, isNot(contains('firebaseIdToken')));
      expect(phone.sent, ['0912345678']);
    });

    test('email / tên đăng nhập / SĐT đã dùng: báo ngay, KHÔNG gửi SMS, không sang màn OTP', () async {
      server.routes['POST /api/auth/register'] = (400, fail400('Email đã được sử dụng.'));
      await expectLater(repo.register(request), authError('Email đã được sử dụng.'));
      expect(phone.sent, isEmpty);
    });

    test('Firebase không gửi được SMS: báo lỗi, không đi tiếp', () async {
      phone.sendError = const AuthException(AuthStrings.otpTooManyRequests);
      await expectLater(repo.register(request), authError(AuthStrings.otpTooManyRequests));
    });

    test('nhập đúng mã: gửi đăng ký kèm firebaseIdToken (không có otpCode), Chủ sân gửi role "owner"', () async {
      await repo.register(request);
      nextRegister(200, ok(null));
      await repo.verifyRegisterOtp('0912345678', _FakePhoneVerifier.code);
      expect(server.requests.last.path, '/api/auth/register');
      expect(server.requests.last.data, {
        'username': 'nguyenvana',
        'password': 'Matkhau123',
        'fullName': 'Nguyễn Văn A',
        'phone': '0912345678',
        'email': 'a@gmail.com',
        'role': 'owner',
        'firebaseIdToken': 'firebase-0912345678',
      });
      expect(phone.isVerified('0912345678'), isFalse); // đã dùng xong token
    });

    test('sai mã: báo lỗi, không gửi đăng ký', () async {
      await repo.register(request);
      await expectLater(repo.verifyRegisterOtp('0912345678', '000000'), authError(AuthStrings.wrongOtp));
      expect(server.requests, hasLength(1)); // chỉ có lần kiểm tra trùng
    });

    test('bị trùng lúc gửi đăng ký (người khác vừa lấy mất): hiện nguyên câu của BE, gửi lại được', () async {
      await repo.register(request);
      nextRegister(400, fail400('Tên đăng nhập đã tồn tại.'));
      await expectLater(
        repo.verifyRegisterOtp('0912345678', _FakePhoneVerifier.code),
        authError('Tên đăng nhập đã tồn tại.'),
      );

      nextRegister(200, ok(null));
      await repo.verifyRegisterOtp('0912345678', _FakePhoneVerifier.code);
    });

    test('lỗi validate kiểu ProblemDetails: lấy câu lỗi đầu tiên', () async {
      await repo.register(request);
      nextRegister(
        400,
        {
          'title': 'One or more validation errors occurred.',
          'status': 400,
          'errors': {
            'Password': ['The Password field is required.'],
          },
        },
      );
      await expectLater(
        repo.verifyRegisterOtp('0912345678', _FakePhoneVerifier.code),
        authError('The Password field is required.'),
      );
    });

    test('chưa gửi OTP cho SĐT đó thì không tạo tài khoản', () async {
      await expectLater(repo.verifyRegisterOtp('0912345678', '482913'), authError(AuthStrings.registerExpired));
      expect(server.requests, isEmpty);
    });

    test('trùng tên đăng nhập → sửa rồi đăng ký lại cùng SĐT: SĐT vừa xác thực thì không gửi SMS lại', () async {
      await repo.register(request);
      nextRegister(400, fail400('Tên đăng nhập đã tồn tại.'));
      await expectLater(
        repo.verifyRegisterOtp('0912345678', _FakePhoneVerifier.code),
        authError('Tên đăng nhập đã tồn tại.'),
      );

      const fixed = RegisterRequest(
        username: 'nguyenvana2',
        fullName: 'Nguyễn Văn A',
        email: 'a@gmail.com',
        phone: '+84912345678', // cùng số, khác cách viết
        password: 'Matkhau123',
      );
      await repo.register(fixed);
      expect(phone.sent, hasLength(1));
      expect(repo.isPhoneVerified('+84912345678'), isTrue); // màn OTP tự đi tiếp

      nextRegister(200, ok(null));
      await repo.verifyRegisterOtp('+84912345678', '');
      expect((server.requests.last.data as Map)['username'], 'nguyenvana2');
      expect((server.requests.last.data as Map)['firebaseIdToken'], 'firebase-0912345678');
    });

    test('đổi sang SĐT khác thì gửi mã mới', () async {
      await repo.register(request);
      await repo.register(const RegisterRequest(
        username: 'nguyenvana',
        fullName: 'Nguyễn Văn A',
        email: 'a@gmail.com',
        phone: '0987654321',
        password: 'Matkhau123',
      ));
      expect(phone.sent, ['0912345678', '0987654321']);
    });

    test('gửi lại OTP đăng ký qua Firebase', () async {
      expect(await repo.resendOtp('0912345678', OtpPurpose.register), isNull);
      expect(phone.sent, ['0912345678']);
      expect(server.requests, isEmpty);
    });
  });

  group('quên mật khẩu', () {
    setUp(() {
      server.routes['GET /api/auth/check-phone'] = (200, {'statusCode': 200, 'message': 'OK', 'data': {'exists': true}});
    });

    test('SĐT không có tài khoản: báo ngay, không gửi SMS', () async {
      server.routes['GET /api/auth/check-phone'] = (200, {'statusCode': 200, 'message': 'OK', 'data': {'exists': false}});
      await expectLater(
        repo.requestPasswordReset('0999000111'),
        throwsA(isA<AuthException>().having((e) => e.message, 'message', AuthStrings.phoneNotFound)),
      );
      expect(server.requests.single.queryParameters, {'phone': '0999000111'});
      expect(phone.sent, isEmpty);
    });

    test('kiểm tra SĐT rồi gửi SMS qua Firebase; đặt mật khẩu mới kèm firebaseIdToken', () async {
      server.routes['POST /api/auth/reset-password'] = (200, {'statusCode': 200, 'message': 'OK', 'data': null});

      expect(await repo.requestPasswordReset(' 0912345678 '), isNull);
      expect(server.requests.single.path, '/api/auth/check-phone');
      expect(server.requests.single.queryParameters, {'phone': '0912345678'});
      expect(phone.sent, ['0912345678']);

      final token = await repo.verifyResetOtp('0912345678', _FakePhoneVerifier.code);
      expect(server.requests, hasLength(1)); // chưa gọi BE ở bước nhập OTP

      await repo.resetPassword('0912345678', token, 'MatKhauMoi1');
      expect(server.requests.last.path, '/api/auth/reset-password');
      expect(server.requests.last.data, {
        'phone': '0912345678',
        'firebaseIdToken': 'firebase-0912345678',
        'newPassword': 'MatKhauMoi1',
        'confirmPassword': 'MatKhauMoi1',
      });
    });

    test('sai mã: báo lỗi ngay ở bước nhập OTP', () async {
      await repo.requestPasswordReset('0912345678');
      await expectLater(
        repo.verifyResetOtp('0912345678', '000000'),
        throwsA(isA<AuthException>().having((e) => e.message, 'message', AuthStrings.wrongOtp)),
      );
    });

    test('SĐT không có tài khoản: BE báo "Mã OTP không chính xác..." → hiện câu dễ hiểu', () async {
      server.routes['POST /api/auth/reset-password'] = (
        400,
        {'statusCode': 400, 'message': 'Mã OTP không chính xác hoặc đã hết hạn.', 'data': null},
      );
      await expectLater(
        repo.resetPassword('0912345678', 'firebase-0912345678', 'MatKhauMoi1'),
        throwsA(isA<AuthException>().having((e) => e.message, 'message', AuthStrings.resetFailed)),
      );
    });
  });

  group('thêm SĐT (tài khoản Google / Facebook)', () {
    setUp(() async {
      await tokens.write(validToken, refreshToken: 'refresh-1');
      await SessionStore.save(
        AppUser.fromProfileJson({...account(userId, 'User1', 'Player'), 'phone': '', 'hasPassword': false}),
        rememberMe: true,
      );
    });

    test('hồ sơ /auth/me trả phone rỗng → cần thêm SĐT', () async {
      expect((await SessionStore.readUser())!.needsPhone, isTrue);
      expect(AppUser.fromProfileJson(account(userId, 'User1', 'Player')).needsPhone, isFalse);
    });

    test('gửi SMS, nhập đúng mã → POST /auth/me/phone kèm firebaseIdToken, tải lại hồ sơ', () async {
      server.routes['POST /api/auth/me/phone'] = (200, {'statusCode': 200, 'message': 'OK', 'data': null});
      meReturns({...account(userId, 'User1', 'Player'), 'phone': '0912345678', 'isPhoneVerified': true});

      await repo.requestPhoneOtp('+84 912 345 678');
      expect(phone.sent, ['0912345678']);

      final user = await repo.addPhone('+84 912 345 678', _FakePhoneVerifier.code);

      expect(server.requests.first.path, '/api/auth/me/phone');
      expect(server.requests.first.data, {'phone': '0912345678', 'firebaseIdToken': 'firebase-0912345678'});
      expect(server.requests.first.headers['Authorization'], 'Bearer $validToken');
      expect(user.needsPhone, isFalse);
      expect((await SessionStore.readUser())!.phone, '0912345678');
    });

    test('SĐT đã thuộc tài khoản khác: hiện câu của BE, vẫn cần thêm SĐT', () async {
      server.routes['POST /api/auth/me/phone'] =
          (400, {'statusCode': 400, 'message': 'Số điện thoại này đã được sử dụng.', 'data': null});
      await repo.requestPhoneOtp('0912345678');
      await expectLater(
        repo.addPhone('0912345678', _FakePhoneVerifier.code),
        throwsA(isA<AuthException>().having((e) => e.message, 'message', 'Số điện thoại này đã được sử dụng.')),
      );
      expect((await SessionStore.readUser())!.needsPhone, isTrue);
    });
  });

  group('phiên đăng nhập', () {
    Future<void> loggedIn({required String token, bool rememberMe = true}) async {
      loginReturns(userId, 'Player');
      server.routes['POST /api/auth/login'] = (
        200,
        {
          'statusCode': 200,
          'message': 'Login successful',
          'data': {'token': token, 'refreshToken': 'refresh-1', 'userId': userId, 'fullName': 'Test User', 'role': 'Player'},
        },
      );
      meReturns(account(userId, 'User1', 'Player'));
      await repo.login('User1', 'user1', rememberMe: rememberMe);
    }

    test('mở lại app: còn hạn thì vào thẳng', () async {
      await loggedIn(token: validToken);
      expect((await repo.getCurrentUser())!.username, 'User1');
    });

    test('access token hết hạn: refresh được thì vào thẳng, lưu cặp token mới', () async {
      await loggedIn(token: _jwt(expiresAt: DateTime.now().subtract(const Duration(minutes: 1))));
      server.routes['POST /api/auth/refresh-token'] = (
        200,
        {
          'statusCode': 200,
          'message': 'OK',
          'data': {'token': validToken, 'refreshToken': 'refresh-2', 'userId': userId, 'role': 'Player'},
        },
      );
      expect((await repo.getCurrentUser())!.id, userId);
      expect(server.requests.last.data, {'refreshToken': 'refresh-1'});
      expect(await tokens.read(), validToken);
      expect(await tokens.readRefreshToken(), 'refresh-2');
    });

    test('token hết hạn mà refresh bị từ chối, hoặc không ghi nhớ: bắt đăng nhập lại và xóa phiên', () async {
      await loggedIn(token: _jwt(expiresAt: DateTime.now().subtract(const Duration(minutes: 1))));
      server.routes['POST /api/auth/refresh-token'] = (
        401,
        {'statusCode': 401, 'message': 'Refresh Token không hợp lệ hoặc đã hết hạn.', 'data': null},
      );
      expect(await repo.getCurrentUser(), isNull);
      expect(await tokens.read(), isNull);
      expect(await SessionStore.readUser(), isNull);

      await loggedIn(token: validToken, rememberMe: false);
      expect(await repo.getCurrentUser(), isNull);
    });

    test('request bị 401: refresh rồi gửi lại với token mới, không đăng xuất', () async {
      await tokens.write('old-token', refreshToken: 'refresh-1');
      server.queued['GET /api/v1/wallet'] = [
        (401, {'statusCode': 401, 'message': 'Bạn chưa đăng nhập...', 'data': null}),
        (200, {'statusCode': 200, 'message': 'OK', 'data': {'balance': 0}}),
      ];
      server.routes['POST /api/auth/refresh-token'] = (
        200,
        {'statusCode': 200, 'message': 'OK', 'data': {'token': 'new-token', 'refreshToken': 'refresh-2'}},
      );

      expect(await api.get('/api/v1/wallet'), {'balance': 0});
      expect(server.requests.last.headers['Authorization'], 'Bearer new-token');
      expect(await tokens.readRefreshToken(), 'refresh-2');
      expect(unauthorizedCalls, 0);
    });

    test('nhiều request cùng bị 401 chỉ refresh một lần', () async {
      await tokens.write('old-token', refreshToken: 'refresh-1');
      server.queued['GET /a'] = [(401, null), (200, {'statusCode': 200, 'message': 'OK', 'data': 1})];
      server.queued['GET /b'] = [(401, null), (200, {'statusCode': 200, 'message': 'OK', 'data': 2})];
      server.routes['POST /api/auth/refresh-token'] = (
        200,
        {'statusCode': 200, 'message': 'OK', 'data': {'token': 'new-token', 'refreshToken': 'refresh-2'}},
      );
      expect(await Future.wait([api.get('/a'), api.get('/b')]), [1, 2]);
      expect(server.requests.where((r) => r.path == '/api/auth/refresh-token'), hasLength(1));
    });

    test('request có token bị 401 mà không refresh được (bị khóa / hết hạn): báo phiên hết hạn', () async {
      await tokens.write(validToken, refreshToken: 'refresh-1');
      server.routes['POST /api/auth/refresh-token'] = (
        403,
        {'statusCode': 403, 'message': 'Tài khoản của bạn đã bị khóa hoặc ngừng hoạt động.', 'data': null},
      );
      server.routes['GET /api/v1/wallet'] = (
        401,
        {'statusCode': 401, 'message': 'Bạn chưa đăng nhập hoặc phiên làm việc đã hết hạn...', 'data': null},
      );
      await expectLater(api.get('/api/v1/wallet'), throwsA(isA<ApiException>()));
      expect(unauthorizedCalls, 1);
    });

    test('đăng xuất khi đã đăng ký thông báo đẩy: gửi deviceToken rồi huỷ token trên máy', () async {
      final platform = FakePushPlatform();
      final push = PushService(api: api, platform: platform);
      repo = ApiAuthRepository(api: api, tokens: tokens, phoneVerifier: phone, push: push);
      await loggedIn(token: validToken);
      server.routes['POST ${PushService.devicesPath}'] = (200, {'statusCode': 200, 'message': 'OK', 'data': null});
      server.routes['POST /api/auth/logout'] = (200, {'statusCode': 200, 'message': 'OK', 'data': null});
      await push.start();
      await push.register();

      await repo.logout();
      expect(server.requests.last.path, '/api/auth/logout');
      expect(server.requests.last.data, {'deviceToken': 'fcm-token-1'});
      expect(platform.deleteTokenCalls, 1);
      expect(push.registeredToken, isNull);
    });

    test('đăng xuất: báo BE thu hồi phiên (có Bearer token), xóa token và phiên', () async {
      await loggedIn(token: validToken);
      server.routes['POST /api/auth/logout'] = (200, {'statusCode': 200, 'message': 'OK', 'data': null});
      await repo.logout();
      expect(server.requests.last.path, '/api/auth/logout');
      expect(server.requests.last.headers['Authorization'], 'Bearer $validToken');
      expect(await tokens.read(), isNull);
      expect(await repo.getCurrentUser(), isNull);
    });

    test('đăng xuất khi token đã bị thu hồi / mất mạng: không refresh, không báo hết phiên, vẫn xóa phiên', () async {
      await loggedIn(token: validToken);
      server.routes['POST /api/auth/logout'] = (401, {'statusCode': 401, 'message': 'Hết hạn', 'data': null});
      server.requests.clear();
      await repo.logout();
      expect(server.requests.map((r) => r.path), ['/api/auth/logout']);
      expect(unauthorizedCalls, 0);
      expect(await tokens.read(), isNull);

      await loggedIn(token: validToken);
      server.failWith = DioExceptionType.connectionError;
      await repo.logout();
      expect(await tokens.read(), isNull);
    });

    test('phiên hết hạn / Admin bị chặn: chỉ xóa trên máy, không gọi BE', () async {
      await loggedIn(token: validToken);
      server.requests.clear();
      await repo.logout(revoke: false);
      expect(server.requests, isEmpty);
      expect(await tokens.read(), isNull);
    });
  });

  group('hồ sơ', () {
    setUp(() async {
      await tokens.write(validToken, refreshToken: 'refresh-1');
      await SessionStore.save(AppUser.fromProfileJson(account(userId, 'User1', 'Player')), rememberMe: true);
    });

    Map<String, dynamic> ok(Map<String, dynamic> profile) => {'statusCode': 200, 'message': 'OK', 'data': profile};
    Matcher authError(String message) => throwsA(isA<AuthException>().having((e) => e.message, 'message', message));

    test('tải hồ sơ: đọc ảnh, Fair Play thập phân, giờ UTC; lưu lại vào phiên', () async {
      meReturns({
        ...account(userId, 'User1', 'Player'),
        'fullName': 'Nguyễn Văn A',
        'avatarUrl': 'https://res.cloudinary.com/a.jpg',
        'fairPlayScore': 87.6,
      });
      final user = await repo.getProfile();
      expect(user.fullName, 'Nguyễn Văn A');
      expect(user.avatarUrl, 'https://res.cloudinary.com/a.jpg');
      expect(user.fairPlayScore, 88);
      expect(user.createdAt, DateTime.utc(2026, 10, 6, 17, 43, 31, 770, 215).toLocal());
      expect(user.initial, 'A');
      expect((await SessionStore.readUser())!.fullName, 'Nguyễn Văn A');
    });

    test('đổi họ tên: PUT /auth/me chỉ gửi fullName', () async {
      server.routes['PUT /api/auth/me'] = (200, ok({...account(userId, 'User1', 'Player'), 'fullName': 'Tên Mới'}));
      final user = await repo.updateFullName('  Tên Mới ');
      expect(server.requests.single.data, {'fullName': 'Tên Mới'});
      expect(user.fullName, 'Tên Mới');
      expect((await SessionStore.readUser())!.fullName, 'Tên Mới');
    });

    test('sửa hồ sơ: chỉ gửi phần đổi (bio), không gửi tên đăng nhập; đọc bio và số trận đã chơi', () async {
      meReturns({...account(userId, 'User1', 'Player'), 'bio': 'Cũ', 'matchesPlayed': 12});
      final before = await repo.getProfile();
      expect(before.bio, 'Cũ');
      expect(before.matchesPlayed, 12);

      server.routes['PUT /api/auth/me'] = (
        200,
        ok({...account(userId, 'User1', 'Player'), 'bio': 'Thích đánh đôi', 'matchesPlayed': 12}),
      );
      final user = await repo.updateProfile(fullName: 'Test User', bio: ' Thích đánh đôi ');
      expect(server.requests.last.data, {'bio': 'Thích đánh đôi'});
      expect(user.username, 'User1');
      expect((await SessionStore.readUser())!.bio, 'Thích đánh đôi');

      // Không đổi gì: không gọi BE.
      final count = server.requests.length;
      await repo.updateProfile(fullName: 'Test User', bio: 'Thích đánh đôi');
      expect(server.requests.length, count);
    });

    test('xóa ảnh: gửi avatarUrl rỗng; BE trả chuỗi rỗng thì coi là chưa có ảnh', () async {
      server.routes['PUT /api/auth/me'] = (200, ok({...account(userId, 'User1', 'Player'), 'avatarUrl': ''}));
      final user = await repo.removeAvatar();
      expect(server.requests.single.data, {'avatarUrl': ''});
      expect(user.avatarUrl, isNull);
    });

    test('tải ảnh đại diện: multipart trường "file"; ảnh quá 5MB chặn ngay trên máy', () async {
      final dir = await Directory.systemTemp.createTemp('avatar');
      addTearDown(() => dir.delete(recursive: true));
      final small = File('${dir.path}/a.jpg')..writeAsBytesSync(List.filled(1000, 1));
      server.routes['POST /api/auth/me/avatar'] =
          (200, ok({...account(userId, 'User1', 'Player'), 'avatarUrl': 'https://res.cloudinary.com/new.jpg'}));

      final user = await repo.uploadAvatar(small.path);
      final form = server.requests.single.data as FormData;
      expect(form.files.single.key, 'file');
      expect(user.avatarUrl, 'https://res.cloudinary.com/new.jpg');

      final big = File('${dir.path}/b.jpg')..writeAsBytesSync(List.filled(ApiAuthRepository.maxAvatarBytes + 1, 1));
      await expectLater(repo.uploadAvatar(big.path), authError(ProfileStrings.avatarTooLarge));
      expect(server.requests, hasLength(1));
    });

    test('đổi mật khẩu: gửi đủ 3 trường; thành công thì đăng xuất tại máy', () async {
      server.routes['POST /api/auth/change-password'] = (200, {'statusCode': 200, 'message': 'OK', 'data': null});
      await repo.changePassword(oldPassword: 'cu123456', newPassword: 'moi12345', confirmPassword: 'moi12345');
      expect(server.requests.single.data, {
        'oldPassword': 'cu123456',
        'newPassword': 'moi12345',
        'confirmPassword': 'moi12345',
      });
      expect(await tokens.read(), isNull);
      expect(await tokens.readRefreshToken(), isNull);
      expect(await SessionStore.readUser(), isNull);
    });

    test('đổi mật khẩu sai mật khẩu cũ: hiện câu của BE, vẫn giữ phiên', () async {
      server.routes['POST /api/auth/change-password'] =
          (400, {'statusCode': 400, 'message': 'Mật khẩu hiện tại không chính xác.', 'data': null});
      await expectLater(
        repo.changePassword(oldPassword: 'sai', newPassword: 'moi12345', confirmPassword: 'moi12345'),
        authError('Mật khẩu hiện tại không chính xác.'),
      );
      expect(await tokens.read(), validToken);
    });

    test('xóa tài khoản: DELETE /auth/me có body; bị chặn thì hiện câu của BE, xóa xong thì đăng xuất', () async {
      const blocked = 'Ví của bạn vẫn còn số dư. Vui lòng sử dụng hoặc rút hết tiền trước khi xóa tài khoản.';
      server.queued['DELETE /api/auth/me'] = [
        (400, {'statusCode': 400, 'message': blocked, 'data': null}),
        (200, {'statusCode': 200, 'message': 'Tài khoản của bạn đã được xóa thành công.', 'data': null}),
      ];

      await expectLater(repo.deleteAccount(password: 'matkhau1', reason: '  '), authError(blocked));
      expect(server.requests.single.data, {'password': 'matkhau1'});
      expect(await tokens.read(), validToken);

      await repo.deleteAccount(password: 'matkhau1', reason: 'Không dùng nữa');
      expect(server.requests.last.data, {'password': 'matkhau1', 'reason': 'Không dùng nữa'});
      expect(await tokens.read(), isNull);
      expect(await SessionStore.readUser(), isNull);
    });

    test('xóa tài khoản chưa có mật khẩu (Google / Facebook): không gửi password', () async {
      server.routes['DELETE /api/auth/me'] = (200, {'statusCode': 200, 'message': 'OK', 'data': null});
      await repo.deleteAccount(reason: 'Không dùng nữa');
      expect(server.requests.single.data, {'reason': 'Không dùng nữa'});
      expect(await SessionStore.readUser(), isNull);
    });

    test('hồ sơ đọc hasPassword; tài khoản cũ đã lưu không có trường này thì coi là có mật khẩu', () async {
      meReturns({...account(userId, 'User1', 'Player'), 'hasPassword': false});
      expect((await repo.getProfile()).hasPassword, isFalse);
      expect(AppUser.fromJson(AppUser.fromProfileJson(account(userId, 'User1', 'Player')).toJson()..remove('hasPassword')).hasPassword, isTrue);
    });

    test('đặt mật khẩu lần đầu: gửi mật khẩu mới, giữ phiên, hồ sơ chuyển sang có mật khẩu', () async {
      await SessionStore.save(
        AppUser.fromProfileJson({...account(userId, 'User1', 'Player'), 'hasPassword': false}),
        rememberMe: true,
      );
      server.routes['POST /api/auth/set-password'] = (200, {'statusCode': 200, 'message': 'OK', 'data': null});

      await repo.setPassword(newPassword: 'moi12345', confirmPassword: 'moi12345');

      expect(server.requests.single.data, {'newPassword': 'moi12345', 'confirmPassword': 'moi12345'});
      expect(await tokens.read(), validToken);
      expect((await SessionStore.readUser())!.hasPassword, isTrue);
    });

    test('đăng xuất mọi thiết bị: gọi logout-all rồi xóa phiên trên máy (không gọi /logout nữa)', () async {
      server.routes['POST /api/auth/logout-all'] = (200, {'statusCode': 200, 'message': 'OK', 'data': null});
      await repo.logoutAllDevices();
      expect(server.requests.map((r) => r.path), ['/api/auth/logout-all']);
      expect(await tokens.read(), isNull);
      expect(await SessionStore.readUser(), isNull);
    });

    test('đăng xuất mọi thiết bị lỗi: báo câu của BE, phiên vẫn giữ', () async {
      server.routes['POST /api/auth/logout-all'] = (500, {'statusCode': 500, 'message': 'Lỗi máy chủ', 'data': null});
      await expectLater(repo.logoutAllDevices(), authError('Lỗi máy chủ'));
      expect(await tokens.read(), validToken);
    });

    test('xác thực email: gửi OTP (body rỗng, đọc devOtp nếu có) rồi verify {otpCode}; mã sai báo câu của BE', () async {
      server.routes['POST /api/auth/me/email/send-otp'] = (200, {'statusCode': 200, 'message': 'OK', 'data': {'devOtp': '654321'}});
      server.routes['POST /api/auth/me/email/verify'] = (200, {'statusCode': 200, 'message': 'OK', 'data': null});
      expect(await repo.sendEmailOtp(), '654321');
      await repo.verifyEmail(' 654321 ');
      expect(server.requests[0].data, <String, dynamic>{});
      expect(server.requests[1].data, {'otpCode': '654321'});

      server.routes['POST /api/auth/me/email/verify'] = (400, {'statusCode': 400, 'message': 'Mã OTP không đúng.', 'data': null});
      await expectLater(repo.verifyEmail('000000'), authError('Mã OTP không đúng.'));
    });

    test('đặt mật khẩu khi đã có mật khẩu: hiện câu của BE', () async {
      const message = 'Tài khoản đã có mật khẩu. Vui lòng dùng chức năng đổi mật khẩu.';
      server.routes['POST /api/auth/set-password'] = (400, {'statusCode': 400, 'message': message, 'data': null});
      await expectLater(repo.setPassword(newPassword: 'moi12345', confirmPassword: 'moi12345'), authError(message));
    });
  });

  test('đọc hạn token', () {
    final exp = DateTime.utc(2026, 10, 22, 10);
    expect(JwtUtils.expiry(_jwt(expiresAt: exp)), exp);
    expect(JwtUtils.isExpired(_jwt(expiresAt: exp), now: DateTime.utc(2026, 10, 22, 9)), isFalse);
    expect(JwtUtils.isExpired(_jwt(expiresAt: exp), now: DateTime.utc(2026, 10, 22, 10)), isTrue);
    expect(JwtUtils.isExpired('khong-phai-jwt'), isTrue);
  });

  group('đăng nhập Facebook', () {
    test('lỗi SDK: key hash / chưa Live có câu riêng, còn lại báo chung', () {
      expect(
        ApiAuthRepository.facebookFailureMessage('Invalid key hash. The key hash abc= does not match any stored key hashes.'),
        AuthStrings.facebookKeyHash,
      );
      expect(
        ApiAuthRepository.facebookFailureMessage('App not active: This app is not currently accessible.'),
        AuthStrings.facebookAppNotLive,
      );
      expect(
        ApiAuthRepository.facebookFailureMessage('This app is in development mode.'),
        AuthStrings.facebookAppNotLive,
      );
      expect(ApiAuthRepository.facebookFailureMessage(null), AuthStrings.facebookLoginFailed);
      expect(ApiAuthRepository.facebookFailureMessage('net::ERR'), AuthStrings.facebookLoginFailed);
    });

    test('email giả BE tạo cho tài khoản Facebook không có email coi như chưa có email', () {
      expect(AppUser.realEmail('facebook_123@social.sportnexus.local'), '');
      expect(AppUser.realEmail('Facebook_123@Social.SportNexus.Local'), '');
      expect(AppUser.realEmail(' a@gmail.com '), 'a@gmail.com');
      expect(AppUser.realEmail(null), '');
      final user = AppUser.fromProfileJson({
        'id': 'u1',
        'fullName': 'A',
        'email': 'facebook_123@social.sportnexus.local',
        'roleName': 'Player',
      });
      expect(user.email, '');
    });
  });
}
