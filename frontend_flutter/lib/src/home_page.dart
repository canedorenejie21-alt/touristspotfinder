import 'dart:async';
import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api_service.dart';
import 'app.dart';
import 'auth_page.dart';
import 'models.dart';

class RegionView {
  const RegionView(this.center, this.zoom);

  final LatLng center;
  final double zoom;
}

class TourismHomePage extends StatefulWidget {
  const TourismHomePage({
    super.key,
    this.enableBoot = true,
    this.enableRemoteTiles = true,
  });

  final bool enableBoot;
  final bool enableRemoteTiles;

  @override
  State<TourismHomePage> createState() => _TourismHomePageState();
}

class _TourismHomePageState extends State<TourismHomePage> {
  static const Map<String, RegionView> _regionViews = {
    'All': RegionView(LatLng(12.8797, 121.7740), 6),
    'Luzon': RegionView(LatLng(16.2, 121.05), 7),
    'Visayas': RegionView(LatLng(10.45, 123.84), 7),
    'Mindanao': RegionView(LatLng(7.35, 125.1), 7),
  };

  final ApiService _api = ApiService();
  final MapController _mapController = MapController();
  final ImagePicker _imagePicker = ImagePicker();

  final TextEditingController _authNameController = TextEditingController();
  final TextEditingController _authEmailController = TextEditingController();
  final TextEditingController _authPasswordController = TextEditingController();
  final TextEditingController _visitNoteController = TextEditingController();
  final TextEditingController _customPlaceNameController =
      TextEditingController();
  final TextEditingController _feedbackMessageController =
      TextEditingController();
  final TextEditingController _commentMessageController =
      TextEditingController();
  final TextEditingController _photoCaptionController = TextEditingController();

  Timer? _refreshTimer;

  SessionStateModel _session = const SessionStateModel(authenticated: false);
  List<LocationItem> _locations = const [];
  List<VisitItem> _visits = const [];
  List<FeedbackItem> _feedback = const [];
  List<CommentItem> _comments = const [];
  List<PhotoItem> _photos = const [];
  List<LocationItem> _recommendations = const [];
  AnalyticsItem? _analytics;

  String _selectedRegion = 'All';
  String _travelMode = 'driving';
  int? _selectedLocationId;
  int? _selectedFeedbackLocationId;
  int? _selectedPhotoLocationId;
  int? _selectedDirectionsLocationId;
  int _selectedRating = 0;

  LatLng? _currentCoords;
  LatLng? _selectedCoords;
  LocationItem? _nearest;
  List<XFile> _selectedImageFiles = const [];

  String _authStatus = '';
  String _visitStatus = '';
  String _feedbackStatus = '';
  String _commentStatus = '';
  String _photoStatus = '';
  String _globalError = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.enableBoot) {
      _bootstrap();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _authNameController.dispose();
    _authEmailController.dispose();
    _authPasswordController.dispose();
    _visitNoteController.dispose();
    _customPlaceNameController.dispose();
    _feedbackMessageController.dispose();
    _commentMessageController.dispose();
    _photoCaptionController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _globalError = '';
    });

    try {
      await _api.loadStoredToken();
      await _loadSession();
      await _loadData();
      _refreshTimer ??= Timer.periodic(
        const Duration(seconds: 30),
        (_) => _loadData(silent: true),
      );
      unawaited(_useGeolocation(saveAsSelected: false, silentErrors: true));
    } catch (error) {
      if (!mounted) return;
      setState(() => _globalError = error.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadSession() async {
    final session = await _api.getSession();
    if (!mounted) return;
    setState(() {
      _session = session;
      if (session.user != null) {
        _authNameController.text = session.user!.displayName;
        _authEmailController.text = session.user!.email;
      }
    });
  }

  Future<void> _loadData({bool silent = false}) async {
    try {
      final results = await Future.wait<dynamic>([
        _api.getLocations(),
        _api.getVisits(),
        _api.getFeedback(),
        _api.getComments(),
        _api.getPhotos(),
        _api.getRecommendations(),
        _api.getAnalytics(),
      ]);

      if (!mounted) return;
      setState(() {
        _locations = results[0] as List<LocationItem>;
        _visits = results[1] as List<VisitItem>;
        _feedback = results[2] as List<FeedbackItem>;
        _comments = results[3] as List<CommentItem>;
        _photos = results[4] as List<PhotoItem>;
        _recommendations = results[5] as List<LocationItem>;
        _analytics = results[6] as AnalyticsItem;
        _syncLocationSelections();
        if (_globalError.isNotEmpty) {
          _globalError = '';
        }
      });
    } catch (error) {
      if (!silent && mounted) {
        setState(() => _globalError = error.toString());
      }
    }
  }

  void _syncLocationSelections() {
    if (_locations.isEmpty) {
      _selectedLocationId = null;
      _selectedFeedbackLocationId = null;
      _selectedPhotoLocationId = null;
      _selectedDirectionsLocationId = null;
      return;
    }

    int fallback = _nearest?.id ?? _locations.first.id;
    bool exists(int? value) => _locations.any((item) => item.id == value);

    _selectedLocationId =
        exists(_selectedLocationId) ? _selectedLocationId : fallback;
    _selectedFeedbackLocationId = exists(_selectedFeedbackLocationId)
        ? _selectedFeedbackLocationId
        : fallback;
    _selectedPhotoLocationId =
        exists(_selectedPhotoLocationId) ? _selectedPhotoLocationId : fallback;
    _selectedDirectionsLocationId = exists(_selectedDirectionsLocationId)
        ? _selectedDirectionsLocationId
        : fallback;
  }

  List<LocationItem> get _visibleLocations {
    if (_selectedRegion == 'All') return _locations;
    return _locations.where((item) => item.region == _selectedRegion).toList();
  }

  LocationItem? _findLocationById(int? id) {
    if (id == null) {
      return null;
    }
    for (final location in _locations) {
      if (location.id == id) {
        return location;
      }
    }
    return null;
  }

  Color _alpha(Color color, double alpha) => color.withValues(alpha: alpha);

  LocationItem? get _currentDestination {
    if (_locations.isEmpty || _selectedDirectionsLocationId == null) {
      return _locations.isEmpty ? null : _locations.first;
    }
    return _locations.firstWhere(
      (item) => item.id == _selectedDirectionsLocationId,
      orElse: () => _locations.first,
    );
  }

  Future<void> _handleManualLogin() async {
    final email = _authEmailController.text.trim();
    final password = _authPasswordController.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() => _authStatus = 'Please enter email and password.');
      return;
    }

    setState(() => _authStatus = 'Logging in...');
    try {
      final auth = await _api.loginManual(email: email, password: password);
      if (!mounted) return;
      setState(() {
        _session = SessionStateModel(
          authenticated: auth.authenticated,
          user: auth.user,
        );
        _authStatus = 'Logged in successfully.';
        _authPasswordController.clear();
      });
      await _loadData();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _authStatus = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _handleRegister() async {
    final name = _authNameController.text.trim();
    final email = _authEmailController.text.trim();
    final password = _authPasswordController.text;

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      setState(() => _authStatus = 'Please fill in all fields.');
      return;
    }

    if (password.length < 6) {
      setState(() => _authStatus = 'Password must be at least 6 characters.');
      return;
    }

    setState(() => _authStatus = 'Creating account...');
    try {
      final auth = await _api.register(
        displayName: name,
        email: email,
        password: password,
      );
      if (!mounted) return;
      setState(() {
        _session = SessionStateModel(
          authenticated: auth.authenticated,
          user: auth.user,
        );
        _authStatus = 'Account created!';
        _authNameController.clear();
        _authEmailController.clear();
        _authPasswordController.clear();
      });
      await _loadData();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _authStatus = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _handleLogout() async {
    setState(() => _authStatus = 'Signing out...');
    try {
      await _api.logout();
      if (!mounted) return;
      setState(() {
        _session = const SessionStateModel(authenticated: false);
        _authStatus = 'Logged out.';
        _authNameController.clear();
        _authEmailController.clear();
        _authPasswordController.clear();
      });
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (context) => AuthPage(
            homeEnableBoot: widget.enableBoot,
            homeEnableRemoteTiles: widget.enableRemoteTiles,
          ),
        ),
        (route) => false,
      );
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _authStatus = error.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<void> _saveVisit() async {
    if (_selectedCoords == null) {
      setState(
        () => _visitStatus =
            'Pick a location on the map or use your current location first.',
      );
      return;
    }

    setState(() => _visitStatus = 'Saving pin...');
    try {
      await _api.createVisit(
        note: _visitNoteController.text,
        latitude: _selectedCoords!.latitude,
        longitude: _selectedCoords!.longitude,
        locationId: _selectedLocationId,
        customPlaceName: _customPlaceNameController.text,
      );
      _visitNoteController.clear();
      _customPlaceNameController.clear();
      if (!mounted) return;
      setState(() {
        _selectedCoords = null;
        _visitStatus = 'Visit pin saved successfully.';
      });
      await _loadData();
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _visitStatus = error.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<void> _submitFeedback() async {
    if (_selectedRating == 0) {
      setState(() => _feedbackStatus = 'Choose a rating first.');
      return;
    }

    setState(() => _feedbackStatus = 'Submitting feedback...');
    try {
      await _api.createFeedback(
        locationId: _selectedFeedbackLocationId,
        rating: _selectedRating,
        message: _feedbackMessageController.text,
      );
      _feedbackMessageController.clear();
      if (!mounted) return;
      setState(() {
        _selectedRating = 0;
        _feedbackStatus = 'Feedback submitted.';
      });
      await _loadData();
    } catch (error) {
      if (!mounted) return;
      setState(
        () =>
            _feedbackStatus = error.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<void> _submitComment() async {
    setState(() => _commentStatus = 'Posting comment...');
    try {
      await _api.createComment(comment: _commentMessageController.text);
      _commentMessageController.clear();
      if (!mounted) return;
      setState(() => _commentStatus = 'Comment posted.');
      await _loadData();
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _commentStatus = error.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<void> _pickPhoto() async {
    final images = await _imagePicker.pickMultiImage(
      imageQuality: 88,
      maxWidth: 1800,
    );
    if (!mounted || images.isEmpty) return;
    setState(() {
      _selectedImageFiles = images;
      _photoStatus =
          '${images.length} photo${images.length == 1 ? '' : 's'} selected.';
    });
  }

  Future<void> _submitPhoto() async {
    if (_selectedImageFiles.isEmpty || _selectedPhotoLocationId == null) {
      setState(() => _photoStatus = 'Choose one or more image files first.');
      return;
    }

    final selectedFiles = List<XFile>.from(_selectedImageFiles);
    setState(
      () => _photoStatus =
          'Uploading ${selectedFiles.length} photo${selectedFiles.length == 1 ? '' : 's'}...',
    );
    try {
      for (var index = 0; index < selectedFiles.length; index++) {
        final imageFile = selectedFiles[index];
        if (mounted) {
          setState(
            () => _photoStatus =
                'Uploading photo ${index + 1} of ${selectedFiles.length}...',
          );
        }

        final bytes = await imageFile.readAsBytes();
        final extension = imageFile.name.toLowerCase();
        final mimeType = extension.endsWith('.png')
            ? 'image/png'
            : extension.endsWith('.webp')
                ? 'image/webp'
                : 'image/jpeg';
        final imageData = 'data:$mimeType;base64,${base64Encode(bytes)}';
        await _api.createPhoto(
          locationId: _selectedPhotoLocationId!,
          caption: _photoCaptionController.text,
          imageData: imageData,
          fileName: imageFile.name,
        );
      }

      _photoCaptionController.clear();
      if (!mounted) return;
      setState(() {
        _selectedImageFiles = const [];
        _photoStatus =
            '${selectedFiles.length} photo${selectedFiles.length == 1 ? '' : 's'} uploaded.';
      });
      await _loadData();
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _photoStatus = error.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<void> _useGeolocation({
    required bool saveAsSelected,
    bool silentErrors = false,
  }) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw ApiException('Location services are disabled on this device.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw ApiException('Location access was blocked.');
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      final coords = LatLng(position.latitude, position.longitude);
      final nearest = await _api.getNearest(
        position.latitude,
        position.longitude,
      );
      if (!mounted) return;
      setState(() {
        _currentCoords = coords;
        _nearest = nearest;
        _selectedLocationId = nearest.id;
        _selectedFeedbackLocationId = nearest.id;
        _selectedPhotoLocationId = nearest.id;
        _selectedDirectionsLocationId = nearest.id;
        if (saveAsSelected) {
          _selectedCoords = coords;
          _visitStatus = 'Current location loaded into the visit form.';
        }
      });
      _mapController.move(coords, 11);
    } catch (error) {
      if (!silentErrors && mounted) {
        setState(
          () => _globalError = error.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _openDirections() async {
    final destination = _currentDestination;
    if (destination == null) return;
    final params = {
      'api': '1',
      'destination': '${destination.latitude},${destination.longitude}',
      'travelmode': _travelMode,
      if (_currentCoords != null)
        'origin': '${_currentCoords!.latitude},${_currentCoords!.longitude}',
    };
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/',
    ).replace(queryParameters: params);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  String _formatDate(String value) {
    try {
      return DateFormat(
        'MMM d, y • h:mm a',
      ).format(DateTime.parse(value).toLocal());
    } catch (_) {
      return value;
    }
  }

  String _photoUrl(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final base = ApiService.baseUrl.endsWith('/')
        ? ApiService.baseUrl.substring(0, ApiService.baseUrl.length - 1)
        : ApiService.baseUrl;
    return '$base$path';
  }

  void _changeRegion(String region) {
    setState(() => _selectedRegion = region);
    final view = _regionViews[region] ?? _regionViews['All']!;
    _mapController.move(view.center, view.zoom);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF8F3E7), Color(0xFFEEF4F2), Color(0xFFF6EFE5)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 1024;
              final pageWidth = constraints.maxWidth > 1280
                  ? 1280.0
                  : constraints.maxWidth - 24;

              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: SizedBox(
                    width: pageWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildTopBar(theme, wide),
                        const SizedBox(height: 24),
                        wide ? _buildHeroWide(theme) : _buildHeroNarrow(theme),
                        const SizedBox(height: 20),
                        if (_globalError.isNotEmpty)
                          _buildErrorBanner(_globalError),
                        _buildContent(theme, wide),
                        if (_loading)
                          const Padding(
                            padding: EdgeInsets.only(top: 24),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(ThemeData theme, bool wide) {
    final content = [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(
                colors: [AppPalette.accent, AppPalette.rose],
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x2217313D),
                  blurRadius: 30,
                  offset: Offset(0, 16),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: const Text(
              'TG',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _eyebrow('Philippines-wide public tourism system'),
              Text('Tourism Guide PH', style: theme.textTheme.titleLarge),
            ],
          ),
        ],
      ),
      _pillButton(label: 'Install App', onPressed: () {}),
    ];

    return wide
        ? Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: content,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [content[0], const SizedBox(height: 16), content[1]],
          );
  }

  Widget _buildHeroWide(ThemeData theme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 5, child: _buildHeroCopy(theme)),
        const SizedBox(width: 16),
        Expanded(flex: 4, child: _buildHeroPanel(theme)),
      ],
    );
  }

  Widget _buildHeroNarrow(ThemeData theme) {
    return Column(
      children: [
        _buildHeroCopy(theme),
        const SizedBox(height: 16),
        _buildHeroPanel(theme),
      ],
    );
  }

  Widget _buildHeroCopy(ThemeData theme) {
    final totals = _analytics?.totals;
    return _glassCard(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Smart travel, social sign-in, route planning, and tourist-generated media'
                .toUpperCase(),
            style: const TextStyle(
              color: AppPalette.accentStrong,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.4,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Text(
              'Explore the Philippines, get directions, pin your trip, and share real travel moments.',
              style: theme.textTheme.headlineLarge?.copyWith(fontSize: 58),
            ),
          ),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Text(
              'Travelers can browse featured spots nationwide, sign in with email access, pin visited locations, upload photos, leave ratings, and help other tourists with comments and recommendations.',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: AppPalette.muted,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 16,
            runSpacing: 12,
            children: [
              _gradientButton(
                label: 'Find My Location',
                onPressed: () => _useGeolocation(saveAsSelected: false),
              ),
              _secondaryButton(
                label: 'Pin My Current Spot',
                onPressed: () => _useGeolocation(saveAsSelected: true),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              _statCard(
                'Tourist spots',
                '${totals?.locations ?? _locations.length}',
              ),
              _statCard('User pins', '${totals?.pins ?? _visits.length}'),
              _statCard(
                'Average rating',
                totals?.averageRating.toStringAsFixed(1) ?? '0.0',
              ),
              _statCard('Photo uploads', '${totals?.photos ?? _photos.length}'),
              _statCard('Signed-in travelers', '${totals?.users ?? 0}'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeroPanel(ThemeData theme) {
    return _glassCard(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildAuthCard(theme),
          const SizedBox(height: 18),
          _buildNearestCard(theme),
          const SizedBox(height: 18),
          _buildRecommendationPreview(theme),
        ],
      ),
    );
  }

  Widget _buildAuthCard(ThemeData theme) {
    if (_session.authenticated) {
      return _softCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionHeading('Account access', 'Signed in traveler'),
            const SizedBox(height: 10),
            _innerPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _alpha(AppPalette.accent, 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Signed In',
                      style: TextStyle(
                        color: AppPalette.accentStrong,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Welcome back, ${_session.user?.displayName ?? 'Traveler'}. You can post pins, ratings, comments, and photos.',
                    style: const TextStyle(
                      color: AppPalette.muted,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _secondaryButton(
              label: 'Log Out',
              onPressed: _handleLogout,
              fullWidth: true,
            ),
            if (_authStatus.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(_authStatus,
                  style: const TextStyle(color: AppPalette.muted)),
            ],
          ],
        ),
      );
    }

    return _softCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading('Account access', 'Hybrid authentication'),
          const SizedBox(height: 10),
          _innerPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _alpha(AppPalette.accent, 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _session.authenticated ? 'Signed In' : 'Guest Mode',
                    style: const TextStyle(
                      color: AppPalette.accentStrong,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _session.authenticated
                      ? 'Welcome back, ${_session.user?.displayName ?? 'Traveler'}. You can post pins, ratings, comments, and photos.'
                      : 'Browse freely, then sign in to post pins, feedback, comments, and photos.',
                  style: const TextStyle(color: AppPalette.muted, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          // Manual registration/login form
          _labeledField(
            'Display name',
            TextField(
              controller: _authNameController,
              decoration: _inputDecoration('e.g. Maria Santos'),
            ),
          ),
          const SizedBox(height: 14),
          _labeledField(
            'Email',
            TextField(
              controller: _authEmailController,
              decoration: _inputDecoration('e.g. maria@example.com'),
              keyboardType: TextInputType.emailAddress,
            ),
          ),
          const SizedBox(height: 14),
          _labeledField(
            'Password',
            TextField(
              controller: _authPasswordController,
              decoration: _inputDecoration('At least 6 characters'),
              obscureText: true,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _secondaryButton(
                  label: 'Log In',
                  onPressed: _session.authenticated ? null : _handleManualLogin,
                  fullWidth: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _gradientButton(
                  label: 'Create Account',
                  onPressed: _session.authenticated ? null : _handleRegister,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_session.authenticated)
            _secondaryButton(
              label: 'Log Out',
              onPressed: _handleLogout,
              fullWidth: true,
            ),
          if (_authStatus.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(_authStatus, style: const TextStyle(color: AppPalette.muted)),
          ],
        ],
      ),
    );
  }

  Widget _buildNearestCard(ThemeData theme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x2EFFB15C), Color(0x140A7B83)],
        ),
        border: Border.all(color: AppPalette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _eyebrow('Nearest tourist spot'),
          const SizedBox(height: 10),
          Text(
            _nearest?.name ?? 'Waiting for GPS permission',
            style: theme.textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            _nearest == null
                ? 'Enable location access to discover the closest featured destination.'
                : '${_nearest!.city}, ${_nearest!.province} • ${_nearest!.distanceKm?.toStringAsFixed(2) ?? '--'} km away',
            style: const TextStyle(color: AppPalette.muted, height: 1.55),
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendationPreview(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Top picks right now', style: theme.textTheme.titleLarge),
            const Text(
              'Live ranking',
              style: TextStyle(color: AppPalette.muted, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Column(
          children: _recommendations
              .take(3)
              .map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _innerPanel(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppPalette.ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${item.city}, ${item.province}',
                                style: const TextStyle(color: AppPalette.muted),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${item.score.toStringAsFixed(1)} pts',
                          style: const TextStyle(
                            color: AppPalette.accentStrong,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        ),
      ],
    );
  }

  Widget _buildContent(ThemeData theme, bool wide) {
    return Column(
      children: [
        _buildMapSection(theme),
        const SizedBox(height: 16),
        wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildRecommendationsSection(theme)),
                  const SizedBox(width: 16),
                  Expanded(child: _buildAnalyticsSection(theme)),
                ],
              )
            : Column(
                children: [
                  _buildRecommendationsSection(theme),
                  const SizedBox(height: 16),
                  _buildAnalyticsSection(theme),
                ],
              ),
        const SizedBox(height: 16),
        wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildFeedbackSection(theme)),
                  const SizedBox(width: 16),
                  Expanded(child: _buildCommentsSection(theme)),
                ],
              )
            : Column(
                children: [
                  _buildFeedbackSection(theme),
                  const SizedBox(height: 16),
                  _buildCommentsSection(theme),
                ],
              ),
        const SizedBox(height: 16),
        _buildPhotosSection(theme),
        const SizedBox(height: 16),
        _buildPwaSection(theme, wide),
      ],
    );
  }

  Widget _buildMapSection(ThemeData theme) {
    final regionOptions = const ['All', 'Luzon', 'Visayas', 'Mindanao'];
    final mapView = _regionViews[_selectedRegion] ?? _regionViews['All']!;

    return _mainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 16,
            alignment: WrapAlignment.spaceBetween,
            children: [
              SizedBox(
                width: 520,
                child: _sectionHeading(
                  'Interactive map',
                  'Nationwide map with pins, filters, and route directions',
                ),
              ),
              SizedBox(
                width: 220,
                child: _dropdownField<String>(
                  label: 'Region',
                  value: _selectedRegion,
                  items: regionOptions,
                  itemLabel: (item) => item == 'All' ? 'All Philippines' : item,
                  onChanged: (value) {
                    if (value != null) {
                      _changeRegion(value);
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Click any point on the map to prepare a visit pin. Featured destinations and tourist pins are shown together.',
            style: TextStyle(color: AppPalette.muted),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: SizedBox(
              height: 500,
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: mapView.center,
                  initialZoom: mapView.zoom,
                  onTap: (_, point) {
                    setState(() {
                      _selectedCoords = point;
                      _visitStatus =
                          'Click saved. Complete the form to pin this visit.';
                    });
                  },
                ),
                children: [
                  if (widget.enableRemoteTiles)
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'tourism_guide_ph_flutter',
                    ),
                  MarkerLayer(
                    markers: [
                      ..._visibleLocations.map(
                        (location) => Marker(
                          point: LatLng(location.latitude, location.longitude),
                          width: 130,
                          height: 54,
                          child: Tooltip(
                            message: location.name,
                            child: Column(
                              children: [
                                Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AppPalette.sun,
                                    border: Border.all(
                                      color: AppPalette.accentStrong,
                                      width: 2,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _alpha(Colors.white, 0.92),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    location.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      ..._visits.where((visit) {
                        if (_selectedRegion == 'All') return true;
                        final location = _findLocationById(
                          visit.locationId,
                        );
                        return location?.region == _selectedRegion ||
                            location == null;
                      }).map((visit) {
                        final location = _findLocationById(
                          visit.locationId,
                        );
                        final label = location?.name ??
                            (visit.customPlaceName.isNotEmpty
                                ? visit.customPlaceName
                                : 'Traveler pin');
                        return Marker(
                          point: LatLng(visit.latitude, visit.longitude),
                          width: 120,
                          height: 48,
                          child: Tooltip(
                            message: '$label\n${visit.visitorName}',
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.location_on,
                                  color: AppPalette.rose,
                                  size: 28,
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _alpha(Colors.white, 0.92),
                                    borderRadius: BorderRadius.circular(
                                      999,
                                    ),
                                  ),
                                  child: Text(
                                    label,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      if (_currentCoords != null)
                        Marker(
                          point: _currentCoords!,
                          width: 42,
                          height: 42,
                          child: const Icon(
                            Icons.my_location,
                            color: AppPalette.accent,
                            size: 32,
                          ),
                        ),
                      if (_selectedCoords != null)
                        Marker(
                          point: _selectedCoords!,
                          width: 42,
                          height: 42,
                          child: const Icon(
                            Icons.add_location_alt,
                            color: AppPalette.accentStrong,
                            size: 32,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              SizedBox(
                width: 280,
                child: _dropdownField<int>(
                  label: 'Route destination',
                  value: _selectedDirectionsLocationId,
                  items: _locations.map((item) => item.id).toList(),
                  itemLabel: (id) =>
                      _locations.firstWhere((item) => item.id == id).name,
                  onChanged: (value) =>
                      setState(() => _selectedDirectionsLocationId = value),
                ),
              ),
              SizedBox(
                width: 220,
                child: _dropdownField<String>(
                  label: 'Travel mode',
                  value: _travelMode,
                  items: const ['driving', 'walking', 'transit'],
                  itemLabel: (item) =>
                      '${item[0].toUpperCase()}${item.substring(1)}',
                  onChanged: (value) =>
                      setState(() => _travelMode = value ?? 'driving'),
                ),
              ),
              _secondaryButton(
                label: 'Open Route in Google Maps',
                onPressed: _openDirections,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              SizedBox(
                width: 360,
                child: _dropdownField<int>(
                  label: 'Nearest destination',
                  value: _selectedLocationId,
                  items: _locations.map((item) => item.id).toList(),
                  itemLabel: (id) =>
                      _locations.firstWhere((item) => item.id == id).name,
                  onChanged: (value) =>
                      setState(() => _selectedLocationId = value),
                ),
              ),
              SizedBox(
                width: 360,
                child: _labeledField(
                  'Custom place name',
                  TextField(
                    controller: _customPlaceNameController,
                    decoration: _inputDecoration(
                      'Optional if your pin is not in the featured list',
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 760,
                child: _labeledField(
                  'Visit note',
                  TextField(
                    controller: _visitNoteController,
                    maxLines: 4,
                    decoration: _inputDecoration(
                      'Short note about your visit, trip tip, or what you experienced',
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 360,
                child: _labeledField(
                  'Latitude',
                  TextField(
                    readOnly: true,
                    controller: TextEditingController(
                      text: _selectedCoords?.latitude.toStringAsFixed(6) ?? '',
                    ),
                    decoration: _inputDecoration(''),
                  ),
                ),
              ),
              SizedBox(
                width: 360,
                child: _labeledField(
                  'Longitude',
                  TextField(
                    readOnly: true,
                    controller: TextEditingController(
                      text: _selectedCoords?.longitude.toStringAsFixed(6) ?? '',
                    ),
                    decoration: _inputDecoration(''),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 16,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _gradientButton(
                label: 'Save Visit Pin',
                onPressed: _session.authenticated ? _saveVisit : null,
              ),
              if (!_session.authenticated)
                const Text(
                  'Sign in first to save visit pins.',
                  style: TextStyle(color: AppPalette.muted),
                ),
              if (_visitStatus.isNotEmpty)
                Text(
                  _visitStatus,
                  style: const TextStyle(color: AppPalette.muted),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendationsSection(ThemeData theme) {
    return _mainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading('Recommendations', 'Smart destination ranking'),
          const SizedBox(height: 18),
          if (_recommendations.isEmpty)
            _emptyCard(
              'Recommendations will appear here once the backend responds.',
            )
          else
            Column(
              children: _recommendations
                  .map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _innerPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: AppPalette.ink,
                                    ),
                                  ),
                                ),
                                Text(
                                  item.score.toStringAsFixed(1),
                                  style: const TextStyle(
                                    color: AppPalette.accentStrong,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${item.city}, ${item.province} • ${item.region}',
                              style: const TextStyle(color: AppPalette.muted),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              item.description,
                              style: const TextStyle(
                                color: AppPalette.ink,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children:
                                  item.tags.map((tag) => _tag(tag)).toList(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildAnalyticsSection(ThemeData theme) {
    final analytics = _analytics;
    final visitsByRegion = analytics?.visitsByRegion ??
        const {'Luzon': 0, 'Visayas': 0, 'Mindanao': 0};
    final ratingsBreakdown = analytics?.ratingsBreakdown ??
        const {'1': 0, '2': 0, '3': 0, '4': 0, '5': 0};

    return _mainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading('Analytics', 'Visitor insights for reports'),
          const SizedBox(height: 18),
          _innerPanel(
            child: SizedBox(
              height: 260,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  gridData: const FlGridData(show: false),
                  titlesData: FlTitlesData(
                    leftTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, _) {
                          const labels = ['Luzon', 'Visayas', 'Mindanao'];
                          final index = value.toInt();
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              index >= 0 && index < labels.length
                                  ? labels[index]
                                  : '',
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  barGroups: [
                    BarChartGroupData(
                      x: 0,
                      barRods: [
                        BarChartRodData(
                          toY: (visitsByRegion['Luzon'] ?? 0).toDouble(),
                          color: AppPalette.accent,
                        ),
                      ],
                    ),
                    BarChartGroupData(
                      x: 1,
                      barRods: [
                        BarChartRodData(
                          toY: (visitsByRegion['Visayas'] ?? 0).toDouble(),
                          color: AppPalette.sun,
                        ),
                      ],
                    ),
                    BarChartGroupData(
                      x: 2,
                      barRods: [
                        BarChartRodData(
                          toY: (visitsByRegion['Mindanao'] ?? 0).toDouble(),
                          color: AppPalette.rose,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _innerPanel(
            child: SizedBox(
              height: 260,
              child: PieChart(
                PieChartData(
                  centerSpaceRadius: 38,
                  sectionsSpace: 2,
                  sections: [
                    PieChartSectionData(
                      value: (ratingsBreakdown['1'] ?? 0).toDouble(),
                      color: AppPalette.rose,
                      title: '1★',
                    ),
                    PieChartSectionData(
                      value: (ratingsBreakdown['2'] ?? 0).toDouble(),
                      color: const Color(0xFFE88D62),
                      title: '2★',
                    ),
                    PieChartSectionData(
                      value: (ratingsBreakdown['3'] ?? 0).toDouble(),
                      color: const Color(0xFFF3BF67),
                      title: '3★',
                    ),
                    PieChartSectionData(
                      value: (ratingsBreakdown['4'] ?? 0).toDouble(),
                      color: const Color(0xFF8EC8C1),
                      title: '4★',
                    ),
                    PieChartSectionData(
                      value: (ratingsBreakdown['5'] ?? 0).toDouble(),
                      color: AppPalette.accent,
                      title: '5★',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeedbackSection(ThemeData theme) {
    return _mainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading('Feedback', 'Star ratings from travelers'),
          const SizedBox(height: 18),
          _dropdownField<int>(
            label: 'Location',
            value: _selectedFeedbackLocationId,
            items: _locations.map((item) => item.id).toList(),
            itemLabel: (id) =>
                _locations.firstWhere((item) => item.id == id).name,
            onChanged: (value) =>
                setState(() => _selectedFeedbackLocationId = value),
          ),
          const SizedBox(height: 14),
          const Text('Rating', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: List.generate(5, (index) {
              final value = index + 1;
              final active = value <= _selectedRating;
              return InkWell(
                onTap: () => setState(() => _selectedRating = value),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: active ? AppPalette.sun : AppPalette.line,
                    ),
                    color: active
                        ? _alpha(AppPalette.sun, 0.3)
                        : _alpha(Colors.white, 0.78),
                  ),
                  child: const Text('★', style: TextStyle(fontSize: 24)),
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          Text(
            'Selected rating: $_selectedRating star${_selectedRating == 1 ? '' : 's'}',
            style: const TextStyle(color: AppPalette.muted),
          ),
          const SizedBox(height: 14),
          _labeledField(
            'Share your experience',
            TextField(
              controller: _feedbackMessageController,
              maxLines: 4,
              decoration: _inputDecoration(
                'What did you enjoy, and what should future tourists know?',
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [
              _gradientButton(
                label: 'Submit Feedback',
                onPressed: _session.authenticated ? _submitFeedback : null,
              ),
              if (!_session.authenticated)
                const Text(
                  'Sign in first to submit feedback.',
                  style: TextStyle(color: AppPalette.muted),
                ),
              if (_feedbackStatus.isNotEmpty)
                Text(
                  _feedbackStatus,
                  style: const TextStyle(color: AppPalette.muted),
                ),
            ],
          ),
          const SizedBox(height: 18),
          if (_feedback.isEmpty)
            _emptyCard('Traveler feedback will appear here.')
          else
            Column(
              children: _feedback
                  .take(6)
                  .map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _innerPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppPalette.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${item.locationName} • ${item.rating}★',
                              style: const TextStyle(color: AppPalette.muted),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              item.message,
                              style: const TextStyle(
                                color: AppPalette.ink,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _formatDate(item.createdAt),
                              style: const TextStyle(color: AppPalette.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildCommentsSection(ThemeData theme) {
    return _mainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading('Community', 'Live comments feed'),
          const SizedBox(height: 18),
          _labeledField(
            'Comment',
            TextField(
              controller: _commentMessageController,
              maxLines: 4,
              decoration: _inputDecoration(
                'Ask for tips, share updates, or help another traveler',
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [
              _secondaryButton(
                label: 'Post Comment',
                onPressed: _session.authenticated ? _submitComment : null,
              ),
              if (!_session.authenticated)
                const Text(
                  'Sign in first to post comments.',
                  style: TextStyle(color: AppPalette.muted),
                ),
              if (_commentStatus.isNotEmpty)
                Text(
                  _commentStatus,
                  style: const TextStyle(color: AppPalette.muted),
                ),
            ],
          ),
          const SizedBox(height: 18),
          if (_comments.isEmpty)
            _emptyCard('Comments will appear here.')
          else
            Column(
              children: _comments
                  .map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _innerPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppPalette.ink,
                              ),
                            ),
                            if ((item.provider ?? '').isNotEmpty) ...[
                              const SizedBox(height: 10),
                              _tag('Manual'),
                            ],
                            const SizedBox(height: 10),
                            Text(
                              item.comment,
                              style: const TextStyle(
                                color: AppPalette.ink,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _formatDate(item.createdAt),
                              style: const TextStyle(color: AppPalette.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildPhotosSection(ThemeData theme) {
    return _mainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading(
            'Tourist media',
            'Upload travel photos and build a live visual gallery',
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              SizedBox(
                width: 360,
                child: _dropdownField<int>(
                  label: 'Location',
                  value: _selectedPhotoLocationId,
                  items: _locations.map((item) => item.id).toList(),
                  itemLabel: (id) =>
                      _locations.firstWhere((item) => item.id == id).name,
                  onChanged: (value) =>
                      setState(() => _selectedPhotoLocationId = value),
                ),
              ),
              SizedBox(
                width: 360,
                child: _labeledField(
                  'Photo file',
                  InkWell(
                    onTap: _session.authenticated ? _pickPhoto : null,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 18,
                      ),
                      decoration: BoxDecoration(
                        color: _alpha(Colors.white, 0.92),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppPalette.line),
                      ),
                      child: Text(
                        _selectedImageFiles.isEmpty
                            ? 'Choose images (PNG, JPG, WEBP)'
                            : '${_selectedImageFiles.length} selected: ${_selectedImageFiles.take(3).map((file) => file.name).join(', ')}${_selectedImageFiles.length > 3 ? '...' : ''}',
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 760,
                child: _labeledField(
                  'Caption',
                  TextField(
                    controller: _photoCaptionController,
                    maxLines: 4,
                    decoration: _inputDecoration(
                      'What made this place memorable?',
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [
              _gradientButton(
                label: _selectedImageFiles.length <= 1
                    ? 'Upload Tourist Photo'
                    : 'Upload Tourist Photos',
                onPressed: _session.authenticated ? _submitPhoto : null,
              ),
              if (!_session.authenticated)
                const Text(
                  'Sign in first to upload photos.',
                  style: TextStyle(color: AppPalette.muted),
                ),
              if (_photoStatus.isNotEmpty)
                Text(
                  _photoStatus,
                  style: const TextStyle(color: AppPalette.muted),
                ),
            ],
          ),
          const SizedBox(height: 18),
          _photos.isEmpty
              ? _emptyCard(
                  'No uploads yet. Be the first traveler to share a photo.',
                )
              : Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: _photos
                      .map(
                        (photo) =>
                            SizedBox(width: 280, child: _photoCard(photo)),
                      )
                      .toList(),
                ),
        ],
      ),
    );
  }

  Widget _buildPwaSection(ThemeData theme, bool wide) {
    final cards = [
      _pwaCard(
        'Installable app',
        'The original app shell behavior maps cleanly to Flutter web and mobile builds for repeat use.',
      ),
      _pwaCard(
        'Online deployment',
        'The new stack is ready to run with a Flutter frontend and a FastAPI service behind it.',
      ),
      _pwaCard(
        'Social growth',
        'User accounts, photo uploads, pins, ratings, and comments still support a community-driven tourism platform.',
      ),
    ];

    return _mainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading(
            'Deployment and PWA',
            'Ready for installable use and cloud deployment',
          ),
          const SizedBox(height: 18),
          wide
              ? Row(
                  children: [
                    for (int i = 0; i < cards.length; i++) ...[
                      Expanded(child: cards[i]),
                      if (i < cards.length - 1) const SizedBox(width: 16),
                    ],
                  ],
                )
              : Column(
                  children: [
                    for (int i = 0; i < cards.length; i++) ...[
                      cards[i],
                      if (i < cards.length - 1) const SizedBox(height: 16),
                    ],
                  ],
                ),
        ],
      ),
    );
  }

  Widget _mainCard({required Widget child}) {
    return _glassCard(padding: const EdgeInsets.all(24), child: child);
  }

  Widget _glassCard({required Widget child, required EdgeInsets padding}) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppPalette.paper,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: const Color(0xB2FFFFFF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F17313D),
            blurRadius: 50,
            offset: Offset(0, 20),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _softCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppPalette.paper,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _alpha(Colors.white, 0.7)),
      ),
      child: child,
    );
  }

  Widget _innerPanel({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _alpha(Colors.white, 0.68),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppPalette.line),
      ),
      child: child,
    );
  }

  Widget _statCard(String label, String value) {
    return Container(
      width: 160,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppPalette.paper,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _alpha(Colors.white, 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppPalette.muted, fontSize: 13),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              color: AppPalette.ink,
              fontSize: 32,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeading(String tag, String title) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _eyebrow(tag),
        const SizedBox(height: 2),
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.headlineMedium?.copyWith(fontSize: 34),
        ),
      ],
    );
  }

  Widget _eyebrow(String text) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        color: AppPalette.muted,
        fontSize: 11,
        letterSpacing: 1.4,
      ),
    );
  }

  Widget _tag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: _alpha(AppPalette.accent, 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: const TextStyle(color: AppPalette.accentStrong, fontSize: 12),
      ),
    );
  }

  Widget _emptyCard(String text) {
    return _innerPanel(
      child: SizedBox(
        height: 150,
        child: Center(
          child: Text(text, style: const TextStyle(color: AppPalette.muted)),
        ),
      ),
    );
  }

  Widget _photoCard(PhotoItem photo) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: _alpha(Colors.white, 0.68),
          border: Border.all(color: AppPalette.line),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              height: 220,
              child: Image.network(
                _photoUrl(photo.url),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: AppPalette.accentSoft,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.photo,
                    size: 40,
                    color: AppPalette.accentStrong,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    photo.locationName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppPalette.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    photo.caption.isEmpty
                        ? 'Traveler shared a new moment from this destination.'
                        : photo.caption,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${photo.uploaderName} • ${_formatDate(photo.createdAt)}',
                    style: const TextStyle(color: AppPalette.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pwaCard(String title, String copy) {
    return _softCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            copy,
            style: const TextStyle(color: AppPalette.muted, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _labeledField(String label, Widget child) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }

  Widget _dropdownField<T>({
    required String label,
    required T? value,
    required List<T> items,
    required String Function(T item) itemLabel,
    required void Function(T? value) onChanged,
  }) {
    final safeValue = items.contains(value) ? value : null;
    return _labeledField(
      label,
      DropdownButtonFormField<T>(
        initialValue: safeValue,
        isExpanded: true,
        decoration: _inputDecoration(''),
        items: items
            .map(
              (item) => DropdownMenuItem<T>(
                value: item,
                child: Text(itemLabel(item)),
              ),
            )
            .toList(),
        onChanged: items.isEmpty ? null : onChanged,
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint.isEmpty ? null : hint,
      filled: true,
      fillColor: _alpha(Colors.white, 0.92),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppPalette.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppPalette.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppPalette.accent),
      ),
    );
  }

  Widget _gradientButton({required String label, VoidCallback? onPressed}) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [AppPalette.accent, AppPalette.accentStrong],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x3D0A7B83),
            blurRadius: 34,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          shadowColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: Text(label),
      ),
    );
  }

  Widget _secondaryButton({
    required String label,
    VoidCallback? onPressed,
    bool fullWidth = false,
  }) {
    final button = OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppPalette.ink,
        side: const BorderSide(color: AppPalette.line),
        backgroundColor: _alpha(Colors.white, 0.78),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      child: Text(label),
    );
    if (fullWidth) {
      return SizedBox(width: double.infinity, child: button);
    }
    return button;
  }

  Widget _pillButton({required String label, required VoidCallback onPressed}) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppPalette.ink,
        backgroundColor: _alpha(Colors.white, 0.6),
        side: const BorderSide(color: AppPalette.line),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(letterSpacing: 1.3, fontSize: 11),
      ),
    );
  }

  Widget _buildErrorBanner(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0x1AD96851),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0x55D96851)),
        ),
        child: Text(text, style: const TextStyle(color: AppPalette.ink)),
      ),
    );
  }
}
