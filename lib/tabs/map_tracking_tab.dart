// lib/pages/map_tracking_screen.dart
// MapTrackingScreen: Tab 2 for Bike Box - Real-time tracking with Google Maps
// Features: Rider position, markers for vendor/customer, route polyline, ETA, SOS button
// Requires: Google Maps API key in AndroidManifest.xml

import 'dart:async';
import 'dart:convert';
import 'package:colae_bike/models/order_model.dart';
import 'package:colae_bike/services/service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart'; // styles, launchUrl

class MapTrackingTab extends StatefulWidget {
  const MapTrackingTab({super.key});

  @override
  State<MapTrackingTab> createState() => _MapTrackingTabState();
}

class _MapTrackingTabState extends State<MapTrackingTab> {
  GoogleMapController? _mapController;
  Position? _currentPosition;
  OrderModel? _activeOrder;
  Set<Marker> _markers = <Marker>{};
  Set<Polyline> _polylines = <Polyline>{};
  String _eta = 'กำลังคำนวณ...';
  Timer? _locationTimer;
  static const String _googleApiKey =
      'YOUR_GOOGLE_MAPS_API_KEY'; // แทนด้วย key จริง

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
    _locationTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      _getCurrentLocation();
    });
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _getCurrentLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('เปิด GPS ด้วย')));
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ให้สิทธิ์ location ด้วย')),
        );
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('เปิดสิทธิ์ location ใน settings')),
      );
      return;
    }

    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      if (mounted) {
        setState(() {
          _currentPosition = position;
        });

        _addRiderMarker();
        if (_activeOrder != null) {
          _addOrderMarkers();
          _drawRoute();
          _calculateETA();
        }

        // Delay animate to let markers render
        Timer(const Duration(milliseconds: 500), () {
          if (_mapController != null && _currentPosition != null) {
            _mapController!.animateCamera(
              CameraUpdate.newLatLngZoom(
                LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
                15.0,
              ),
            );
          }
        });
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('ดึงตำแหน่งล้มเหลว: $e')));
    }
  }

  void _addRiderMarker() {
    if (_currentPosition == null) return;
    _markers.add(
      Marker(
        markerId: const MarkerId('rider'),
        position: LatLng(
          _currentPosition!.latitude,
          _currentPosition!.longitude,
        ),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        infoWindow: const InfoWindow(title: 'คุณอยู่ที่นี่'),
      ),
    );
    setState(() {});
  }

  void _addOrderMarkers() {
    _markers.clear();
    _addRiderMarker();
    if (_activeOrder!.vendorLocation != null) {
      _markers.add(
        Marker(
          markerId: const MarkerId('vendor'),
          position: LatLng(
            _activeOrder!.vendorLocation!.latitude,
            _activeOrder!.vendorLocation!.longitude,
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
          infoWindow: InfoWindow(title: 'ร้านค้า: ${_activeOrder!.vendorId}'),
        ),
      );
    }
    if (_activeOrder!.customerLocation != null) {
      _markers.add(
        Marker(
          markerId: const MarkerId('customer'),
          position: LatLng(
            _activeOrder!.customerLocation!.latitude,
            _activeOrder!.customerLocation!.longitude,
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          infoWindow: const InfoWindow(title: 'ลูกค้า'),
        ),
      );
    }
    setState(() {});
  }

  Future<void> _drawRoute() async {
    if (_currentPosition == null ||
        _activeOrder?.vendorLocation == null ||
        _activeOrder?.customerLocation == null)
      return;

    // Rider to Vendor
    String vendorUrl =
        'https://maps.googleapis.com/maps/api/directions/json?'
        'origin=${_currentPosition!.latitude},${_currentPosition!.longitude}&'
        'destination=${_activeOrder!.vendorLocation!.latitude},${_activeOrder!.vendorLocation!.longitude}&'
        'key=$_googleApiKey&mode=driving'; // เปลี่ยนเป็น driving ถ้า bike ไม่รองรับ

    final vendorResponse = await http.get(Uri.parse(vendorUrl));
    if (vendorResponse.statusCode == 200) {
      final data = json.decode(vendorResponse.body);
      if (data['routes'].isNotEmpty) {
        String encodedPolyline =
            data['routes'][0]['overview_polyline']['points'];
        List<LatLng> points = _decodePolyline(encodedPolyline);
        _polylines.add(
          Polyline(
            polylineId: const PolylineId('route_to_vendor'),
            points: points,
            color: Colors.blue,
            width: 5,
          ),
        );
      }
    }

    // Vendor to Customer
    String customerUrl =
        'https://maps.googleapis.com/maps/api/directions/json?'
        'origin=${_activeOrder!.vendorLocation!.latitude},${_activeOrder!.vendorLocation!.longitude}&'
        'destination=${_activeOrder!.customerLocation!.latitude},${_activeOrder!.customerLocation!.longitude}&'
        'key=$_googleApiKey&mode=driving';

    final customerResponse = await http.get(Uri.parse(customerUrl));
    if (customerResponse.statusCode == 200) {
      final data = json.decode(customerResponse.body);
      if (data['routes'].isNotEmpty) {
        String encodedPolyline =
            data['routes'][0]['overview_polyline']['points'];
        List<LatLng> points = _decodePolyline(encodedPolyline);
        _polylines.add(
          Polyline(
            polylineId: const PolylineId('route_to_customer'),
            points: points,
            color: Colors.red,
            width: 5,
          ),
        );
      }
    }

    setState(() {});
  }

  List<LatLng> _decodePolyline(String encoded) {
    List<LatLng> points = [];
    int index = 0, len = encoded.length;
    int lat = 0, lng = 0;

    while (index < len) {
      int b, shift = 0, result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      int dlat = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      lat += dlat;

      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      int dlng = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      lng += dlng;

      points.add(LatLng(lat / 1E5, lng / 1E5));
    }
    return points;
  }

  void _calculateETA() {
    if (_activeOrder?.vendorLocation == null || _currentPosition == null)
      return;

    double distToVendor =
        Geolocator.distanceBetween(
          _currentPosition!.latitude,
          _currentPosition!.longitude,
          _activeOrder!.vendorLocation!.latitude,
          _activeOrder!.vendorLocation!.longitude,
        ) /
        1000; // km

    double etaMinutes = (distToVendor / 20) * 60; // 20 km/h bike
    setState(() {
      _eta = '${etaMinutes.toStringAsFixed(0)} นาที';
    });
  }

  void _showSOSDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('SOS - ฉุกเฉิน'),
        content: const Text('คุณต้องการแจ้งเหตุฉุกเฉิน? จะโทรหา support.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            onPressed: () {
              launchUrl(Uri.parse('tel://1669')); // Thailand emergency
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('โทรแจ้ง', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('แผนที่ติดตาม'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _getCurrentLocation,
          ),
        ],
      ),
      body: Stack(
        children: [
          GoogleMap(
            onMapCreated: (GoogleMapController controller) {
              _mapController = controller;
            },
            initialCameraPosition: const CameraPosition(
              target: LatLng(13.7563, 100.5018), // Bangkok default
              zoom: 12,
            ),
            markers: _markers,
            polylines: _polylines,
            myLocationEnabled: true,
            myLocationButtonEnabled: true,
          ),
          if (_activeOrder != null)
            Positioned(
              top: 100.h,
              left: 16.w,
              right: 16.w,
              child: Container(
                padding: EdgeInsets.all(12.w),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8.r),
                  boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4)],
                ),
                child: Row(
                  children: [
                    const Icon(Icons.access_time, color: Colors.orange),
                    SizedBox(width: 8.w),
                    Text(
                      'ETA: $_eta',
                      style: styles(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Positioned(
            bottom: 100.h,
            right: 16.w,
            child: FloatingActionButton(
              onPressed: _showSOSDialog,
              backgroundColor: Colors.red,
              child: const Icon(Icons.sos, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
