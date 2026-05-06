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
  bool _isLogin = true; // true = login, false = register

  @override
  void initState() {
    super.initState();
    _checkExistingSession();
  }

  Future<void> _checkExistingSession() async {
    await _api.loadStoredToken();
    final session = await _api.getSession();
    if (mounted && session.authenticated && session.user != null) {
      // Already logged in, go to home
      _navigateToHome();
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

  Future<void> _handleManualAuth() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() => _status = 'Please enter email and password.');
      return;
    }

    if (!_isLogin && name.isEmpty) {
      setState(() => _status = 'Please enter your name.');
      return;
    }

    setState(() {
      _loading = true;
      _status = _isLogin ? 'Logging in...' : 'Creating account...';
    });

    try {
      if (_isLogin) {
        await _api.loginManual(email: email, password: password);
      } else {
        if (password.length < 6) {
          setState(() => _status = 'Password must be at least 6 characters.');
          setState(() => _loading = false);
          return;
        }
        await _api.register(displayName: name, email: email, password: password);
      }

      if (mounted) {
        setState(() {
          _status = _isLogin ? 'Logged in!' : 'Account created!';
          _loading = false;
        });
        // Clear fields
        _nameController.clear();
        _emailController.clear();
        _passwordController.clear();
        // Navigate to home
        _navigateToHome();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _status = error.toString().replaceFirst('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  Future<void> _handleSocialLogin(String provider) async {
    setState(() => _status = 'Signing in with ${provider == "google" ? "Google" : "Facebook"}...');

    try {
      await _api.login(
        provider: provider,
        displayName: _nameController.text.trim().isEmpty
            ? 'User'
            : _nameController.text.trim(),
        email: _emailController.text.trim().isEmpty
            ? 'user@example.com'
            : _emailController.text.trim(),
      );
      if (mounted) {
        setState(() => _status = 'Signed in successfully.');
        _navigateToHome();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _status = error.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppPalette.accent.withValues(alpha: 0.15),
              AppPalette.accentStrong.withValues(alpha: 0.25),
              const Color(0xFF0D5B67).withValues(alpha: 0.85),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Logo / Title
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(30),
                        gradient: const LinearGradient(
                          colors: [AppPalette.accent, AppPalette.rose],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppPalette.accent.withValues(alpha: 0.4),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'TG',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Tourism Guide PH',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _isLogin
                          ? 'Sign in to explore Philippine destinations'
                          : 'Create your account to get started',
                      style: const TextStyle(
                        color: AppPalette.paper,
                        fontSize: 15,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 32),

                    // Auth Card
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: AppPalette.paper.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            blurRadius: 30,
                            offset: const Offset(0, 15),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          if (_isLogin) ...[
                            // Login form (no name needed)
                            _buildField(
                              'Email',
                              _emailController,
                              Icons.email_outlined,
                              TextInputType.emailAddress,
                            ),
                            const SizedBox(height: 16),
                            _buildField(
                              'Password',
                              _passwordController,
                              Icons.lock_outline,
                              TextInputType.visiblePassword,
                              obscureText: true,
                            ),
                          ] else ...[
                            // Register form (includes name)
                            _buildField(
                              'Full Name',
                              _nameController,
                              Icons.person_outline,
                              TextInputType.text,
                            ),
                            const SizedBox(height: 16),
                            _buildField(
                              'Email',
                              _emailController,
                              Icons.email_outlined,
                              TextInputType.emailAddress,
                            ),
                            const SizedBox(height: 16),
                            _buildField(
                              'Password (min 6 chars)',
                              _passwordController,
                              Icons.lock_outline,
                              TextInputType.visiblePassword,
                              obscureText: true,
                            ),
                          ],

                          const SizedBox(height: 24),

                          // Manual auth button
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton(
                              onPressed: _loading ? null : _handleManualAuth,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppPalette.accent,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                elevation: 4,
                              ),
                              child: _loading
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(Colors.white),
                                      ),
                                    )
                                  : Text(
                                      _isLogin ? 'LOG IN' : 'CREATE ACCOUNT',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // OR Divider
                          Row(
                            children: [
                              const Expanded(child: Divider()),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                child: Text(
                                  'OR',
                                  style: TextStyle(
                                    color: AppPalette.muted,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              const Expanded(child: Divider()),
                            ],
                          ),

                          const SizedBox(height: 16),

                          // Social login buttons
                          Row(
                            children: [
                              Expanded(
                                child: _socialButton(
                                  label: 'Continue with Google',
                                  icon: Icons.g_mobiledata,
                                  backgroundColor: Colors.white,
                                  foregroundColor: AppPalette.ink,
                                  onPressed: _loading
                                      ? null
                                      : () => _handleSocialLogin('google'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _socialButton(
                                  label: 'Continue with Facebook',
                                  icon: Icons.facebook,
                                  backgroundColor: AppPalette.blue,
                                  foregroundColor: Colors.white,
                                  onPressed: _loading
                                      ? null
                                      : () => _handleSocialLogin('facebook'),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 12),

                          // Toggle between Login/Register
                          TextButton(
                            onPressed: _loading
                                ? null
                                : () {
                                    setState(() {
                                      _isLogin = !_isLogin;
                                      _status = '';
                                    });
                                  },
                            child: Text(
                              _isLogin
                                  ? "Don't have an account? Create one"
                                  : 'Already have an account? Log in',
                              style: const TextStyle(
                                color: AppPalette.accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),

                          if (_status.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              _status,
                              style: TextStyle(
                                color: _status.contains('!') || _status.contains('error') || _status.contains('Invalid')
                                    ? Colors.red.shade700
                                    : AppPalette.accentStrong,
                                fontSize: 13,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Footer
                    const Text(
                      'By signing in, you agree to our Terms and Privacy Policy.',
                      style: TextStyle(
                        color: AppPalette.muted,
                        fontSize: 12,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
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
        labelStyle: const TextStyle(color: AppPalette.muted, fontSize: 14),
        floatingLabelStyle: const TextStyle(color: AppPalette.accent),
        prefixIcon: Icon(icon, color: AppPalette.muted),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppPalette.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppPalette.accent, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.red, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.red, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }

  Widget _socialButton({
    required String label,
    required IconData icon,
    required Color backgroundColor,
    required Color foregroundColor,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      height: 52,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          side: BorderSide(
            color: backgroundColor == Colors.white
                ? AppPalette.line
                : backgroundColor.withValues(alpha: 0.3),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        icon: Icon(icon, size: 20),
        label: Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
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
