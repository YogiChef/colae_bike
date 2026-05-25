import 'package:colae_bike/services/service.dart';
import 'package:colae_bike/tabs/explore_tab.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class WaitingApprovalPage extends StatefulWidget {
  const WaitingApprovalPage({super.key});

  @override
  State<WaitingApprovalPage> createState() => _WaitingApprovalPageState();
}

class _WaitingApprovalPageState extends State<WaitingApprovalPage> {
  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (uid == null) {
      return const Scaffold(body: Center(child: Text('ไม่พบผู้ใช้')));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'สถานะการสมัคร',
          style: styles(
            fontSize: 20.sp,
            fontWeight: FontWeight.w700,
            color: Colors.green,
          ),
        ),
        centerTitle: true,
        elevation: 0,
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('riders')
            .doc(uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(child: Text('ไม่พบข้อมูล Rider ของคุณ'));
          }

          final data = snapshot.data!.data() as Map<String, dynamic>;
          final bool approved = data['approved'] ?? false;
          final String fullName = data['fullName'] ?? 'Rider';
          final String facePhotoUrl = data['facePhotoUrl'] ?? '';

          if (approved) {
            // approved แล้ว → ไป home ทันที
            WidgetsBinding.instance.addPostFrameCallback((_) {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const ExploreTab()),
              );
            });
            return const SizedBox.shrink();
          }

          // ยังรอ approve → แสดง UI เดิม
          return Center(
            child: Padding(
              padding: const EdgeInsets.only(left: 24, right: 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 60.r,
                      backgroundColor: Colors.grey[300],
                      backgroundImage: facePhotoUrl.isNotEmpty
                          ? NetworkImage(facePhotoUrl)
                          : null,
                      child: facePhotoUrl.isEmpty
                          ? Icon(
                              Icons.person,
                              size: 80.r,
                              color: Colors.grey[600],
                            )
                          : null,
                    ),
                    SizedBox(height: 24.h),
                    Text(
                      'สวัสดี $fullName',
                      style: styles(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.w500,
                        color: Colors.indigo,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: 12.h),
                    Text(
                      'กำลังรอการอนุมัติ',
                      style: styles(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w700,
                        color: Colors.orange,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          'สถานะปัจจุบัน: ',
                          style: styles(
                            fontSize: 12,
                            height: 1.5,
                            color: Colors.black54,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          data['status'] == 'pending'
                              ? 'รอการอนุมัติ\n'
                              : 'ยืนดีด้วยคุณได้รับการอนุมัติแล้ว',
                          style: styles(
                            fontSize: 12,
                            height: 1.5,
                            fontWeight: FontWeight.w500,
                            color: data['status'] == 'pending'
                                ? Colors.red
                                : Colors.green,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'ข้อมูลของคุณถูกส่งเรียบร้อยแล้ว\n'
                      'ทีมงานกำลังตรวจสอบเอกสาร ใช้เวลาประมาณ 1-3 วันทำการ\n'
                      'คุณจะได้รับแจ้งเตือนเมื่อได้รับการอนุมัติ',
                      textAlign: TextAlign.center,
                      style: styles(
                        fontSize: 11,
                        height: 1.5,
                        color: Colors.red,
                      ),
                    ),
                    SizedBox(height: 12.h),
                    OutlinedButton.icon(
                      icon: Icon(
                        Icons.refresh,
                        color: Colors.green,
                        size: 24.r,
                      ),
                      label: Text(
                        'ตรวจสอบสถานะ',
                        style: styles(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w500,
                          color: Colors.green,
                        ),
                      ),
                      onPressed: () => setState(() {}),
                    ),
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () {
                        FirebaseAuth.instance.signOut();
                        Navigator.pushReplacementNamed(context, '/login');
                      },
                      child: Text(
                        'ออกจากระบบ',
                        style: styles(
                          color: Colors.indigo,
                          fontSize: 16.sp,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
