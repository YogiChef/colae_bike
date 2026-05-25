// lib/tabs/explore_tab.dart
// ExploreTab: Main tab screen with BottomNavigationBar for Bike Box app
// Tabs: Home (orders), Map (tracking), Active Jobs, Earnings, Profile
// Adjusted for Bike Box - no cart badge, simple icons

import 'package:colae_bike/tabs/earnings_tab.dart';
import 'package:colae_bike/tabs/home/home_tab.dart';
import 'package:colae_bike/tabs/order_tab.dart';
import 'package:colae_bike/tabs/profile_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:iconly/iconly.dart';

class ExploreTab extends StatefulWidget {
  const ExploreTab({super.key});

  @override
  State<ExploreTab> createState() => _ExploreTabState();
}

class _ExploreTabState extends State<ExploreTab> {
  int pageIndex = 0; // Current tab index
  final bool _hideNavBar = false; // Toggle to hide nav (e.g., on scroll)

  final String? _riderId = FirebaseAuth.instance.currentUser?.uid; // Rider ID

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _onNavTap(int index) {
    setState(() {
      pageIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_riderId == null) {
      // Redirect to login if not authenticated
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('กรุณาเข้าสู่ระบบ'),
              ElevatedButton(
                onPressed: () {
                  // Navigate to login (implement as needed)
                },
                child: const Text('เข้าสู่ระบบ'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: IndexedStack(
        index: pageIndex,
        children: [
          const RiderHomePage(), // Tab 1: Map - Tracking
          const JobsHistoryPage(), // Tab 2: Active Jobs
          const EarningsPage(), // Tab 3: Earnings/History
          const ProfileTab(), // Tab 4: Profile
        ],
      ),
      bottomNavigationBar: _hideNavBar
          ? const SizedBox.shrink()
          : Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 8.0,
                    offset: Offset(0, -2),
                  ),
                ],
              ),
              child: BottomNavigationBar(
                type: BottomNavigationBarType.fixed, // Fixed layout
                currentIndex: pageIndex,
                onTap: _onNavTap,
                selectedItemColor: Colors.green, // Bike theme color
                unselectedItemColor: Colors.grey,
                backgroundColor: Colors.transparent,
                elevation: 0,
                // Label styles to prevent overflow
                selectedLabelStyle: TextStyle(
                  fontSize: 11.sp,
                  overflow: TextOverflow.ellipsis,
                ),
                unselectedLabelStyle: TextStyle(
                  fontSize: 10.sp,
                  overflow: TextOverflow.ellipsis,
                ),
                items: [
                  BottomNavigationBarItem(
                    icon: Icon(
                      pageIndex == 0 ? IconlyBold.home : IconlyLight.home,
                      size: 24.w,
                    ),
                    label: 'Home',
                  ),

                  BottomNavigationBarItem(
                    icon: Icon(
                      pageIndex == 1 ? Icons.history : Icons.history_outlined,
                      size: 24.w,
                    ),
                    label: 'Jobs',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(
                      pageIndex == 2 ? IconlyBold.chart : IconlyLight.chart,
                      size: 24.w,
                    ),
                    label: 'Earnings',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(
                      pageIndex == 3 ? IconlyBold.profile : IconlyLight.profile,
                      size: 24.w,
                    ),
                    label: 'Profile',
                  ),
                ],
              ),
            ),
    );
  }
}
