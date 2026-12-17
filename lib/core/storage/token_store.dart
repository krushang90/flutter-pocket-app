import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

abstract class TokenStore {
  Future<void> saveToken(String token);
  Future<String?> readToken();
  Future<void> clearToken();
  Future<void> savePhone(String phone);
  Future<String?> readPhone();
}

class SecureTokenStore implements TokenStore {
  SecureTokenStore({
    FlutterSecureStorage? secureStorage,
    SharedPreferences? prefs,
  }) : _secure = secureStorage ?? const FlutterSecureStorage() {
    _prefs = prefs;
  }

  static const _tokenKey = 'pocket_auth_token';
  static const _phoneKey = 'pocket_auth_phone';

  final FlutterSecureStorage _secure;
  SharedPreferences? _prefs;

  Future<SharedPreferences> _webPrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  @override
  Future<void> saveToken(String token) async {
    if (kIsWeb) {
      await (await _webPrefs()).setString(_tokenKey, token);
      return;
    }
    await _secure.write(key: _tokenKey, value: token);
  }

  @override
  Future<String?> readToken() async {
    if (kIsWeb) {
      return (await _webPrefs()).getString(_tokenKey);
    }
    return _secure.read(key: _tokenKey);
  }

  @override
  Future<void> clearToken() async {
    if (kIsWeb) {
      final p = await _webPrefs();
      await p.remove(_tokenKey);
      await p.remove(_phoneKey);
      return;
    }
    await _secure.delete(key: _tokenKey);
    await _secure.delete(key: _phoneKey);
  }

  @override
  Future<void> savePhone(String phone) async {
    if (kIsWeb) {
      await (await _webPrefs()).setString(_phoneKey, phone);
      return;
    }
    await _secure.write(key: _phoneKey, value: phone);
  }

  @override
  Future<String?> readPhone() async {
    if (kIsWeb) {
      return (await _webPrefs()).getString(_phoneKey);
    }
    return _secure.read(key: _phoneKey);
  }
}
