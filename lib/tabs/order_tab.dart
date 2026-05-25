// jobs_history_page.dart

// ignore_for_file: unnecessary_to_list_in_spreads

import 'package:colae_bike/services/service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';

class JobsHistoryPage extends StatefulWidget {
  const JobsHistoryPage({super.key});

  @override
  State<JobsHistoryPage> createState() => _JobsHistoryPageState();
}

class _JobsHistoryPageState extends State<JobsHistoryPage> {
  final String riderId = auth.currentUser!.uid;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'ประวัติการส่งงาน',
          style: styles(fontSize: 18.sp, fontWeight: FontWeight.w600),
        ),
        backgroundColor: mainColor,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('orders')
            .where('riderId', isEqualTo: riderId)
            .where('status', whereIn: ['delivered', 'cancelled'])
            .orderBy('deliveredAt', descending: true)
            .limit(50)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('เกิดข้อผิดพลาด: ${snapshot.error}'));
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.history, size: 80.sp, color: Colors.grey),
                  SizedBox(height: 16.h),
                  Text(
                    'ยังไม่มีประวัติการส่งงาน',
                    style: TextStyle(fontSize: 18.sp, color: Colors.grey[600]),
                  ),
                ],
              ),
            );
          }

          final docs = snapshot.data!.docs;

          // Group by วันที่
          Map<String, List<DocumentSnapshot>> groupedOrders = {};
          for (var doc in docs) {
            final data = doc.data() as Map<String, dynamic>;
            final Timestamp? deliveredAt = data['deliveredAt'] as Timestamp?;
            final String dateKey = deliveredAt != null
                ? DateFormat('dd/MM/yyyy').format(deliveredAt.toDate())
                : 'ไม่ระบุวันที่';

            groupedOrders.putIfAbsent(dateKey, () => []);
            groupedOrders[dateKey]!.add(doc);
          }

          return ListView.builder(
            padding: EdgeInsets.only(bottom: 12.h, top: 12.h),
            itemCount: groupedOrders.keys.length,
            itemBuilder: (context, index) {
              final dateKey = groupedOrders.keys.toList()[index];
              final orders = groupedOrders[dateKey]!;

              // นับรายได้วันนั้น
              double dayEarnings = 0.0;
              int dayCount = orders.length;
              for (var doc in orders) {
                final data = doc.data() as Map<String, dynamic>;
                final double earnings =
                    (data['riderEarnings'] as num?)?.toDouble() ??
                    (data['shippingCharge'] as num?)?.toDouble() ??
                    0.0; // fallback shippingCharge
                dayEarnings += earnings;
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 12.w,
                      vertical: 6.h,
                    ),
                    decoration: BoxDecoration(color: Colors.grey[300]),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          dateKey,
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w500,
                            color: Colors.black87,
                          ),
                        ),
                        Text(
                          '$dayCount งาน • ฿${dayEarnings.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w400,
                            color: Colors.deepOrange,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // รายการงานแต่ละอัน
                  ...orders.map((doc) => _buildJobCard(doc)).toList(),

                  SizedBox(height: 8.h),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildJobCard(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final String orderId = doc.id;
    final String status = data['status'] ?? 'unknown';
    final Map<String, dynamic> vi =
        (data['vendorInfo'] as Map<String, dynamic>?) ?? {};
    final Map<String, dynamic> bi =
        (data['buyerInfo'] as Map<String, dynamic>?) ?? {};
    final String bussinessName =
        vi['bussinessName']?.toString() ??
        data['bussinessName'] ??
        'ไม่ระบุร้าน';
    final String customerAddress =
        bi['address']?.toString() ??
        data['address'] ??
        'ไม่ระบุที่อยู่ลูกค้า';
    // final double shippingCharge =
    //     (data['shippingCharge'] as num?)?.toDouble() ?? 0.0;
    final double riderEarnings =
        (data['riderEarnings'] as num?)?.toDouble() ??
        (data['shippingCharge'] as num?)?.toDouble() ??
        0.0;

    final Timestamp? acceptedAt = data['acceptedAt'] as Timestamp?;
    final Timestamp? pickedUpAt = data['pickedUpAt'] as Timestamp?;
    final Timestamp? deliveredAt = data['deliveredAt'] as Timestamp?;

    final String timeInfo = [
      if (acceptedAt != null) DateFormat('HH:mm').format(acceptedAt.toDate()),
      if (pickedUpAt != null) DateFormat('HH:mm').format(pickedUpAt.toDate()),
      if (deliveredAt != null) DateFormat('HH:mm').format(deliveredAt.toDate()),
    ].join(' → ');

    return Card(
      margin: EdgeInsets.only(bottom: 2.h),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4.r)),
      child: Padding(
        padding: EdgeInsets.all(16.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  orderId,
                  maxLines: 2,
                  style: styles(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w500,
                    color: Colors.black54,
                  ),
                ),
                Spacer(),
                Text(
                  status == 'delivered' ? 'ส่งสำเร็จ' : 'ยกเลิกงาน',
                  style: styles(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w600,
                    color: status == 'delivered' ? Colors.green : Colors.red,
                  ),
                ),
              ],
            ),

            Row(
              children: [
                Icon(
                  status == 'delivered' ? Icons.store : Icons.store,
                  size: 20.sp,
                  color: status == 'delivered' ? Colors.black87 : Colors.red,
                ),
                SizedBox(width: 6.w),
                Text(
                  bussinessName,
                  style: styles(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w400,
                    color: status == 'delivered' ? Colors.black87 : Colors.red,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Icon(
                  status == 'delivered' ? Icons.location_on : Icons.location_on,
                  size: 20.sp,
                  color: status == 'delivered' ? Colors.black87 : Colors.red,
                ),
                SizedBox(width: 6.w),
                Text(
                  customerAddress,
                  style: styles(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w400,
                    color: status == 'delivered' ? Colors.black87 : Colors.red,
                  ),
                ),
              ],
            ),

            Row(
              children: [
                Text(
                  '฿ ${riderEarnings.toStringAsFixed(2)}',
                  style: styles(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w400,
                    color: status == 'delivered' ? Colors.black54 : Colors.red,
                  ),
                ),
                Spacer(),
                Text(
                  timeInfo,
                  style: styles(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w400,
                    color: status == 'delivered' ? Colors.black87 : Colors.red,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
