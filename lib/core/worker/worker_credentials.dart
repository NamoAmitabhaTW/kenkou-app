import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';

class WorkerTokens {
  const WorkerTokens({required this.idToken, required this.appCheckToken});

  final String idToken;
  final String appCheckToken;
}

abstract interface class WorkerCredentials {
  Future<WorkerTokens> tokens();
}

class FirebaseWorkerCredentials implements WorkerCredentials {
  const FirebaseWorkerCredentials();

  @override
  Future<WorkerTokens> tokens() async {
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser ?? (await auth.signInAnonymously()).user;
    if (user == null) throw StateError('匿名登入沒有回 user');
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) throw StateError('拿不到 ID token');
    final appCheck = await FirebaseAppCheck.instance.getToken();
    if (appCheck == null || appCheck.isEmpty) throw StateError('拿不到 App Check token');
    return WorkerTokens(idToken: idToken, appCheckToken: appCheck);
  }
}
