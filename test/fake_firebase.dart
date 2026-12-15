import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kafeel/market/cloud.dart';

/// A tiny in-memory stand-in for Firebase Auth + Firestore REST.
/// It does not check security rules.
class FakeFirebase {
  final Map<String, Map<String, Object?>> docs = {}; // path -> fields json
  final Map<String, String> users = {}; // email -> password
  int _n = 0;

  Cloud cloud() => Cloud(apiKey: 'k', projectId: 'p', client: client);

  late final http.Client client = MockClient((req) async {
    final u = req.url;
    Map<String, Object?> body() => req.body.isEmpty
        ? {}
        : Map<String, Object?>.from(jsonDecode(req.body) as Map);
    http.Response ok(Object j) => http.Response(jsonEncode(j), 200);
    http.Response err(String m, [int code = 400]) => http.Response(
      jsonEncode({
        'error': {'message': m},
      }),
      code,
    );
    Map<String, Object?> auth(String uid, String? email) => {
      'localId': uid,
      'email': ?email,
      'idToken': 'id-$uid',
      'refreshToken': 'r-$uid',
      'expiresIn': '3600',
    };

    if (u.host == 'identitytoolkit.googleapis.com') {
      final b = body();
      final email = b['email'] as String?;
      if (u.path.endsWith('signUp')) {
        if (email == null) return ok(auth('anon${_n++}', null));
        if (users.containsKey(email)) return err('EMAIL_EXISTS');
        users[email] = b['password'] as String;
        return ok(auth('u-$email', email));
      }
      if (users[email] != b['password']) {
        return err('INVALID_LOGIN_CREDENTIALS');
      }
      return ok(auth('u-$email', email));
    }
    if (u.host == 'securetoken.googleapis.com') {
      final r = req.bodyFields['refresh_token']!;
      return ok({
        'id_token': 'id',
        'refresh_token': r,
        'user_id': r.substring(2),
        'expires_in': '3600',
      });
    }
    const root = '/v1/projects/p/databases/(default)/documents';
    final path = Uri.decodeComponent(u.path);
    if (path.endsWith(':runQuery')) {
      final q = (body()['structuredQuery'] as Map);
      final coll = ((q['from'] as List).first as Map)['collectionId'];
      final f = (q['where'] as Map)['fieldFilter'] as Map;
      final field = (f['field'] as Map)['fieldPath'];
      final value = jsonEncode(f['value']);
      return ok([
        for (final e in docs.entries)
          if (e.key.startsWith('$coll/') && jsonEncode(e.value[field]) == value)
            {
              'document': {'name': '$root/${e.key}', 'fields': e.value},
            },
      ]);
    }
    if (path.endsWith(':commit')) {
      for (final w in body()['writes'] as List) {
        final up = (w as Map)['update'] as Map;
        final name = (up['name'] as String).split('/documents/').last;
        docs[name] = Map<String, Object?>.from(up['fields'] as Map);
      }
      return ok({});
    }
    final rel = path.substring(root.length + 1);
    final isDoc = rel.split('/').length.isEven;
    switch (req.method) {
      case 'GET':
        if (isDoc) {
          final d = docs[rel];
          if (d == null) return err('NOT_FOUND', 404);
          return ok({'name': '$root/$rel', 'fields': d});
        }
        return ok({
          'documents': [
            for (final e in docs.entries)
              if (e.key.startsWith('$rel/') &&
                  e.key.split('/').length == rel.split('/').length + 1)
                {'name': '$root/${e.key}', 'fields': e.value},
          ],
        });
      case 'PATCH':
        final fields = Map<String, Object?>.from(body()['fields'] as Map);
        final mask = u.queryParametersAll['updateMask.fieldPaths'];
        if (mask == null) {
          docs[rel] = fields;
        } else {
          if (docs[rel] == null) return err('NOT_FOUND', 404);
          for (final k in mask) {
            docs[rel]![k] = fields[k];
          }
        }
        return ok({'name': '$root/$rel', 'fields': docs[rel]});
      case 'DELETE':
        docs.remove(rel);
        return ok({});
    }
    return err('UNKNOWN');
  });
}
