import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import '../core/theme.dart';
import '../services/account_service.dart';

class AccountCard extends StatefulWidget {
  final bool tr;
  final bool workout;
  const AccountCard({super.key, required this.tr, this.workout = false});
  @override
  State<AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<AccountCard> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool register = false, showEmail = false, busy = false, hidden = true;
  String? message;
  bool get tr => widget.tr;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action, {String? success}) async {
    if (busy) return;
    if (widget.workout || !Accounts.ready) {
      setState(() => message = widget.workout
          ? (tr
              ? 'Hesap değiştirmeden önce antrenmanı bitir.'
              : 'Finish your workout before switching accounts.')
          : (tr
              ? 'Bu sürümde Firebase yapılandırılmamış. Misafir olarak devam edebilirsin.'
              : 'Firebase is not configured in this build. Guest mode is available.'));
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await action();
      message = success;
    } on FirebaseAuthException catch (e) {
      message = switch (e.code) {
        'invalid-email' =>
          tr ? 'E-posta adresini kontrol et.' : 'Check your email address.',
        'weak-password' =>
          tr ? 'Daha güçlü bir parola seç.' : 'Choose a stronger password.',
        'too-many-requests' =>
          tr ? 'Biraz bekleyip tekrar dene.' : 'Please wait before retrying.',
        'network-request-failed' =>
          tr ? 'İnternet bağlantını kontrol et.' : 'Check your connection.',
        'operation-not-allowed' || 'google-config' => tr
            ? 'Bu giriş yöntemi yapılandırılmamış.'
            : 'This sign-in provider is not configured.',
        _ => tr
            ? 'İşlem tamamlanamadı. E-postanı ve parolanı kontrol et.'
            : 'Unable to continue. Check your email and password.',
      };
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled) {
        message =
            tr ? 'Google girişi tamamlanamadı.' : 'Google sign-in failed.';
      }
    } on Exception {
      message = tr
          ? 'Bağlantıyı kontrol edip tekrar dene.'
          : 'Check your connection and try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool validEmail() {
    if (RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.text.trim())) {
      return true;
    }
    setState(() =>
        message = tr ? 'Geçerli bir e-posta gir.' : 'Enter a valid email.');
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final user = Accounts.user;
    final note = TextStyle(color: context.cInk2, fontSize: 12, height: 1.4);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: context.cSurface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: context.cBorder)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(
              user == null
                  ? Icons.person_outline_rounded
                  : Icons.account_circle_rounded,
              color: context.cEmerald,
              size: 20),
          const SizedBox(width: 8),
          Expanded(
              child: Text(
                  user?.email ?? (tr ? 'Calora hesabı' : 'Calora account'),
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: context.cInk))),
          if (user != null)
            IconButton(
                tooltip: tr ? 'Çıkış yap' : 'Sign out',
                onPressed: busy ? null : () => run(Accounts.logout),
                icon: const Icon(Icons.logout_rounded, size: 20))
        ]),
        const SizedBox(height: 6),
        Text(
            user == null
                ? (tr
                    ? 'Giriş isteğe bağlı. Misafir ve hesap günlükleri bu cihazda ayrı tutulur.'
                    : 'Sign-in is optional. Guest and account diaries are kept separately on this device.')
                : (tr
                    ? 'Günlüğün yalnızca bu cihazda saklanır.'
                    : 'Your diary is stored only on this device.'),
            style: note),
        if (user == null) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
              onPressed: busy ? null : () => run(Accounts.google),
              icon: const Text('G',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: Color(0xff4285f4))),
              label: Text(tr ? 'Google ile devam et' : 'Continue with Google')),
          TextButton.icon(
              icon: const Icon(Icons.mail_outline_rounded, size: 18),
              onPressed: busy
                  ? null
                  : () => setState(() {
                        showEmail = !showEmail;
                        message = null;
                      }),
              label: Text(tr ? 'E-posta ile devam et' : 'Continue with email')),
          if (showEmail) ...[
            TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration:
                    InputDecoration(labelText: tr ? 'E-posta' : 'Email')),
            TextField(
                controller: password,
                obscureText: hidden,
                enableSuggestions: false,
                autocorrect: false,
                autofillHints: [
                  register ? AutofillHints.newPassword : AutofillHints.password
                ],
                decoration: InputDecoration(
                    labelText: tr ? 'Parola' : 'Password',
                    suffixIcon: IconButton(
                        onPressed: () => setState(() => hidden = !hidden),
                        icon: Icon(hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined)))),
            const SizedBox(height: 10),
            FilledButton(
                onPressed: busy
                    ? null
                    : () {
                        if (!validEmail()) return;
                        if (password.text.isEmpty ||
                            register && password.text.length < 6) {
                          setState(() => message = tr
                              ? 'En az 6 karakterli parola gir.'
                              : 'Enter a password of at least 6 characters.');
                          return;
                        }
                        run(() => Accounts.email(email.text, password.text,
                            register: register));
                      },
                child: Text(register
                    ? (tr ? 'Hesap oluştur' : 'Create account')
                    : (tr ? 'Giriş yap' : 'Sign in'))),
            Wrap(alignment: WrapAlignment.spaceBetween, children: [
              TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                            register = !register;
                            message = null;
                          }),
                  child: Text(register
                      ? (tr ? 'Girişe dön' : 'Sign in instead')
                      : (tr ? 'Kayıt ol' : 'Sign up'))),
              if (!register)
                TextButton(
                    onPressed: busy
                        ? null
                        : () {
                            if (validEmail()) {
                              run(() => Accounts.reset(email.text),
                                  success: tr
                                      ? 'Kayıtlı adresin gelen kutusunu kontrol et.'
                                      : 'Check the inbox of your registered email.');
                            }
                          },
                    child: Text(tr ? 'Parolamı unuttum' : 'Forgot password')),
            ]),
          ],
        ] else if (!user.emailVerified) ...[
          Text(
              tr
                  ? 'Fotoğraf analizi için e-postanı doğrula.'
                  : 'Verify your email for photo analysis.',
              style: note),
          Wrap(children: [
            TextButton(
                onPressed: busy
                    ? null
                    : () => run(() => user.sendEmailVerification(),
                        success: tr
                            ? 'Doğrulama bağlantısı gönderildi.'
                            : 'Verification sent.'),
                child: Text(tr ? 'Tekrar gönder' : 'Resend')),
            TextButton(
                onPressed: busy
                    ? null
                    : () => run(() async {
                          await user.reload();
                          await Accounts.user?.getIdToken(true);
                        }),
                child: Text(tr ? 'Doğruladım' : 'Check status'))
          ])
        ],
        if (busy) const LinearProgressIndicator(minHeight: 2),
        if (message != null) Text(message!, style: note),
      ]),
    );
  }
}
