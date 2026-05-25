// ignore_for_file: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member, use_build_context_synchronously, unnecessary_cast, deprecated_member_use

import 'dart:async';
import 'package:colae_bike/auth/waiting_approval_page.dart';
import 'package:colae_bike/services/service.dart';
import 'package:colae_bike/tabs/home/chat_page.dart' hide auth, firestore;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'dart:ui' as ui;
import 'package:flutter/services.dart' show rootBundle;
import 'package:badges/badges.dart' as badges;

class RiderHomePage extends StatefulWidget {
  const RiderHomePage({super.key});
  @override
  State<RiderHomePage> createState() => _RiderHomePageState();
}

class _RiderHomePageState extends State<RiderHomePage> {
  final String riderId = auth.currentUser!.uid;

  final ValueNotifier<List<Map<String, dynamic>>> activeOrdersNotifier =
      ValueNotifier<List<Map<String, dynamic>>>([]);

  bool isLoading = true;
  bool isOnline = false;
  bool isLoadingOnlineStatus = true;
  bool _approvalChecked = false;

  GoogleMapController? mapController;
  LatLng? riderLocation;
  Set<Marker> markers = {};
  late BitmapDescriptor riderIcon;
  late BitmapDescriptor storeIcon;
  late BitmapDescriptor customerIcon;

  bool _iconsLoaded = false;
  StreamSubscription<Position>? _positionSubscription;
  final Map<String, StreamSubscription<DocumentSnapshot>> _orderListeners = {};
  final Map<String, GeoPoint> _liveCustomerLocations = {};

  @override
  void initState() {
    super.initState();
    _loadCustomIcons();
    _getCurrentLocationAndListenOrders();
    _listenOnlineStatus();
    _checkApprovalStatus();
    activeOrdersNotifier.addListener(_onOrdersChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(Duration(milliseconds: 1000));
      // await NotificationService.testSound();
      print('🔊 Rider testSound ถูกเรียกแล้ว – เช็ค log ว่ามีข้อผิดพลาดไหม');
    });
  }

  Future<void> _checkApprovalStatus() async {
    if (_approvalChecked) return;
    _approvalChecked = true;

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final doc = await FirebaseFirestore.instance
        .collection('riders')
        .doc(uid)
        .get();

    if (!mounted) return;

    if (!doc.exists) {
      Navigator.pushReplacementNamed(context, '/rider_registration');
      return;
    }

    final approved = doc.data()?['approved'] ?? false;
    if (!approved) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const WaitingApprovalPage()),
      );
    }
  }

  void _subscribeOrderLocations(List<Map<String, dynamic>> orders) {
    // cancel listeners ของ order ที่หายไปแล้ว
    final activeIds = orders.map((o) => o['id'] as String).toSet();
    final toCancel = _orderListeners.keys
        .where((id) => !activeIds.contains(id))
        .toList();
    for (final id in toCancel) {
      _orderListeners[id]?.cancel();
      _orderListeners.remove(id);
      _liveCustomerLocations.remove(id);
    }

    // subscribe listener สำหรับ order ใหม่
    for (final order in orders) {
      final String orderId = order['id'] as String;
      if (_orderListeners.containsKey(orderId)) continue;

      _orderListeners[orderId] = FirebaseFirestore.instance
          .collection('orders')
          .doc(orderId)
          .snapshots()
          .listen((snap) {
            if (!snap.exists || !mounted) return;
            final data = snap.data() as Map<String, dynamic>;
            final GeoPoint? newLocation = data['customerLocation'] as GeoPoint?;
            if (newLocation != null) {
              _liveCustomerLocations[orderId] = newLocation;
              _updateMarkers(); // วาด marker ใหม่ทันที
            }
          });
    }
  }

  void _onOrdersChanged() {
    _subscribeOrderLocations(activeOrdersNotifier.value);
    _updateMarkers();

    if (mounted) {
      setState(() {});
    }

    final orders = activeOrdersNotifier.value;
    if (orders.isNotEmpty && mapController != null) {
      final vendorGeoRaw =
          (orders.first['vendorInfo'] as Map<String, dynamic>?)?['vendorLocation'] ??
          orders.first['vendorLocation'];
      if (vendorGeoRaw is GeoPoint) {
        mapController!.animateCamera(
          CameraUpdate.newLatLngZoom(
            LatLng(vendorGeoRaw.latitude, vendorGeoRaw.longitude),
            15,
          ),
        );
      }
    }
  }

  void _listenOnlineStatus() {
    FirebaseFirestore.instance
        .collection('riders')
        .doc(riderId)
        .snapshots()
        .listen(
          (doc) {
            if (doc.exists && mounted) {
              setState(() {
                isOnline = doc.data()?['online'] ?? false;
                isLoadingOnlineStatus = false;
              });
            } else if (mounted) {
              setState(() {
                isOnline = false;
                isLoadingOnlineStatus = false;
              });
            }
          },
          onError: (e) {
            if (mounted) {
              setState(() => isLoadingOnlineStatus = false);
            }
          },
        );
  }

  Future<void> _toggleOnlineStatus() async {
    final newStatus = !isOnline;

    try {
      await FirebaseFirestore.instance.collection('riders').doc(riderId).set({
        'online': newStatus,
        'lastOnline': FieldValue.serverTimestamp(),
        'uid': riderId,
      }, SetOptions(merge: true));

      if (mounted) {
        setState(() {
          isOnline = newStatus;
        });
        Fluttertoast.showToast(
          msg: newStatus ? 'คุณกำลังออนไลน์ เปิดรับงานแล้ว' : 'คุณออฟไลน์แล้ว',
        );
      }
    } catch (e) {
      if (mounted) {
        Fluttertoast.showToast(msg: 'เกิดข้อผิดพลาด: $e');
      }
    }
  }

  Future<void> _loadCustomIcons() async {
    riderIcon = await _bitmapDescriptorFromAsset(
      'images/rider.png',
      targetWidth: 100,
    );

    storeIcon = await _bitmapDescriptorFromAsset(
      'images/food.png',
      targetWidth: 70,
    );

    customerIcon = await _bitmapDescriptorFromAsset(
      'images/home.png',
      targetWidth: 70,
    );

    if (mounted) {
      setState(() {
        _iconsLoaded = true;
      });
    }
  }

  Future<BitmapDescriptor> _bitmapDescriptorFromAsset(
    String assetPath, {
    int targetWidth = 200,
  }) async {
    final ByteData data = await rootBundle.load(assetPath);
    final ui.Codec codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: targetWidth,
      targetHeight: targetWidth,
    );
    final ui.FrameInfo frame = await codec.getNextFrame();
    final ByteData? byteData = await frame.image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    final Uint8List uint8List = byteData!.buffer.asUint8List();

    return BitmapDescriptor.fromBytes(uint8List);
  }

  Future<void> _getCurrentLocationAndListenOrders() async {
    if (mounted) {
      setState(() {
        isLoading = true;
      });
    }

    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      Fluttertoast.showToast(msg: 'กรุณาเปิดบริการตำแหน่ง (GPS)');
      if (mounted) setState(() => isLoading = false);
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        Fluttertoast.showToast(msg: 'กรุณาอนุญาตการเข้าถึงตำแหน่ง');
        if (mounted) setState(() => isLoading = false);
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      Fluttertoast.showToast(
        msg: 'การเข้าถึงตำแหน่งถูกปฏิเสธถาวร กรุณาเปิดในตั้งค่าแอป',
      );
      if (mounted) setState(() => isLoading = false);
      return;
    }

    try {
      Position? lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null && mounted) {
        setState(() {
          riderLocation = LatLng(lastKnown.latitude, lastKnown.longitude);
          isLoading = false;
        });
      }
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 10),
      );

      final LatLng newLocation = LatLng(position.latitude, position.longitude);

      if (mounted) {
        setState(() {
          riderLocation = newLocation;
        });

        if (mapController != null) {
          mapController!.animateCamera(
            CameraUpdate.newCameraPosition(
              CameraPosition(target: newLocation, zoom: 16.0),
            ),
          );
        }

        _positionSubscription =
            Geolocator.getPositionStream(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.bestForNavigation,
                distanceFilter: 5,
              ),
            ).listen((Position newPosition) {
              if (!mounted) return;

              if (newPosition.accuracy > 20) {
                return;
              }
              final LatLng updatedLocation = LatLng(
                newPosition.latitude,
                newPosition.longitude,
              );

              setState(() {
                riderLocation = updatedLocation;
              });

              _updateMarkers();
              if (mapController != null) {
                mapController!.animateCamera(
                  CameraUpdate.newLatLngZoom(updatedLocation, 18),
                );
              }
            });
      }
    } catch (e) {
      Fluttertoast.showToast(msg: 'ไม่สามารถดึงตำแหน่งได้: $e');
      if (mounted) setState(() => isLoading = false);
      return;
    }

    try {
      FirebaseFirestore.instance
          .collection('orders')
          .where('riderId', isEqualTo: riderId)
          .where(
            'status',
            whereIn: ['pending_rider', 'rider_accepted', 'picked_up'],
          )
          .orderBy('timestamp')
          .snapshots()
          .listen((snapshot) {
            if (!mounted) return;

            final List<Map<String, dynamic>> newOrders = snapshot.docs.map((
              doc,
            ) {
              return {'id': doc.id, ...doc.data() as Map<String, dynamic>};
            }).toList();
            final List<Map<String, dynamic>> oldOrders = List.from(
              activeOrdersNotifier.value,
            );
            activeOrdersNotifier.value = newOrders;

            if (newOrders.isNotEmpty && newOrders.length > oldOrders.length) {
              Fluttertoast.showToast(
                msg: 'มีงานใหม่ ${newOrders.length - oldOrders.length} งาน!',
                backgroundColor: Colors.green,
              );
            }

            if (mounted) setState(() => isLoading = false);
          });
    } catch (e) {
      Fluttertoast.showToast(msg: 'เชื่อมต่อฐานข้อมูลล้มเหลว: $e');
      if (mounted) setState(() => isLoading = false);
    }
  }

  void _updateMarkers() {
    markers.clear();
    if (riderLocation == null || !_iconsLoaded) return;

    markers.add(
      Marker(
        markerId: const MarkerId('rider'),
        position: riderLocation!,
        infoWindow: const InfoWindow(title: 'คุณอยู่ที่นี่'),
        icon: riderIcon,
      ),
    );

    for (var order in activeOrdersNotifier.value) {
      final vendorGeoRaw =
          (order['vendorInfo'] as Map<String, dynamic>?)?['vendorLocation'] ??
          order['vendorLocation'];
      if (vendorGeoRaw is! GeoPoint) continue;
      final GeoPoint vendorGeo = vendorGeoRaw;
      final String orderId = order['id'] as String;
      final GeoPoint? customerGeo =
          _liveCustomerLocations[orderId] ??
          order['customerLocation'] as GeoPoint?;

      final vendorLatLng = LatLng(vendorGeo.latitude, vendorGeo.longitude);
      final double distanceToVendor = Geolocator.distanceBetween(
        riderLocation!.latitude,
        riderLocation!.longitude,
        vendorLatLng.latitude,
        vendorLatLng.longitude,
      );

      markers.add(
        Marker(
          markerId: MarkerId('vendor_${order['id']}'),
          position: vendorLatLng,
          infoWindow: InfoWindow(
            title: (order['vendorInfo'] as Map<String, dynamic>?)?['bussinessName']?.toString() ?? order['bussinessName'] ?? 'ร้านอาหาร',
            snippet: 'ห่าง ${distanceToVendor.toStringAsFixed(0)} m',
          ),
          icon: storeIcon,
        ),
      );

      if (customerGeo != null) {
        final customerLatLng = LatLng(
          customerGeo.latitude,
          customerGeo.longitude,
        );
        final double distanceToCustomer = Geolocator.distanceBetween(
          riderLocation!.latitude,
          riderLocation!.longitude,
          customerLatLng.latitude,
          customerLatLng.longitude,
        );

        markers.add(
          Marker(
            markerId: MarkerId('customer_${order['id']}'),
            position: customerLatLng,
            infoWindow: InfoWindow(
              title: 'ส่งที่นี่',
              snippet: 'ห่าง ${distanceToCustomer.toStringAsFixed(0)} m',
            ),
            icon: customerIcon,
          ),
        );
      }
    }

    if (mounted) setState(() {});
  }

  void _onMapCreated(GoogleMapController controller) {
    mapController = controller;
    if (riderLocation != null) {
      mapController?.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: riderLocation!, zoom: 18.0), // เริ่ม zoom 18
        ),
      );
    }
  }

  void _launchGoogleMapsNavigation(LatLng destination) async {
    if (riderLocation == null) return;

    final String url =
        'https://www.google.com/maps/dir/?api=1&origin=${riderLocation!.latitude},${riderLocation!.longitude}&destination=${destination.latitude},${destination.longitude}&travelmode=driving';

    final Uri uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      Fluttertoast.showToast(msg: 'ไม่สามารถเปิด Google Maps ได้');
    }
  }

  Future<void> _confirmPickedUp(String orderId) async {
    try {
      final currentOrders = List<Map<String, dynamic>>.from(
        activeOrdersNotifier.value,
      );
      final index = currentOrders.indexWhere((o) => o['id'] == orderId);
      if (index != -1) {
        currentOrders[index] = {...currentOrders[index], 'status': 'picked_up'};
        activeOrdersNotifier.value = currentOrders;
      }

      await FirebaseFirestore.instance.collection('orders').doc(orderId).update(
        {'status': 'picked_up', 'pickedUpAt': FieldValue.serverTimestamp()},
      );

      Fluttertoast.showToast(msg: 'รับอาหารเรียบร้อยแล้ว');
    } catch (e) {
      Fluttertoast.showToast(msg: 'รับอาหารล้มเหลว: $e');
    }
  }

  Future<void> _completeOrder(String orderId) async {
    if (mounted) {
      activeOrdersNotifier.value = activeOrdersNotifier.value
          .where((o) => o['id'] != orderId)
          .toList();
    }

    Fluttertoast.showToast(
      msg: 'ส่งอาหารสำเร็จ! ✅',
      backgroundColor: Colors.green,
    );

    firestore
        .collection('orders')
        .doc(orderId)
        .update({
          'status': 'delivered',
          'deliveredAt': FieldValue.serverTimestamp(),
          'riderDeliveredAt': FieldValue.serverTimestamp(),
        })
        .catchError((e) {
          Fluttertoast.showToast(
            msg: 'บันทึกไม่สำเร็จ กรุณาลองใหม่: $e',
            backgroundColor: Colors.red,
            toastLength: Toast.LENGTH_LONG,
          );
        });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: Padding(
          padding: EdgeInsets.only(left: 12.w),
          child: isLoadingOnlineStatus
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                )
              : Switch.adaptive(
                  value: isOnline,
                  activeTrackColor: Colors.green,
                  onChanged: (value) => _toggleOnlineStatus(),
                ),
        ),
        title: ValueListenableBuilder<List<Map<String, dynamic>>>(
          valueListenable: activeOrdersNotifier,
          builder: (_, orders, _) => Text(
            orders.isNotEmpty
                ? 'กำลังทำ: ${orders.length} งาน'
                : isOnline
                ? 'พร้อมรับงาน'
                : 'ออฟไลน์',
            style: styles(
              fontSize: 18.sp,
              fontWeight: FontWeight.w700,
              color: orders.isNotEmpty
                  ? Colors.green
                  : (isOnline ? Colors.green : Colors.red),
            ),
          ),
        ),
        centerTitle: true,
        actions: [
          Padding(
            padding: EdgeInsets.only(right: 12.w),
            child: ValueListenableBuilder<List<Map<String, dynamic>>>(
              valueListenable: activeOrdersNotifier,
              builder: (_, orders, _) => badges.Badge(
                badgeContent: Text(
                  orders.length.toString(),
                  style: TextStyle(color: Colors.white, fontSize: 12.sp),
                ),
                showBadge: orders.isNotEmpty,
                badgeStyle: const badges.BadgeStyle(badgeColor: Colors.red),
                position: badges.BadgePosition.topEnd(top: -6, end: 4),
                child: IconButton(
                  icon: Icon(Icons.history, size: 32.r),
                  onPressed: () {
                    if (orders.isEmpty) {
                      Fluttertoast.showToast(msg: 'ยังไม่มีงานในขณะนี้');
                      return;
                    }
                    _showOrdersHistoryBottomSheet();
                  },
                ),
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          GoogleMap(
            onMapCreated: _onMapCreated,
            initialCameraPosition: CameraPosition(
              target: riderLocation ?? const LatLng(13.7563, 100.5018),
              zoom: 16,
            ),
            markers: markers,
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            trafficEnabled: true,
            gestureRecognizers: {
              Factory<OneSequenceGestureRecognizer>(
                () => EagerGestureRecognizer(),
              ),
            },
          ),
          if (isLoading)
            Container(
              color: Colors.black54,
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
          Positioned(
            bottom: 130.h,
            right: 16.w,
            child: FloatingActionButton(
              mini: true,
              backgroundColor: Colors.white,
              onPressed: () {
                if (mapController != null && riderLocation != null) {
                  mapController!.animateCamera(
                    CameraUpdate.newCameraPosition(
                      CameraPosition(target: riderLocation!, zoom: 16.0),
                    ),
                  );
                }
              },
              child: const Icon(Icons.my_location, color: Colors.blue),
            ),
          ),
          Positioned(
            bottom: 30.h,
            right: 16.w,
            child: Column(
              children: [
                FloatingActionButton.small(
                  onPressed: () =>
                      mapController?.animateCamera(CameraUpdate.zoomIn()),
                  backgroundColor: Colors.white,
                  child: const Icon(Icons.add),
                ),
                SizedBox(height: 8.h),
                FloatingActionButton.small(
                  onPressed: () =>
                      mapController?.animateCamera(CameraUpdate.zoomOut()),
                  backgroundColor: Colors.white,
                  child: const Icon(Icons.remove),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showOrdersHistoryBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        expand: true,
        snap: true,
        snapSizes: const [0.6, 0.95],
        builder: (_, scrollController) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: ValueListenableBuilder<List<Map<String, dynamic>>>(
            valueListenable: activeOrdersNotifier,
            builder: (context, orders, _) {
              if (orders.isEmpty) {
                return Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24.w),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.restaurant_menu_outlined,
                          size: 90.sp,
                          color: Colors.yellow.shade900,
                        ),
                        SizedBox(height: 20.h),
                        Text(
                          'ไม่มีงานที่\nกำลังดำเนินการ 🍕',
                          textAlign: TextAlign.center,
                          style: styles(
                            fontSize: 20.sp,
                            color: Colors.red,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return ListView.builder(
                controller: scrollController,
                itemCount: orders.length,
                itemBuilder: (context, index) {
                  final order = orders[index];
                  final String orderId = order['id'] ?? 'ไม่ระบุ';
                  final Map<String, dynamic> orderVi =
                      (order['vendorInfo'] as Map<String, dynamic>?) ?? {};
                  final Map<String, dynamic> orderBi =
                      (order['buyerInfo'] as Map<String, dynamic>?) ?? {};
                  final String bussinessName =
                      orderVi['bussinessName']?.toString() ??
                      order['bussinessName'] ??
                      'ร้านอาหาร';
                  final double shippingCharge =
                      (order['riderEarnings'] as num?)?.toDouble() ?? 0.0;
                  final double totalPrice =
                      (order['totalPrice'] as num?)?.toDouble() ?? 0.0;
                  final String status = order['status'] ?? 'pending_rider';
                  final Timestamp? assignedTime =
                      order['assignedAt'] as Timestamp?;
                  final String formattedTime = assignedTime != null
                      ? _formatDateTime(assignedTime.toDate())
                      : 'ไม่ระบุเวลา';
                  final GeoPoint? vendorGeo =
                      orderVi['vendorLocation'] as GeoPoint? ??
                      order['vendorLocation'] as GeoPoint?;
                  if (vendorGeo == null) return const SizedBox.shrink();
                  final GeoPoint? customerGeo =
                      order['customerLocation'] as GeoPoint?;
                  final List items = order['items'] ?? [];
                  final bool allItemsReady =
                      items.isNotEmpty &&
                      items.every((it) {
                        final accepted = it['accepted'] ?? false;
                        final cancelled = it['cancelled'] ?? false;
                        return accepted || cancelled;
                      });
                  final bool isPickedUp = status == 'picked_up';
                  final String customerName =
                      orderBi['fullName']?.toString() ??
                      order['fullName']?.toString() ??
                      'ลูกค้า';
                  final String customerAddress =
                      orderBi['address']?.toString() ??
                      order['address']?.toString() ??
                      'ไม่ระบุที่อยู่';
                  final String customerPhone =
                      orderBi['custphone']?.toString().isNotEmpty == true
                      ? orderBi['custphone'].toString()
                      : order['custphone']?.toString().isNotEmpty == true
                      ? order['custphone'].toString()
                      : 'ไม่ระบุเบอร์โทร';

                  double distanceToVendor = 9999.0;
                  double distanceToCustomer = 9999.0;

                  if (riderLocation != null) {
                    final vendorLatLng = LatLng(
                      vendorGeo.latitude,
                      vendorGeo.longitude,
                    );
                    distanceToVendor = Geolocator.distanceBetween(
                      riderLocation!.latitude,
                      riderLocation!.longitude,
                      vendorLatLng.latitude,
                      vendorLatLng.longitude,
                    );

                    if (customerGeo != null) {
                      final customerLatLng = LatLng(
                        customerGeo.latitude,
                        customerGeo.longitude,
                      );
                      distanceToCustomer = Geolocator.distanceBetween(
                        riderLocation!.latitude,
                        riderLocation!.longitude,
                        customerLatLng.latitude,
                        customerLatLng.longitude,
                      );
                    }
                  }

                  final bool isAtVendor = distanceToVendor <= 200.0;
                  final bool isAtCustomer =
                      customerGeo != null && distanceToCustomer <= 200.0;

                  final LatLng destination = isPickedUp && customerGeo != null
                      ? LatLng(customerGeo.latitude, customerGeo.longitude)
                      : LatLng(vendorGeo.latitude, vendorGeo.longitude);

                  return Card(
                    margin: EdgeInsets.only(
                      left: 8.w,
                      right: 8.w,
                      bottom: 4.h,
                      top: 12.h,
                    ),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.only(left: 12.w, right: 12.w),
                      showTrailingIcon: false,
                      title: Row(
                        children: [
                          Text(
                            orderId,
                            style: styles(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w500,
                              color: Colors.black87,
                            ),
                          ),
                          const Spacer(),
                          InkWell(
                            onTap: () =>
                                _launchGoogleMapsNavigation(destination),
                            child: CircleAvatar(
                              radius: 20.r,
                              backgroundColor: isPickedUp
                                  ? Colors.green
                                  : Colors.blue,
                              child: Icon(
                                Icons.navigation,
                                color: Colors.white,
                                size: 24.r,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            bussinessName,
                            style: styles(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w400,
                              color: Colors.black54,
                            ),
                          ),
                          Text(
                            'ค่าส่ง: ฿${shippingCharge.toStringAsFixed(2)}',
                            style: styles(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w500,
                              color: Colors.green,
                            ),
                          ),

                          Row(
                            children: [
                              Text(
                                formattedTime,
                                style: styles(
                                  fontSize: 12.sp,
                                  fontWeight: FontWeight.w400,
                                  color: Colors.black54,
                                ),
                              ),
                              Spacer(),
                              Text(
                                isPickedUp
                                    ? (distanceToCustomer < 1000
                                          ? '${distanceToCustomer.toStringAsFixed(0)} เมตร'
                                          : '${(distanceToCustomer / 1000).toStringAsFixed(1)} กม.')
                                    : (distanceToVendor < 1000
                                          ? '${distanceToVendor.toStringAsFixed(0)} เมตร'
                                          : '${(distanceToVendor / 1000).toStringAsFixed(1)} กม.'),
                                style: styles(
                                  fontSize: 12.sp,
                                  fontWeight: FontWeight.w400,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      children: [
                        Padding(
                          padding: EdgeInsets.all(16.w),
                          child: Column(
                            children: [
                              Text(
                                'สินค้า ${items.length} รายการ',
                                style: styles(
                                  fontSize: 14.sp,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black54,
                                ),
                              ),
                              SizedBox(height: 8.h),
                              if (items.isEmpty)
                                Text(
                                  'ไม่มีรายการอาหาร',
                                  style: styles(color: Colors.grey),
                                )
                              else
                                ...items.map((item) {
                                  final String proName =
                                      item['proName'] ?? 'ไม่ระบุชื่อ';
                                  final int quantity =
                                      (item['quantity'] as num?)?.toInt() ?? 1;
                                  final double price =
                                      (item['price'] as num?)?.toDouble() ??
                                      0.0;
                                  final double extraPrice =
                                      (item['extraPrice'] as num?)
                                          ?.toDouble() ??
                                      0.0;
                                  final List options =
                                      item['selectedOptions'] ?? [];
                                  final String note = item['note'] ?? '';
                                  final String imageUrl =
                                      (item['imageUrl'] as List?)?.isNotEmpty ==
                                          true
                                      ? item['imageUrl'][0]
                                      : '';

                                  final bool isCancelled =
                                      item['cancelled'] == true;

                                  return Padding(
                                    padding: EdgeInsets.symmetric(
                                      vertical: 8.h,
                                    ),
                                    child: Opacity(
                                      opacity: isCancelled ? 0.45 : 1.0,
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              7.r,
                                            ),
                                            child: imageUrl.isNotEmpty
                                                ? Image.network(
                                                    imageUrl,
                                                    width: 60.w,
                                                    height: 50.w,
                                                    fit: BoxFit.cover,
                                                  )
                                                : Container(
                                                    width: 60.w,
                                                    height: 50.w,
                                                    color: Colors.grey[300],
                                                    child: Icon(
                                                      Icons.fastfood,
                                                      size: 40.sp,
                                                    ),
                                                  ),
                                          ),
                                          SizedBox(width: 16.w),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  proName,
                                                  style: styles(
                                                    fontSize: 13.sp,
                                                    fontWeight: FontWeight.w400,
                                                    color: Colors.black54,
                                                    decoration: isCancelled
                                                        ? TextDecoration
                                                              .lineThrough
                                                        : null,
                                                  ),
                                                ),
                                                Text(
                                                  'จำนวน: $quantity x ฿${price.toStringAsFixed(2)}',
                                                  style: styles(
                                                    fontSize: 11.sp,
                                                    color: isCancelled
                                                        ? Colors.red
                                                        : Colors
                                                              .deepOrange
                                                              .shade900,
                                                  ),
                                                ),
                                                if (extraPrice > 0)
                                                  Text(
                                                    'เพิ่มเติม: +฿${extraPrice.toStringAsFixed(2)}',
                                                    style: styles(
                                                      fontSize: 11.sp,
                                                      color: Colors.orange,
                                                    ),
                                                  ),
                                                if (options.isNotEmpty)
                                                  ...options.map(
                                                    (opt) => Text(
                                                      '• ${opt['name']}   ฿${opt['price']}',
                                                      style: styles(
                                                        fontSize: 11.sp,
                                                        color: Colors.grey[700],
                                                      ),
                                                    ),
                                                  ),
                                                if (note.isNotEmpty)
                                                  Text(
                                                    'หมายเหตุ: $note',
                                                    style: styles(
                                                      fontSize: 13.sp,
                                                    ),
                                                  ),
                                                if (isCancelled)
                                                  Container(
                                                    padding:
                                                        EdgeInsets.symmetric(
                                                          horizontal: 8.w,
                                                          vertical: 2.h,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color:
                                                          Colors.amber.shade100,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            8.r,
                                                          ),
                                                    ),
                                                    child: Text(
                                                      'ยกเลิกแล้ว',
                                                      style: styles(
                                                        fontSize: 10.sp,
                                                        color: Colors.red,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }),

                              SizedBox(height: 6.h),
                              const Divider(),
                              SizedBox(height: 6.h),

                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'ยอดรวมสินค้า',
                                        style: styles(
                                          fontSize: 14.sp,
                                          color: Colors.deepOrange,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      Text(
                                        '฿${totalPrice.toStringAsFixed(2)}',
                                        style: styles(
                                          fontSize: 14.sp,
                                          color: Colors.deepOrange,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: 6.h),
                                  Divider(height: 6.h),
                                ],
                              ),

                              SizedBox(height: 16.h),
                              if (customerGeo != null)
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'ส่งถึง',
                                      style: styles(
                                        fontSize: 14.sp,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black54,
                                      ),
                                    ),
                                    SizedBox(height: 4.h),
                                    Text(
                                      '$customerName\n$customerAddress',
                                      style: styles(
                                        fontSize: 12.sp,
                                        color: Colors.black87,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    SizedBox(height: 12.h),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        ElevatedButton.icon(
                                          icon: const Icon(
                                            Icons.phone,
                                            color: Colors.white,
                                          ),
                                          label: Text(
                                            'โทร',
                                            style: styles(
                                              fontSize: 12.sp,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                            ),
                                          ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.green,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(20.r),
                                            ),
                                          ),
                                          onPressed: customerPhone.isNotEmpty
                                              ? () async {
                                                  final uri = Uri.parse(
                                                    'tel:$customerPhone',
                                                  );
                                                  if (await canLaunchUrl(uri)) {
                                                    await launchUrl(uri);
                                                  } else {
                                                    Fluttertoast.showToast(
                                                      msg: 'ไม่สามารถโทรได้',
                                                    );
                                                  }
                                                }
                                              : null,
                                        ),
                                        SizedBox(width: 8.w),
                                        ElevatedButton.icon(
                                          icon: const Icon(
                                            Icons.chat,
                                            color: Colors.white,
                                          ),
                                          label: Text(
                                            'แชท',
                                            style: styles(
                                              fontSize: 12.sp,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                            ),
                                          ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.blue,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(20.r),
                                            ),
                                          ),
                                          onPressed: () {
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) => RiderChatPage(
                                                  orderId: orderId,
                                                  buyerId:
                                                      order['buyerId']
                                                          as String,
                                                  buyerName: customerName,
                                                  buyerPhone: customerPhone,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: 20.h),
                                  ],
                                ),

                              Center(
                                child: SizedBox(
                                  width: 0.7.sw,
                                  height: 50.h,
                                  child: ElevatedButton.icon(
                                    icon: Icon(
                                      isPickedUp
                                          ? Icons.check_circle
                                          : Icons.restaurant_menu,
                                      color: isPickedUp
                                          ? (isAtCustomer
                                                ? Colors.grey.shade200
                                                : Colors.white)
                                          : (isAtVendor && allItemsReady
                                                ? Colors.grey.shade200
                                                : Colors.white),
                                      size: 28.sp,
                                    ),
                                    label: Text(
                                      isPickedUp ? 'ส่งสำเร็จ' : 'รับอาหาร',
                                      style: styles(
                                        fontSize: 14.sp,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.white,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isPickedUp
                                          ? (isAtCustomer
                                                ? Colors.amber.shade400
                                                : Colors.grey.shade200)
                                          : (isAtVendor && allItemsReady
                                                ? Colors.green
                                                : Colors.grey.shade200),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          12.r,
                                        ),
                                      ),
                                      elevation: 6,
                                    ),
                                    onPressed: () async {
                                      if (!isPickedUp) {
                                        if (!isAtVendor) {
                                          Fluttertoast.showToast(
                                            msg:
                                                'ยังไม่ถึงร้าน (ระยะปัจจุบัน: ${distanceToVendor.toStringAsFixed(0)} เมตร)',
                                            backgroundColor: Colors.orange,
                                            toastLength: Toast.LENGTH_LONG,
                                          );
                                          return;
                                        }
                                        if (!allItemsReady) {
                                          Fluttertoast.showToast(
                                            msg:
                                                'ร้านยังไม่พร้อมส่งอาหารทั้งหมด',
                                            backgroundColor: Colors.orange,
                                          );
                                          return;
                                        }
                                        await _confirmPickedUp(orderId);
                                        return;
                                      }

                                      if (!isAtCustomer) {
                                        Fluttertoast.showToast(
                                          msg:
                                              'ยังไม่ถึงลูกค้า (ระยะปัจจุบัน: ${distanceToCustomer.toStringAsFixed(0)} เมตร)',
                                          backgroundColor: Colors.orange,
                                          toastLength: Toast.LENGTH_LONG,
                                        );
                                        return;
                                      }
                                      await _completeOrder(orderId);
                                      if (context.mounted) {
                                        Navigator.of(context).pop();
                                      }
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    return "${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} น.";
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    for (final sub in _orderListeners.values) {
      sub.cancel();
    }
    _orderListeners.clear();
    activeOrdersNotifier.removeListener(_onOrdersChanged);
    activeOrdersNotifier.dispose();
    mapController?.dispose();
    super.dispose();
  }
}
