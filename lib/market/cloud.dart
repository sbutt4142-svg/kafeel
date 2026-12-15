import 'dart:convert';

import 'package:http/http.dart' as http;

/// Firebase project settings. Free Spark plan.
/// Firebase web API keys are not secret; access is controlled by
/// firestore.rules in the repo root.
const kFirebaseApiKey = String.fromEnvironment(
  'FB_API_KEY',
  defaultValue: 'AIzaSyD15YHhLHkelXDi2ztkR5-Zc1tX_nn2M8g',
);
const kFirebaseProject = String.fromEnvironment(
  'FB_PROJECT',
  defaultValue: 'kafeel-market-1ed72',
);

/// Web address of the market page, shared with shopkeepers. Empty until
/// the web version is hosted.
const kMarketWebUrl = String.fromEnvironment('MARKET_URL', defaultValue: '');

class CloudError implements Exception {
  final String code;
  CloudError(this.code);
  @override
  String toString() => code;
}

/// One Firestore document.
class Doc {
  final String id;
  final Map<String, Object?> data;
  Doc(this.id, this.data);
}

/// Firestore value <-> Dart value.
Map<String, Object?> encodeValue(Object? v) {
  if (v == null) return {'nullValue': null};
  if (v is bool) return {'booleanValue': v};
  if (v is int) return {'integerValue': '$v'};
  if (v is double) return {'doubleValue': v};
  if (v is String) return {'stringValue': v};
  if (v is List) {
    return {
      'arrayValue': {'values': v.map(encodeValue).toList()},
    };
  }
  if (v is Map) {
    return {
      'mapValue': {'fields': encodeFields(Map<String, Object?>.from(v))},
    };
  }
  throw ArgumentError('Cannot store $v');
}

Map<String, Object?> encodeFields(Map<String, Object?> m) => {
  for (final e in m.entries) e.key: encodeValue(e.value),
};

Object? decodeValue(Map<String, Object?> v) {
  if (v.containsKey('stringValue')) return v['stringValue'];
  if (v.containsKey('integerValue')) {
    return int.parse(v['integerValue'].toString());
  }
  if (v.containsKey('doubleValue')) return (v['doubleValue'] as num).toDouble();
  if (v.containsKey('booleanValue')) return v['booleanValue'];
  if (v.containsKey('timestampValue')) return v['timestampValue'];
  if (v.containsKey('arrayValue')) {
    final a = (v['arrayValue'] as Map)['values'] as List? ?? const [];
    return [for (final x in a) decodeValue(Map<String, Object?>.from(x))];
  }
  if (v.containsKey('mapValue')) {
    final f = (v['mapValue'] as Map)['fields'] as Map? ?? const {};
    return decodeFields(Map<String, Object?>.from(f));
  }
  return null;
}

Map<String, Object?> decodeFields(Map<String, Object?> f) => {
  for (final e in f.entries)
    e.key: decodeValue(Map<String, Object?>.from(e.value as Map)),
};

Doc _doc(Map<String, Object?> j) {
  final name = j['name'] as String;
  return Doc(
    name.split('/').last,
    decodeFields(Map<String, Object?>.from(j['fields'] as Map? ?? const {})),
  );
}

/// Small Firebase client over plain HTTPS (works the same on Android and web).
class Cloud {
  final String apiKey;
  final String projectId;
  final http.Client client;

  String? uid;
  String? email;
  String? refreshToken;
  String? _idToken;
  DateTime _expires = DateTime(2000);

  /// Called after sign in or out so the session can be kept on the phone.
  void Function(Map<String, String>? session)? onSession;

  Cloud({
    this.apiKey = kFirebaseApiKey,
    this.projectId = kFirebaseProject,
    http.Client? client,
  }) : client = client ?? http.Client();

  bool get configured => apiKey.isNotEmpty && projectId.isNotEmpty;
  bool get signedIn => refreshToken != null;

  String get _root =>
      'https://firestore.googleapis.com/v1/projects/$projectId/databases/(default)/documents';

  void restore(Map<String, Object?>? s) {
    if (s == null) return;
    uid = s['uid'] as String?;
    email = s['email'] as String?;
    refreshToken = s['refresh'] as String?;
  }

  void _save() => onSession?.call(
    refreshToken == null
        ? null
        : {'uid': uid!, 'email': email ?? '', 'refresh': refreshToken!},
  );

  Never _fail(http.Response r) {
    var code = 'HTTP ${r.statusCode}';
    try {
      final e = (jsonDecode(r.body) as Map)['error'];
      if (e is Map) code = (e['message'] ?? e['status'] ?? code).toString();
      if (e is String) code = e;
    } catch (_) {}
    throw CloudError(code);
  }

  Future<Map<String, Object?>> _post(
    Uri u,
    Object body, {
    bool auth = false,
  }) async {
    final r = await client.post(
      u,
      headers: {
        'Content-Type': 'application/json',
        if (auth) 'Authorization': 'Bearer ${await _token()}',
      },
      body: jsonEncode(body),
    );
    if (r.statusCode >= 300) _fail(r);
    return Map<String, Object?>.from(jsonDecode(r.body) as Map);
  }

  void _takeAuth(Map<String, Object?> j) {
    uid = j['localId'] as String?;
    email = j['email'] as String?;
    _idToken = j['idToken'] as String?;
    refreshToken = j['refreshToken'] as String?;
    final secs = int.tryParse('${j['expiresIn']}') ?? 3600;
    _expires = DateTime.now().add(Duration(seconds: secs - 120));
    _save();
  }

  Uri _auth(String method) => Uri.parse(
    'https://identitytoolkit.googleapis.com/v1/accounts:$method?key=$apiKey',
  );

  Future<void> signInAnonymously() async =>
      _takeAuth(await _post(_auth('signUp'), {'returnSecureToken': true}));

  Future<void> signIn(String email, String password) async => _takeAuth(
    await _post(_auth('signInWithPassword'), {
      'email': email,
      'password': password,
      'returnSecureToken': true,
    }),
  );

  Future<void> signUp(String email, String password) async => _takeAuth(
    await _post(_auth('signUp'), {
      'email': email,
      'password': password,
      'returnSecureToken': true,
    }),
  );

  void signOut() {
    uid = email = refreshToken = _idToken = null;
    _save();
  }

  Future<String> _token() async {
    if (_idToken != null && DateTime.now().isBefore(_expires)) {
      return _idToken!;
    }
    if (refreshToken == null) throw CloudError('NOT_SIGNED_IN');
    final r = await client.post(
      Uri.parse('https://securetoken.googleapis.com/v1/token?key=$apiKey'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {'grant_type': 'refresh_token', 'refresh_token': refreshToken!},
    );
    if (r.statusCode >= 300) _fail(r);
    final j = jsonDecode(r.body) as Map;
    _idToken = j['id_token'] as String;
    refreshToken = j['refresh_token'] as String;
    uid = j['user_id'] as String? ?? uid;
    final secs = int.tryParse('${j['expires_in']}') ?? 3600;
    _expires = DateTime.now().add(Duration(seconds: secs - 120));
    _save();
    return _idToken!;
  }

  Future<Map<String, String>> _headers() async => {
    'Content-Type': 'application/json',
    if (signedIn) 'Authorization': 'Bearer ${await _token()}',
  };

  Future<Doc?> get(String path) async {
    final r = await client.get(
      Uri.parse('$_root/$path?key=$apiKey'),
      headers: await _headers(),
    );
    if (r.statusCode == 404) return null;
    if (r.statusCode >= 300) _fail(r);
    return _doc(Map<String, Object?>.from(jsonDecode(r.body) as Map));
  }

  Future<List<Doc>> list(String collection) async {
    final out = <Doc>[];
    String? page;
    do {
      final r = await client.get(
        Uri.parse(
          '$_root/$collection?key=$apiKey&pageSize=300'
          '${page == null ? '' : '&pageToken=$page'}',
        ),
        headers: await _headers(),
      );
      if (r.statusCode >= 300) _fail(r);
      final j = jsonDecode(r.body) as Map;
      for (final d in (j['documents'] as List? ?? const [])) {
        out.add(_doc(Map<String, Object?>.from(d as Map)));
      }
      page = j['nextPageToken'] as String?;
    } while (page != null);
    return out;
  }

  /// Documents in [collection] where [field] equals [value].
  Future<List<Doc>> where(String collection, String field, String value) async {
    final r = await client.post(
      Uri.parse('$_root:runQuery?key=$apiKey'),
      headers: await _headers(),
      body: jsonEncode({
        'structuredQuery': {
          'from': [
            {'collectionId': collection},
          ],
          'where': {
            'fieldFilter': {
              'field': {'fieldPath': field},
              'op': 'EQUAL',
              'value': encodeValue(value),
            },
          },
        },
      }),
    );
    if (r.statusCode >= 300) _fail(r);
    return [
      for (final x in jsonDecode(r.body) as List)
        if ((x as Map)['document'] != null)
          _doc(Map<String, Object?>.from(x['document'] as Map)),
    ];
  }

  /// Creates or fully replaces a document.
  Future<void> set(String path, Map<String, Object?> data) async {
    final r = await client.patch(
      Uri.parse('$_root/$path?key=$apiKey'),
      headers: await _headers(),
      body: jsonEncode({'fields': encodeFields(data)}),
    );
    if (r.statusCode >= 300) _fail(r);
  }

  /// Changes only the given fields of an existing document.
  Future<void> update(String path, Map<String, Object?> data) async {
    final mask = data.keys
        .map((k) => 'updateMask.fieldPaths=${Uri.encodeQueryComponent(k)}')
        .join('&');
    final r = await client.patch(
      Uri.parse('$_root/$path?key=$apiKey&$mask&currentDocument.exists=true'),
      headers: await _headers(),
      body: jsonEncode({'fields': encodeFields(data)}),
    );
    if (r.statusCode >= 300) _fail(r);
  }

  Future<void> delete(String path) async {
    final r = await client.delete(
      Uri.parse('$_root/$path?key=$apiKey'),
      headers: await _headers(),
    );
    if (r.statusCode >= 300) _fail(r);
  }

  /// Writes many documents at once (all or nothing).
  Future<void> setMany(Map<String, Map<String, Object?>> docs) async {
    final base = 'projects/$projectId/databases/(default)/documents';
    await _post(Uri.parse('$_root:commit?key=$apiKey'), {
      'writes': [
        for (final e in docs.entries)
          {
            'update': {
              'name': '$base/${e.key}',
              'fields': encodeFields(e.value),
            },
          },
      ],
    }, auth: true);
  }
}
