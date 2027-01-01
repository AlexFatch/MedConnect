import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const baseUrl = String.fromEnvironment('BASE_URL'); // pass with --dart-define
const store = FlutterSecureStorage();
final expiredProvider = StateProvider<int>((_) => 0);

final apiProvider = Provider<Dio>((ref) {
  final options = BaseOptions(baseUrl: baseUrl, connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 20));
  final dio = Dio(options), plain = Dio(options);
  dio.interceptors.add(QueuedInterceptorsWrapper(
    onRequest: (o, h) async {
      final t = await store.read(key: 'access');
      if (t != null && !o.path.startsWith('/auth/')) o.headers['Authorization'] = 'Bearer $t';
      h.next(o);
    },
    onError: (e, h) async {
      final req = e.requestOptions;
      if (e.response?.statusCode != 401 || req.path.startsWith('/auth/')) return h.next(e);
      try {
        var token = await store.read(key: 'access');
        // Another request may already have refreshed the token.
        if (req.headers['Authorization'] == 'Bearer $token') {
          final r = await plain.post('/auth/refresh', options: Options(headers: {'Authorization': 'Bearer ${await store.read(key: 'refresh')}'}));
          token = r.data['access_token'] as String;
          await store.write(key: 'access', value: token);
        }
        req.headers['Authorization'] = 'Bearer $token';
        h.resolve(await plain.fetch(req));
      } on DioException catch (err) {
        if ([401, 403, 422].contains(err.response?.statusCode) && err.requestOptions.path.endsWith('/auth/refresh')) {
          await store.deleteAll();
          ref.read(expiredProvider.notifier).state++;
        }
        h.next(err);
      }
    },
  ));
  return dio;
});

final authProvider = AsyncNotifierProvider<Auth, String?>(Auth.new);

class Auth extends AsyncNotifier<String?> {
  @override
  Future<String?> build() {
    ref.watch(expiredProvider);
    return store.read(key: 'role');
  }

  Future<void> login(String email, String password, {String? name}) async {
    final r = await ref.read(apiProvider).post('/auth/login', data: {'email': email, 'password': password});
    if (r.data['is_verified'] != true) throw 'Your account is waiting for admin approval.';
    await store.write(key: 'access', value: r.data['access_token']);
    await store.write(key: 'refresh', value: r.data['refresh_token']);
    await store.write(key: 'role', value: r.data['role']);
    await store.write(key: 'email', value: email);
    if (name != null && r.data['role'] == 'patient') {
  try {
    await ref.read(apiProvider).put('/me', data: {'name': name});
  } catch (_) {} // the name can be added later in Profile
}
    state = AsyncData(r.data['role'] as String);
  }

  Future<void> logout() async {
    await store.deleteAll();
    state = const AsyncData(null);
  }
}

String message(Object e) {
  if (e is! DioException) return '$e';
  final d = e.response?.data;
  if (d is Map) return '${d['error'] ?? d['errors'] ?? d['msg'] ?? 'Request failed'}';
  return e.response == null ? 'Cannot reach the server. Check your connection.' : 'Request failed (${e.response!.statusCode})';
}
