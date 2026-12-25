import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../src/explain.dart';
import '../src/providers.dart';

class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({super.key});

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends ConsumerState<SignInPage> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _isNew = false, _isBusy = false;
  String? _message;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() job, {String? done}) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _message = null;
    });
    String? message;
    try {
      await job();
      message = done;
    } catch (error) {
      message = explain(error);
    }
    // After a sign-in this page is gone already.
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _message = message;
    });
  }

  void _submit() {
    if (_isNew && _name.text.trim().isEmpty) {
      return setState(() => _message = 'Tell the others your name.');
    }
    final account = ref.read(accountProvider);
    _run(
      () => _isNew
          ? account.signUp(_name.text, _email.text, _password.text)
          : account.signIn(_email.text, _password.text),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: AutofillGroup(
            child: Column(
              spacing: 14,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _isNew ? 'New here' : 'Welcome back',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                if (_isNew)
                  TextField(
                    controller: _name,
                    maxLength: 60,
                    decoration: const InputDecoration(
                      labelText: 'Name',
                      helperText: 'All members can see it',
                    ),
                  ),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(labelText: 'E-mail'),
                ),
                TextField(
                  controller: _password,
                  obscureText: true,
                  autofillHints: [
                    _isNew ? AutofillHints.newPassword : AutofillHints.password,
                  ],
                  onSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
                if (_message case final message?) Text(message),
                FilledButton(
                  onPressed: _isBusy ? null : _submit,
                  child: Text(_isNew ? 'Create account' : 'Sign in'),
                ),
                if (kIsWeb)
                  OutlinedButton(
                    onPressed: _isBusy
                        ? null
                        : () =>
                              _run(ref.read(accountProvider).signInWithGoogle),
                    child: const Text('Continue with Google'),
                  ),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () => setState(() {
                        _isNew = !_isNew;
                        _message = null;
                      }),
                      child: Text(
                        _isNew ? 'I have an account' : 'I am new here',
                      ),
                    ),
                    if (!_isNew)
                      TextButton(
                        onPressed: _isBusy
                            ? null
                            : () => _run(
                                () => ref
                                    .read(accountProvider)
                                    .sendPasswordReset(_email.text),
                                done:
                                    'If there is an account with this address, '
                                    'a link is on its way.',
                              ),
                        child: const Text('Forgot the password'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
