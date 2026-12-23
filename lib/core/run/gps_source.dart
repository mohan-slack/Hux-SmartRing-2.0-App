/// Phone GPS for runs, only while the session screen is open ("while
/// using the app" permission; no background location).
library;

import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'run_tracker.dart';

abstract class GpsSource {
  /// Whether location may be used; [ask] shows the system prompt once.
  Future<bool> ready({bool ask = false});

  /// Points while listened to. Stops when the subscription is cancelled.
  Stream<GpsPoint> points();
}

class PhoneGps implements GpsSource {
  const PhoneGps();

  @override
  Future<bool> ready({bool ask = false}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied && ask) p = await Geolocator.requestPermission();
      return p == LocationPermission.whileInUse || p == LocationPermission.always;
    } catch (_) {
      return false;
    }
  }

  @override
  Stream<GpsPoint> points() => Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 3),
      ).map((p) => GpsPoint(p.latitude, p.longitude, p.accuracy, p.timestamp));
}
