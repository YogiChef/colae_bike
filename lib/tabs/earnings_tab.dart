// earnings_page.dart

// ignore_for_file: use_build_context_synchronously, avoid_print

import 'package:colae_bike/services/service.dart';
import 'package:colae_bike/tabs/referral_dashboard_page.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';

class EarningsPage extends StatefulWidget {
  const EarningsPage({super.key});

  @override
  State<EarningsPage> createState() => _EarningsPageState();
}

class _EarningsPageState extends State<EarningsPage> {
  final String riderId = auth.currentUser!.uid;
  bool isDaily = true; // true = รายวัน, false = รายเดือน

  double totalEarnings = 0.0;
  int totalOrders = 0;

  List<FlSpot> chartSpots = [];
  List<String> bottomTitles = [];

  bool isLoading = true; // เพิ่มสถานะ loading เพื่อแสดงตอนโหลดข้อมูล

  @override
  void initState() {
    super.initState();
    _loadEarnings();
  }

  Future<void> _loadEarnings() async {
    setState(() {
      isLoading = true;
      chartSpots.clear();
      bottomTitles.clear();
    });

    final now = DateTime.now();
    final startDate = isDaily
        ? now.subtract(const Duration(days: 6)) // 7 วันล่าสุดรวมวันนี้
        : DateTime(now.year, now.month - 5, 1); // 6 เดือนล่าสุด

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('orders')
          .where('riderId', isEqualTo: riderId)
          .where('status', isEqualTo: 'delivered')
          .orderBy('deliveredAt', descending: true)
          .where(
            'deliveredAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate),
          )
          .get();

      print('พบจำนวนเอกสาร: ${snapshot.docs.length}');

      Map<DateTime, double> earningsMap = {};
      totalEarnings = 0.0;
      totalOrders = snapshot.docs.length;

      for (var doc in snapshot.docs) {
        final data = doc.data();

        final double earnings =
            (data['riderEarnings'] as num?)?.toDouble() ??
            (data['shippingCharge'] as num?)?.toDouble() ??
            0.0;

        final Timestamp? deliveredAt = data['deliveredAt'] as Timestamp?;
        if (deliveredAt == null) continue;

        final date = deliveredAt.toDate();
        final key = isDaily
            ? DateTime(date.year, date.month, date.day)
            : DateTime(date.year, date.month);

        earningsMap[key] = (earningsMap[key] ?? 0) + earnings;
        totalEarnings += earnings;
      }

      final sortedDates = earningsMap.keys.toList()..sort();

      chartSpots.clear();
      bottomTitles.clear();

      for (int i = 0; i < sortedDates.length; i++) {
        final date = sortedDates[i];
        final earnings = earningsMap[date] ?? 0.0;

        chartSpots.add(FlSpot(i.toDouble(), earnings));
        bottomTitles.add(
          isDaily
              ? DateFormat('d/M').format(date)
              : DateFormat('MMM yyyy').format(date),
        );
      }
    } catch (e) {
      print('Error loading earnings: $e'); // เพิ่ม print เพื่อ debug
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('เกิดข้อผิดพลาดในการโหลดรายได้: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'รายได้ของฉัน',
          style: styles(
            fontSize: 18.sp,
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: mainColor,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: RefreshIndicator(
        onRefresh: _loadEarnings,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(16.w),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Toggle รายวัน / รายเดือน
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _toggleButton('รายวัน', true),
                  SizedBox(width: 16.w),
                  _toggleButton('รายเดือน', false),
                ],
              ),

              SizedBox(height: 24.h),

              // สรุปยอด
              Row(
                children: [
                  _summaryCard(
                    'จำนวนงาน',
                    '$totalOrders งาน',
                    Icons.delivery_dining,
                    Colors.blue,
                  ),
                  SizedBox(width: 12.w),
                  _summaryCard(
                    'รายได้รวม',
                    '฿${totalEarnings.toStringAsFixed(2)}',
                    Icons.account_balance_wallet,
                    Colors.green,
                  ),
                ],
              ),
              SizedBox(height: 12.h),
              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ReferralDashboardPage(),
                  ),
                ),
                child: Card(
                  elevation: 8,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20.r),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: 12.h,
                      horizontal: 16.w,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.card_giftcard,
                          size: 40.sp,
                          color: Colors.orange,
                        ),
                        SizedBox(width: 12.w),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'รายได้แนะนำเพื่อน',
                              style: styles(
                                fontSize: 14.sp,
                                color: Colors.black87,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'ดูรายละเอียดและถอนเงิน',
                              style: styles(
                                fontSize: 12.sp,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Icon(Icons.chevron_right, color: Colors.grey[400]),
                      ],
                    ),
                  ),
                ),
              ),

              SizedBox(height: 12.h),

              // กราฟ
              Text(
                isDaily ? 'รายได้ 7 วันล่าสุด' : 'รายได้ 6 เดือนล่าสุด',
                style: styles(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.w600,
                  color: Colors.orange,
                ),
              ),
              SizedBox(height: 16.h),

              Container(
                height: 220.h,
                padding: EdgeInsets.all(16.w),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16.r),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : chartSpots.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.sentiment_dissatisfied,
                              size: 60.sp,
                              color: Colors.grey,
                            ),
                            SizedBox(height: 16.h),
                            Text(
                              'ยังไม่มีรายได้ในช่วงนี้',
                              style: styles(
                                fontSize: 16.sp,
                                color: Colors.grey[600],
                              ),
                            ),
                            Text(
                              'เริ่มรับงานเพื่อสะสมรายได้กันเลย!',
                              style: styles(
                                fontSize: 14.sp,
                                color: Colors.grey[500],
                              ),
                            ),
                          ],
                        ),
                      )
                    : BarChart(
                        BarChartData(
                          alignment: BarChartAlignment.spaceAround,
                          maxY: chartSpots.isEmpty
                              ? 100
                              : chartSpots
                                        .map((e) => e.y)
                                        .reduce((a, b) => a > b ? a : b) +
                                    50,
                          barTouchData: BarTouchData(
                            enabled: true,
                            touchTooltipData: BarTouchTooltipData(
                              getTooltipItem:
                                  (group, groupIndex, rod, rodIndex) {
                                    return BarTooltipItem(
                                      '฿${rod.toY.toStringAsFixed(0)}',
                                      const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    );
                                  },
                            ),
                          ),
                          titlesData: FlTitlesData(
                            show: true,
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 30.h,
                                getTitlesWidget: (value, meta) {
                                  final index = value.toInt();
                                  if (index < 0 ||
                                      index >= bottomTitles.length) {
                                    return const Text('');
                                  }
                                  return Padding(
                                    padding: EdgeInsets.only(top: 8.h),
                                    child: Text(
                                      bottomTitles[index],
                                      style: TextStyle(
                                        fontSize: 12.sp,
                                        color: Colors.black87,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            leftTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                          ),
                          gridData: const FlGridData(show: false),
                          borderData: FlBorderData(show: false),
                          barGroups: chartSpots.asMap().entries.map((entry) {
                            return BarChartGroupData(
                              x: entry.key,
                              barRods: [
                                BarChartRodData(
                                  toY: entry.value.y,
                                  color: Colors.green,
                                  width: 14.w,
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
              ),

              SizedBox(height: 22.h),

              if (totalOrders > 0)
                Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.emoji_events,
                        size: 60.sp,
                        color: Colors.amber,
                      ),
                      SizedBox(height: 12.h),
                      Text(
                        'เยี่ยมมาก! คุณทำสำเร็จแล้ว $totalOrders งาน',
                        style: styles(
                          fontSize: 20.sp,
                          fontWeight: FontWeight.bold,
                          color: Colors.green[700],
                        ),
                        textAlign: TextAlign.center,
                      ),
                      Text(
                        'รายได้รวมทั้งหมด ฿${totalEarnings.toStringAsFixed(2)}',
                        style: styles(fontSize: 18.sp, color: Colors.green),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toggleButton(String text, bool value) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (isDaily != value) {
            setState(() => isDaily = value);
            _loadEarnings();
          }
        },
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 8.h),
          decoration: BoxDecoration(
            color: isDaily == value ? Colors.green : Colors.grey[200],
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: Colors.green, width: 1.5),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: styles(
              fontSize: 16.sp,
              fontWeight: FontWeight.bold,
              color: isDaily == value ? Colors.white : Colors.green[800],
            ),
          ),
        ),
      ),
    );
  }

  Widget _summaryCard(String title, String value, IconData icon, Color color) {
    return Expanded(
      child: Card(
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20.r),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 12.w),
          child: Column(
            children: [
              Icon(icon, size: 56.sp, color: color),
              SizedBox(height: 12.h),
              Text(
                title,
                style: styles(
                  fontSize: 14.sp,
                  color: Colors.grey[700],
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 8.h),
              Text(
                value,
                style: TextStyle(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension on Object? {}
