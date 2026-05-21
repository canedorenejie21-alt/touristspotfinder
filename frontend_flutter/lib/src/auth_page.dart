import 'package:flutter/material.dart';

import 'api_service.dart';
import 'app.dart';
import 'home_page.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({
    super.key,
    this.homeEnableBoot = true,
    this.homeEnableRemoteTiles = true,
  });

  final bool homeEnableBoot;
  final bool homeEnableRemoteTiles;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final ApiService _api = ApiService();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  String _status = '';
  bool _loading = false;
  bool _isLogin = false;

  @override
  void initState() {
    super.initState();
    _checkExistingSession();
  }

  Future<void> _checkExistingSession() async {
    try {
      await _api.loadStoredToken();
      final session = await _api.getSession();
      if (mounted && session.authenticated && session.user != null) {
        _navigateToHome();
      }
    } catch (_) {
      await _api.persistToken(null);
    }
  }

  void _navigateToHome() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => TourismHomePage(
          enableBoot: widget.homeEnableBoot,
          enableRemoteTiles: widget.homeEnableRemoteTiles,
        ),
      ),
    );
  }

  void _setMode(bool login) {
    setState(() {
      _isLogin = login;
      _status = '';
      _passwordController.clear();
    });
  }

  Future<void> _handleManualAuth() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (!_isLogin && name.isEmpty) {
      setState(() => _status = 'Please enter your full name.');
      return;
    }
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _status = 'Please enter a valid email address.');
      return;
    }
    if (password.isEmpty) {
      setState(() => _status = 'Please enter your password.');
      return;
    }
    if (!_isLogin && password.length < 6) {
      setState(() => _status = 'Password must be at least 6 characters.');
      return;
    }

    setState(() {
      _loading = true;
      _status = _isLogin ? 'Signing in...' : 'Creating account...';
    });

    try {
      if (_isLogin) {
        await _api.loginManual(email: email, password: password);
      } else {
        await _api.register(
            displayName: name, email: email, password: password);
      }

      if (!mounted) return;
      setState(() {
        _status = _isLogin ? 'Signed in.' : 'Account created.';
        _loading = false;
      });
      _navigateToHome();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _status = error.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = _isLogin ? 'Welcome Back!' : 'Create Account';
    final subtitle = _isLogin
        ? 'Sign in to continue exploring Philippine destinations.'
        : 'Sign up first to access maps, pins, ratings, and travel photos.';

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE7F2F4), Color(0xFFB7D1E2), Color(0xFFEEF6EF)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 360),
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    color: AppPalette.paper,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 34,
                        offset: const Offset(0, 18),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      _buildWelcomePanel(theme),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 26),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              title,
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppPalette.ink,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              subtitle,
                              style: const TextStyle(
                                color: AppPalette.muted,
                                height: 1.45,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 22),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 240),
                              child: _isLogin
                                  ? _buildLoginFields()
                                  : _buildSignupFields(),
                            ),
                            const SizedBox(height: 20),
                            _primaryAuthButton(),
                            const SizedBox(height: 14),
                            TextButton(
                              onPressed:
                                  _loading ? null : () => _setMode(!_isLogin),
                              child: Text(
                                _isLogin
                                    ? "Don't have an account? Sign up first"
                                    : 'Already have an account? Sign in',
                                style: const TextStyle(
                                  color: AppPalette.accentStrong,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (_status.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                _status,
                                style: TextStyle(
                                  color:
                                      _status.toLowerCase().contains('error') ||
                                              _status
                                                  .toLowerCase()
                                                  .contains('invalid') ||
                                              _status
                                                  .toLowerCase()
                                                  .contains('please') ||
                                              _status
                                                  .toLowerCase()
                                                  .contains('password')
                                          ? Colors.red.shade700
                                          : AppPalette.accentStrong,
                                  fontWeight: FontWeight.w600,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomePanel(ThemeData theme) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 28),
      decoration: BoxDecoration(
        color: _isLogin ? AppPalette.accentStrong : AppPalette.blue,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(44),
          bottomRight: Radius.circular(44),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
            ),
            child: const Text(
              'TG',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _isLogin ? 'Welcome Back!' : 'Welcome Traveler!',
            style: theme.textTheme.headlineMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w900,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            _isLogin
                ? 'Enter your account details to use all features.'
                : 'Create an account before entering the tourism guide.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.86),
              height: 1.45,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          OutlinedButton(
            onPressed: _loading ? null : () => _setMode(!_isLogin),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.7)),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
            ),
            child: Text(_isLogin ? 'SIGN UP' : 'SIGN IN'),
          ),
        ],
      ),
    );
  }

  Widget _buildSignupFields() {
    return Column(
      key: const ValueKey('signup'),
      children: [
        _buildField('Full name', _nameController, Icons.person_outline,
            TextInputType.name),
        const SizedBox(height: 14),
        _buildField('Email', _emailController, Icons.email_outlined,
            TextInputType.emailAddress),
        const SizedBox(height: 14),
        _buildField(
          'Password',
          _passwordController,
          Icons.lock_outline,
          TextInputType.visiblePassword,
          obscureText: true,
        ),
      ],
    );
  }

  Widget _buildLoginFields() {
    return Column(
      key: const ValueKey('login'),
      children: [
        _buildField('Email', _emailController, Icons.email_outlined,
            TextInputType.emailAddress),
        const SizedBox(height: 14),
        _buildField(
          'Password',
          _passwordController,
          Icons.lock_outline,
          TextInputType.visiblePassword,
          obscureText: true,
        ),
      ],
    );
  }

  Widget _primaryAuthButton() {
    return SizedBox(
      height: 52,
      child: ElevatedButton(
        onPressed: _loading ? null : _handleManualAuth,
        style: ElevatedButton.styleFrom(
          backgroundColor: _isLogin ? AppPalette.accentStrong : AppPalette.blue,
          foregroundColor: Colors.white,
          elevation: 5,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        ),
        child: _loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : Text(
                _isLogin ? 'SIGN IN' : 'SIGN UP',
                style: const TextStyle(
                    fontWeight: FontWeight.w900, letterSpacing: 0),
              ),
      ),
    );
  }

  Widget _buildField(
    String label,
    TextEditingController controller,
    IconData icon,
    TextInputType keyboardType, {
    bool obscureText = false,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      style: const TextStyle(color: AppPalette.ink),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppPalette.muted),
        prefixIcon: Icon(icon, color: AppPalette.muted),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.82),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppPalette.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide:
              const BorderSide(color: AppPalette.accentStrong, width: 2),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }
}
