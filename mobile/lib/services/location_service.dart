import 'package:geolocator/geolocator.dart';

class CapturedCoordinates {
  final double latitude;
  final double longitude;
  final double? accuracy;
  final bool isSimulated;

  const CapturedCoordinates({
    required this.latitude,
    required this.longitude,
    this.accuracy,
    this.isSimulated = false,
  });
}

/// Captures live GPS coordinates using geolocator with graceful fallback
/// for desktop/emulator demos where GPS hardware is unavailable.
class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();

  Future<CapturedCoordinates> captureCurrentLocation({
    double? fallbackLat,
    double? fallbackLng,
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return _fallback(fallbackLat, fallbackLng);
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return _fallback(fallbackLat, fallbackLng);
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      return CapturedCoordinates(
        latitude: double.parse(pos.latitude.toStringAsFixed(6)),
        longitude: double.parse(pos.longitude.toStringAsFixed(6)),
        accuracy: pos.accuracy,
        isSimulated: false,
      );
    } catch (_) {
      return _fallback(fallbackLat, fallbackLng);
    }
  }

  CapturedCoordinates _fallback(double? lat, double? lng) {
    // Default Cairo demo coordinate when GPS sensor is unavailable (e.g. Windows desktop)
    return CapturedCoordinates(
      latitude: lat ?? 30.056120,
      longitude: lng ?? 31.330150,
      accuracy: 15.0,
      isSimulated: true,
    );
  }
}
