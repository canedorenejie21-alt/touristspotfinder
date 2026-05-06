class SessionUser {
  const SessionUser({
    required this.id,
    required this.displayName,
    required this.email,
    required this.provider,
    required this.initials,
    required this.createdAt,
  });

  final int id;
  final String displayName;
  final String email;
  final String provider;
  final String initials;
  final String createdAt;

  factory SessionUser.fromJson(Map<String, dynamic> json) => SessionUser(
    id: (json['id'] as num).toInt(),
    displayName: json['displayName'] as String? ?? '',
    email: json['email'] as String? ?? '',
    provider: json['provider'] as String? ?? '',
    initials: json['initials'] as String? ?? '',
    createdAt: json['createdAt'] as String? ?? '',
  );
}

class SessionStateModel {
  const SessionStateModel({required this.authenticated, this.user});

  final bool authenticated;
  final SessionUser? user;

  factory SessionStateModel.fromJson(Map<String, dynamic> json) =>
      SessionStateModel(
        authenticated: json['authenticated'] as bool? ?? false,
        user: json['user'] == null
            ? null
            : SessionUser.fromJson(
                Map<String, dynamic>.from(json['user'] as Map),
              ),
      );
}

class AuthResponse {
  const AuthResponse({
    required this.authenticated,
    required this.accessToken,
    this.user,
  });

  final bool authenticated;
  final String accessToken;
  final SessionUser? user;

  factory AuthResponse.fromJson(Map<String, dynamic> json) => AuthResponse(
    authenticated: json['authenticated'] as bool? ?? false,
    accessToken: json['accessToken'] as String? ?? '',
    user: json['user'] == null
        ? null
        : SessionUser.fromJson(Map<String, dynamic>.from(json['user'] as Map)),
  );
}

class LocationItem {
  const LocationItem({
    required this.id,
    required this.name,
    required this.region,
    required this.province,
    required this.city,
    required this.latitude,
    required this.longitude,
    required this.description,
    required this.tags,
    this.visitCount = 0,
    this.averageRating = 0,
    this.score = 0,
    this.distanceKm,
  });

  final int id;
  final String name;
  final String region;
  final String province;
  final String city;
  final double latitude;
  final double longitude;
  final String description;
  final List<String> tags;
  final int visitCount;
  final double averageRating;
  final double score;
  final double? distanceKm;

  factory LocationItem.fromJson(Map<String, dynamic> json) => LocationItem(
    id: (json['id'] as num).toInt(),
    name: json['name'] as String? ?? '',
    region: json['region'] as String? ?? 'All',
    province: json['province'] as String? ?? '',
    city: json['city'] as String? ?? '',
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    description: json['description'] as String? ?? '',
    tags: (json['tags'] as List<dynamic>? ?? const [])
        .map((item) => item.toString())
        .toList(),
    visitCount: (json['visitCount'] as num?)?.toInt() ?? 0,
    averageRating: (json['averageRating'] as num?)?.toDouble() ?? 0,
    score: (json['score'] as num?)?.toDouble() ?? 0,
    distanceKm: (json['distanceKm'] as num?)?.toDouble(),
  );
}

class VisitItem {
  const VisitItem({
    required this.id,
    required this.visitorName,
    required this.note,
    required this.latitude,
    required this.longitude,
    required this.locationId,
    required this.customPlaceName,
    required this.createdAt,
  });

  final int id;
  final String visitorName;
  final String note;
  final double latitude;
  final double longitude;
  final int? locationId;
  final String customPlaceName;
  final String createdAt;

  factory VisitItem.fromJson(Map<String, dynamic> json) => VisitItem(
    id: (json['id'] as num).toInt(),
    visitorName: json['visitorName'] as String? ?? '',
    note: json['note'] as String? ?? '',
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    locationId: (json['locationId'] as num?)?.toInt(),
    customPlaceName: json['customPlaceName'] as String? ?? '',
    createdAt: json['createdAt'] as String? ?? '',
  );
}

class FeedbackItem {
  const FeedbackItem({
    required this.id,
    required this.name,
    required this.message,
    required this.rating,
    required this.locationId,
    required this.locationName,
    required this.createdAt,
  });

  final int id;
  final String name;
  final String message;
  final int rating;
  final int? locationId;
  final String locationName;
  final String createdAt;

  factory FeedbackItem.fromJson(Map<String, dynamic> json) => FeedbackItem(
    id: (json['id'] as num).toInt(),
    name: json['name'] as String? ?? '',
    message: json['message'] as String? ?? '',
    rating: (json['rating'] as num?)?.toInt() ?? 0,
    locationId: (json['locationId'] as num?)?.toInt(),
    locationName: json['locationName'] as String? ?? 'General feedback',
    createdAt: json['createdAt'] as String? ?? '',
  );
}

class CommentItem {
  const CommentItem({
    required this.id,
    required this.name,
    required this.comment,
    required this.createdAt,
    this.provider,
  });

  final int id;
  final String name;
  final String comment;
  final String createdAt;
  final String? provider;

  factory CommentItem.fromJson(Map<String, dynamic> json) => CommentItem(
    id: (json['id'] as num).toInt(),
    name: json['name'] as String? ?? '',
    comment: json['comment'] as String? ?? '',
    createdAt: json['createdAt'] as String? ?? '',
    provider: json['provider'] as String?,
  );
}

class PhotoItem {
  const PhotoItem({
    required this.id,
    required this.userId,
    required this.locationId,
    required this.caption,
    required this.url,
    required this.createdAt,
    required this.locationName,
    required this.uploaderName,
  });

  final int id;
  final int userId;
  final int locationId;
  final String caption;
  final String url;
  final String createdAt;
  final String locationName;
  final String uploaderName;

  factory PhotoItem.fromJson(Map<String, dynamic> json) => PhotoItem(
    id: (json['id'] as num).toInt(),
    userId: (json['userId'] as num?)?.toInt() ?? 0,
    locationId: (json['locationId'] as num?)?.toInt() ?? 0,
    caption: json['caption'] as String? ?? '',
    url: json['url'] as String? ?? '',
    createdAt: json['createdAt'] as String? ?? '',
    locationName: json['locationName'] as String? ?? 'Unknown destination',
    uploaderName: json['uploaderName'] as String? ?? 'Traveler',
  );
}

class AnalyticsTotals {
  const AnalyticsTotals({
    required this.locations,
    required this.pins,
    required this.photos,
    required this.users,
    required this.averageRating,
  });

  final int locations;
  final int pins;
  final int photos;
  final int users;
  final double averageRating;

  factory AnalyticsTotals.fromJson(Map<String, dynamic> json) =>
      AnalyticsTotals(
        locations: (json['locations'] as num?)?.toInt() ?? 0,
        pins: (json['pins'] as num?)?.toInt() ?? 0,
        photos: (json['photos'] as num?)?.toInt() ?? 0,
        users: (json['users'] as num?)?.toInt() ?? 0,
        averageRating: (json['averageRating'] as num?)?.toDouble() ?? 0,
      );
}

class AnalyticsItem {
  const AnalyticsItem({
    required this.totals,
    required this.visitsByRegion,
    required this.ratingsBreakdown,
  });

  final AnalyticsTotals totals;
  final Map<String, int> visitsByRegion;
  final Map<String, int> ratingsBreakdown;

  factory AnalyticsItem.fromJson(Map<String, dynamic> json) => AnalyticsItem(
    totals: AnalyticsTotals.fromJson(
      Map<String, dynamic>.from(json['totals'] as Map? ?? const {}),
    ),
    visitsByRegion: (json['visitsByRegion'] as Map? ?? const {}).map(
      (key, value) => MapEntry(key.toString(), (value as num).toInt()),
    ),
    ratingsBreakdown: (json['ratingsBreakdown'] as Map? ?? const {}).map(
      (key, value) => MapEntry(key.toString(), (value as num).toInt()),
    ),
  );
}
