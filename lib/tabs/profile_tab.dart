// lib/tabs/profile_tab.dart
// ProfileTab: หน้าโปรไฟล์ของ Rider
// แสดงข้อมูลผู้ใช้, สถิติงานส่ง, รายได้ (จากค่าส่ง), ปุ่มออกจากระบบ

// ignore_for_file: use_build_context_synchronously

import 'package:colae_bike/auth/login_page.dart';
import 'package:colae_bike/providers/order_provider.dart';
import 'package:colae_bike/services/service.dart'; // styles, mainColor
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';

class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  User? _user = FirebaseAuth.instance.currentUser;
  int _totalJobs = 0;
  double _totalEarnings = 0.0;
  bool _isLoadingStats = true;

  @override
  void initState() {
    super.initState();
    _user = FirebaseAuth.instance.currentUser;
    _loadRiderStats();
  }

  Future<void> _loadRiderStats() async {
    if (_user == null) return;

    setState(() => _isLoadingStats = true);

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('orders')
          .where('riderId', isEqualTo: _user!.uid)
          .where('status', isEqualTo: 'delivered')
          .get();

      double earningsSum = 0.0;
      int jobsCount = snapshot.docs.length;

      // บวก riderEarnings จากทุกงานที่ส่งสำเร็จ
      for (var doc in snapshot.docs) {
        final data = doc.data();
        final double earnings =
            (data['riderEarnings'] as num?)?.toDouble() ?? 0.0;
        earningsSum += earnings;
      }
      if (!mounted) return;
      setState(() {
        _totalJobs = jobsCount;
        _totalEarnings = earningsSum;
        _isLoadingStats = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingStats = false);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('โหลดสถิติล้มเหลว: $e')));
      }
    }
  }

  Future<void> _logout(BuildContext context) async {
    try {
      // ปิดออนไลน์ก่อนออกจากระบบ
      await Provider.of<OrderProvider>(
        context,
        listen: false,
      ).setOnlineStatus(false);

      await FirebaseAuth.instance.signOut();

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const LoginScreen()),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('ออกจากระบบล้มเหลว: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'โปรไฟล์',
          style: styles(
            fontSize: 18.sp,
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: mainColor,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() {
                _user = FirebaseAuth.instance.currentUser;
              });
              _loadRiderStats();
            },
          ),
        ],
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Center(
              child: FutureBuilder<DocumentSnapshot>(
                future: FirebaseFirestore.instance
                    .collection('riders')
                    .doc(_user!.uid)
                    .get(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const CircularProgressIndicator();
                  }

                  if (snapshot.hasError) {
                    return const Icon(Icons.error, size: 80, color: Colors.red);
                  }

                  if (!snapshot.hasData || !snapshot.data!.exists) {
                    return CircleAvatar(
                      radius: 60.r,
                      backgroundColor: mainColor,
                      child: Text(
                        _getAvatarInitial(
                          _user?.displayName ?? _user?.phoneNumber,
                        ),
                        style: styles(
                          fontSize: 16.sp,
                          color: mainColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  }

                  final riderData =
                      snapshot.data!.data() as Map<String, dynamic>?;
                  final String facePhotoUrl = riderData?['facePhotoUrl'] ?? '';
                  final String name =
                      riderData!['fullName'] ?? 'ยังไม่ได้ตั้งชื่อ';
                  final String phone =
                      riderData['phoneNumber'] ??
                      _user?.phoneNumber ??
                      'ไม่มีเบอร์';

                  return Column(
                    children: [
                      CircleAvatar(
                        radius: 60.r,
                        backgroundColor: Colors.grey[300],
                        backgroundImage: facePhotoUrl.isNotEmpty
                            ? NetworkImage(facePhotoUrl)
                            : null,
                        child: facePhotoUrl.isEmpty
                            ? Text(
                                _getAvatarInitial(
                                  _user?.displayName ?? _user?.phoneNumber,
                                ),
                                style: styles(
                                  fontSize: 16.sp,
                                  color: mainColor,
                                ),
                              )
                            : null,
                      ),
                      SizedBox(height: 20.h),

                      Text(
                        name,
                        style: styles(
                          fontSize: 18.sp,
                          fontWeight: FontWeight.w500,
                          color: Colors.black87,
                        ),
                      ),
                      SizedBox(height: 8.h),
                      Text(
                        phone,
                        style: styles(fontSize: 16.sp, color: Colors.black54),
                      ),
                    ],
                  );
                },
              ),
            ),
            SizedBox(height: 40.h),

            _isLoadingStats
                ? const CircularProgressIndicator()
                : Table(
                    border: TableBorder.all(color: Colors.grey, width: 1),
                    columnWidths: const {
                      0: FlexColumnWidth(2), // คอลัมน์ซ้ายกว้างกว่า
                      1: FlexColumnWidth(2),
                    },
                    children: [
                      TableRow(
                        decoration: BoxDecoration(color: Color(0xFFF5F5F5)),

                        children: [
                          Center(
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                'งานที่ส่งแล้ว',
                                style: styles(
                                  fontSize: 14.sp,
                                  color: Colors.black54,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ),
                          ),
                          Center(
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                'รายได้รวม',
                                style: styles(
                                  fontSize: 14.sp,
                                  color: Colors.black54,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      TableRow(
                        children: [
                          Center(
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                '$_totalJobs',
                                style: styles(
                                  fontSize: 16.sp,
                                  fontWeight: FontWeight.bold,
                                  color: mainColor,
                                ),
                              ),
                            ),
                          ),
                          Center(
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                '฿${_totalEarnings.toStringAsFixed(2)}',
                                style: TextStyle(
                                  fontSize: 16.sp,
                                  fontWeight: FontWeight.bold,
                                  color: mainColor,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),

            SizedBox(height: 40.h),

            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'การตั้งค่า',
                style: styles(
                  fontSize: 20.sp,
                  fontWeight: FontWeight.w500,
                  color: Colors.black54,
                ),
              ),
            ),
            SizedBox(height: 12.h),

            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.account_circle,
                      color: Colors.blue,
                    ),
                    title: Text(
                      'แก้ไขโปรไฟล์',
                      style: styles(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w300,
                        color: Colors.black54,
                      ),
                    ),
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('กำลังพัฒนา')),
                      );
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.notifications,
                      color: Colors.orange,
                    ),
                    title: Text(
                      'การแจ้งเตือน',
                      style: styles(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w300,
                        color: Colors.black54,
                      ),
                    ),
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('กำลังพัฒนา')),
                      );
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.help, color: Colors.green),
                    title: Text(
                      'ช่วยเหลือ & ความช่วยเหลือ',
                      style: styles(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w300,
                        color: Colors.black54,
                      ),
                    ),
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('กำลังพัฒนา')),
                      );
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.logout, color: Colors.red),
                    title: Text(
                      'ออกจากระบบ',
                      style: styles(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w300,
                        color: Colors.black54,
                      ),
                    ),
                    onTap: () => _logout(context),
                  ),
                ],
              ),
            ),

            SizedBox(height: 20.h),
          ],
        ),
      ),
    );
  }

  String _getAvatarInitial(String? text) {
    if (text == null || text.isEmpty) return '?';
    return text[0].toUpperCase();
  }
}
