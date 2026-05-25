// lib/providers/rider_order_provider.dart
import 'package:colae_bike/models/order_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';

class RiderOrderProvider with ChangeNotifier {
  final List<OrderModel> _assignedOrders = [];
  OrderModel? _currentOrder;
  final bool _isLoading = false;
  String? _error;
  final bool _isOnline = false;
  List<Map<String, dynamic>> _orders = [];
  List<OrderModel> get assignedOrders => _assignedOrders;
  OrderModel? get currentOrder => _currentOrder;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isOnline => _isOnline;

  final String? _riderId = FirebaseAuth.instance.currentUser?.uid;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<List<OrderModel>> get assignedOrdersStream {
    if (_riderId == null) return Stream.value([]);

    return _firestore
        .collection('orders')
        .where('riderId', isEqualTo: _riderId)
        .where(
          'status',
          whereIn: ['pending_rider', 'rider_accepted', 'picked_up'],
        )
        .orderBy('assignedAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => OrderModel.fromJson(doc.data()))
              .toList(),
        );
  }

  List<Map<String, dynamic>> get orders => _orders;

  void updateOrders(List<Map<String, dynamic>> newOrders) {
    _orders = newOrders;
    notifyListeners();
  }

  @override
  void dispose() {
    super.dispose();
  }
}
