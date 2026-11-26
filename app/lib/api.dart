import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

/// Stores role + credentials and talks to the FastAPI backend.
class Api {
  static const defaultServer = 'http://10.0.2.2:8000'; // Android emulator -> host
  static late SharedPreferences _p;

  static Future<void> init() async => _p = await SharedPreferences.getInstance();

  static String get server => _p.getString('server') ?? defaultServer;
  static set server(String v) => _p.setString('server', v.trim().replaceAll(RegExp(r'/+$'), ''));

  static String? get role => _p.getString('role'); // 'parent' | 'child'
  static set role(String? v) => v == null ? _p.remove('role') : _p.setString('role', v);

  static String? get token => _p.getString('token');
  static set token(String? v) => v == null ? _p.remove('token') : _p.setString('token', v);

  static Future<void> logout() async {
    await _p.remove('role');
    await _p.remove('token');
  }

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  static Future<dynamic> _send(String method, String path, [Object? body]) async {
    final uri = Uri.parse('$server$path');
    final req = http.Request(method, uri)..headers.addAll(_headers);
    if (body != null) req.body = jsonEncode(body);
    try {
      final res = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 15)));
      final data = res.body.isEmpty ? null : jsonDecode(res.body);
      if (res.statusCode >= 400) {
        throw ApiException(data is Map && data['detail'] != null ? '${data['detail']}' : 'Error ${res.statusCode}');
      }
      return data;
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Server not reachable ($server)');
    }
  }

  // parent
  static Future<Map> createFamily() async => await _send('POST', '/families');
  static Future<Map> newPairCode() async => await _send('POST', '/pair-code');
  static Future<List> devices() async => await _send('GET', '/devices');
  static Future<Map> device(int id) async => await _send('GET', '/devices/$id');
  static Future<void> removeDevice(int id) async => await _send('DELETE', '/devices/$id');

  // child
  static Future<Map> pair(String code, String name) async =>
      await _send('POST', '/pair', {'pair_code': code.trim().toUpperCase(), 'device_name': name});
  static Future<void> report(List apps, List usage) async =>
      await _send('POST', '/device/report', {'apps': apps, 'usage': usage});
  static Future<void> unpairSelf() async => await _send('DELETE', '/device/me');
}
