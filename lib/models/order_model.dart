import 'package:cloud_firestore/cloud_firestore.dart';

class OrderModel {
  final String orderId;
  final String vendorId;
  final String customerId;
  final String status;
  final double totalAmount;
  final GeoPoint? vendorLocation;
  final GeoPoint? customerLocation;
  final String? riderId;
  final Timestamp createdAt;
  final Map<String, dynamic>? items;
  final String? notes;

  OrderModel({
    required this.orderId,
    required this.vendorId,
    required this.customerId,
    required this.status,
    required this.totalAmount,
    this.vendorLocation,
    this.customerLocation,
    this.riderId,
    required this.createdAt,
    this.items,
    this.notes,
  });

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    return OrderModel(
      orderId: json['orderId'] ?? '',
      vendorId: json['vendorId'] ?? '',
      customerId: json['customerId'] ?? '',
      status: json['status'] ?? 'pending',
      totalAmount: (json['totalAmount'] ?? 0).toDouble(),
      vendorLocation: (json['vendorInfo'] as Map<String, dynamic>?)?['vendorLocation'] as GeoPoint? ??
          json['vendorLocation'] as GeoPoint?,
      customerLocation: json['customerLocation'] as GeoPoint?,
      riderId: json['riderId'],
      createdAt: json['createdAt'] as Timestamp,
      items: json['items'] as Map<String, dynamic>?,
      notes: json['notes'],
    );
  }

  OrderModel copyWith({
    String? orderId,
    String? vendorId,
    String? customerId,
    String? status,
    double? totalAmount,
    GeoPoint? vendorLocation,
    GeoPoint? customerLocation,
    String? riderId,
    Timestamp? createdAt,
    Map<String, dynamic>? items,
    String? notes,
  }) {
    return OrderModel(
      orderId: orderId ?? this.orderId,
      vendorId: vendorId ?? this.vendorId,
      customerId: customerId ?? this.customerId,
      status: status ?? this.status,
      totalAmount: totalAmount ?? this.totalAmount,
      vendorLocation: vendorLocation ?? this.vendorLocation,
      customerLocation: customerLocation ?? this.customerLocation,
      riderId: riderId ?? this.riderId,
      createdAt: createdAt ?? this.createdAt,
      items: items ?? this.items,
      notes: notes,
    );
  }
}
