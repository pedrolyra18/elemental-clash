import 'package:firebase_auth/firebase_auth.dart';

/// Autenticação anônima: cada instalação (ou emulador) recebe um UID único,
/// sem formulário de cadastro. O UID persiste entre aberturas do app.
class AuthService {
  AuthService({FirebaseAuth? auth}) : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  String? get currentUid => _auth.currentUser?.uid;

  /// Garante que existe um usuário logado e devolve o UID.
  Future<String> ensureSignedIn() async {
    final existing = _auth.currentUser;
    if (existing != null) return existing.uid;
    final cred = await _auth.signInAnonymously();
    return cred.user!.uid;
  }
}
