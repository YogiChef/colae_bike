// lib/providers/order_provider.dart
// OrderProvider ใหม่: รองรับระบบมอบหมายงานอัตโนมัติจาก vendor
// Rider แค่เปิดออนไลน์ → รับงานอัตโนมัติ → เห็นใน Home

import 'package:colae_bike/models/order_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fluttertoast/fluttertoast.dart';

class OrderProvider with ChangeNotifier {
  List<OrderModel> _assignedOrders = []; // งานที่ถูกมอบหมายมาแล้ว
  OrderModel? _currentOrder; // งานที่กำลังทำอยู่ (ถ้ามี)
  bool _isLoading = false;
  String? _error;
  bool _isOnline = false;

  // Getters
  List<OrderModel> get assignedOrders => _assignedOrders;
  OrderModel? get currentOrder => _currentOrder;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isOnline => _isOnline;

  final String? _riderId = FirebaseAuth.instance.currentUser?.uid;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // สตรีมงานที่ถูกมอบหมายให้ rider นี้ (real-time)
  Stream<List<OrderModel>> get assignedOrdersStream {
    if (_riderId == null) return Stream.value([]);

    return _firestore
        .collection('orders')
        .where('riderId', isEqualTo: _riderId)
        .where('status', isEqualTo: 'pending_rider')
        .orderBy('assignedAt', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => OrderModel.fromJson(doc.data()))
              .toList();
        });
  }

  // โหลดงานที่ถูกมอบหมาย (สำหรับ refresh)
  Future<void> refreshAssignedOrders() async {
    if (_riderId == null) return;

    _setLoading(true);
    try {
      final snapshot = await _firestore
          .collection('orders')
          .where('riderId', isEqualTo: _riderId)
          .where('status', isEqualTo: 'pending_rider')
          .orderBy('assignedAt', descending: true)
          .get();

      _assignedOrders = snapshot.docs
          .map((doc) => OrderModel.fromJson(doc.data()))
          .toList();

      _error = null;
    } catch (e) {
      _setError('โหลดงานล้มเหลว: $e');
    } finally {
      _setLoading(false);
      notifyListeners();
    }
  }

  // ตั้งสถานะออนไลน์/ออฟไลน์ + อัปเดตตำแหน่ง
  Future<void> setOnlineStatus(bool online) async {
    if (_riderId == null) return;

    _isOnline = online;
    notifyListeners();

    try {
      if (online) {
        bool granted = await _requestLocationPermission();
        if (!granted) {
          _isOnline = false;
          notifyListeners();
          Fluttertoast.showToast(msg: 'กรุณาเปิดตำแหน่งเพื่อออนไลน์');
          return;
        }

        Position position = await Geolocator.getCurrentPosition(
          // ignore: deprecated_member_use
          desiredAccuracy: LocationAccuracy.high,
        );

        await _firestore.collection('riders').doc(_riderId).set({
          'status': 'online',
          'location': GeoPoint(position.latitude, position.longitude),
          'lastSeen': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        Fluttertoast.showToast(msg: 'ออนไลน์แล้ว - พร้อมรับงานอัตโนมัติ');
      } else {
        await _firestore.collection('riders').doc(_riderId).update({
          'status': 'offline',
        });
        Fluttertoast.showToast(msg: 'ออฟไลน์แล้ว');
      }
    } catch (e) {
      _setError('อัปเดตสถานะล้มเหลว: $e');
      _isOnline = !online; // revert
      notifyListeners();
    }
  }

  // เริ่มส่งของ (กดปุ่ม "ไปรับของที่ร้าน")
  Future<void> startDelivery(String orderId) async {
    try {
      await _firestore.collection('orders').doc(orderId).update({
        'status': 'delivering', // หรือ 'picked_up' ตามที่คุณใช้
        'pickedUpAt': FieldValue.serverTimestamp(),
      });

      // อัปเดต local
      final order = _assignedOrders.firstWhere((o) => o.orderId == orderId);
      _currentOrder = order;

      Fluttertoast.showToast(msg: 'เริ่มส่งของแล้ว');
      notifyListeners();
    } catch (e) {
      _setError('เริ่มส่งล้มเหลว: $e');
    }
  }

  // ส่งสำเร็จ
  Future<void> completeDelivery(String orderId, double earnings) async {
    try {
      await _firestore.collection('orders').doc(orderId).update({
        'status': 'delivered',
        'deliveredAt': FieldValue.serverTimestamp(),
        'riderEarnings': earnings,
      });

      _currentOrder = null;
      _assignedOrders.removeWhere((o) => o.orderId == orderId);

      Fluttertoast.showToast(msg: 'ส่งสำเร็จ! ได้รับเงิน $earnings บาท');
      notifyListeners();
    } catch (e) {
      _setError('ส่งสำเร็จล้มเหลว: $e');
    }
  }

  // Helper
  Future<bool> _requestLocationPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setError(String message) {
    _error = message;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
