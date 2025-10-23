// Model class for Event
// Updated to match your API response structure

class Event {
  final int id;
  final String name;
  final String? description;
  final String? date;
  final String? startTime;
  final String? endTime;
  final String? location;
  final String? venue;
  final int? capacity;
  final int? attendeeCount;
  final String? status;
  final int? companyId;
  final String? bannerImage;
  final String? imageUrl;
  final String? thumbnailUrl;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Event({
    required this.id,
    required this.name,
    this.description,
    this.date,
    this.startTime,
    this.endTime,
    this.location,
    this.venue,
    this.capacity,
    this.attendeeCount,
    this.status,
    this.companyId,
    this.bannerImage,
    this.imageUrl,
    this.thumbnailUrl,
    this.createdAt,
    this.updatedAt,
  });

  // Factory method to create Event from JSON
  factory Event.fromJson(Map<String, dynamic> json) {
    // ✅ Extract ImageUrl with capital I (matches your API)
    final imageUrl =
        json['ImageUrl'] ??
        json['imageUrl'] ??
        json['image'] ??
        json['eventImage'] ??
        json['picture'];

    // Debug logging
    print('🔍 Parsing Event: ${json['Name'] ?? json['name']}');
    print('🖼️ Image URL found: $imageUrl');

    return Event(
      // Handle both PascalCase (from API) and camelCase
      id: json['Id'] ?? json['id'] ?? json['eventId'] ?? 0,
      name:
          json['Name'] ??
          json['name'] ??
          json['eventName'] ??
          json['title'] ??
          '',
      description:
          json['Description'] ?? json['description'] ?? json['details'],

      // DateTime from API comes as ISO string
      date:
          json['DateTime']?.toString().split('T')[0] ??
          json['date'] ??
          json['eventDate'] ??
          json['startDate'],

      startTime: json['StartTime'] ?? json['startTime'] ?? json['start'],
      endTime: json['EndTime'] ?? json['endTime'] ?? json['end'],
      location:
          json['Location'] ??
          json['location'] ??
          json['venue'] ??
          json['address'],
      venue: json['Venue'] ?? json['venue'] ?? json['venueName'],

      // TotalSeats from your API
      capacity: json['TotalSeats'] ?? json['capacity'] ?? json['Capacity'],

      attendeeCount:
          json['AttendeeCount'] ??
          json['attendeeCount'] ??
          json['registeredCount'],
      status: json['Status'] ?? json['status'] ?? json['eventStatus'],
      companyId: json['CompanyId'] ?? json['companyId'],

      // ✅ CRITICAL: Check PascalCase FIRST (your API format)
      bannerImage:
          json['BannerImage'] ??
          json['bannerImage'] ??
          json['bannerUrl'] ??
          json['banner'] ??
          json['coverImage'] ??
          json['coverUrl'],

      // ✅ Your API returns ImageUrl with capital I
      imageUrl: imageUrl,

      thumbnailUrl:
          json['ThumbnailUrl'] ??
          json['thumbnailUrl'] ??
          json['thumbnail'] ??
          json['thumb'],

      createdAt: json['CreatedAt'] != null
          ? DateTime.tryParse(json['CreatedAt'].toString())
          : json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,

      updatedAt: json['UpdatedAt'] != null
          ? DateTime.tryParse(json['UpdatedAt'].toString())
          : json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
    );
  }

  // Convert Event to JSON
  Map<String, dynamic> toJson() {
    return {
      'Id': id,
      'Name': name,
      'Description': description,
      'DateTime': date,
      'StartTime': startTime,
      'EndTime': endTime,
      'Location': location,
      'Venue': venue,
      'TotalSeats': capacity,
      'AttendeeCount': attendeeCount,
      'Status': status,
      'CompanyId': companyId,
      'BannerImage': bannerImage,
      'ImageUrl': imageUrl,
      'ThumbnailUrl': thumbnailUrl,
      'CreatedAt': createdAt?.toIso8601String(),
      'UpdatedAt': updatedAt?.toIso8601String(),
    };
  }

  // ✅ Helper method to get the best available image
  String? get displayImage {
    final image = bannerImage ?? imageUrl ?? thumbnailUrl;
    print('📸 Display Image: $image');
    return image;
  }

  // Helper method to format date nicely
  String get formattedDate {
    if (date == null) return 'No date';
    try {
      DateTime dateTime = DateTime.parse(date!);
      return '${dateTime.day}/${dateTime.month}/${dateTime.year}';
    } catch (e) {
      return date!;
    }
  }

  // Helper method to get event display info
  String get displayInfo {
    if (date != null && location != null) {
      return '$formattedDate • $location';
    } else if (date != null) {
      return formattedDate;
    } else if (location != null) {
      return location!;
    }
    return '';
  }

  @override
  String toString() {
    return 'Event(id: $id, name: $name, date: $date, imageUrl: $imageUrl)';
  }
}
