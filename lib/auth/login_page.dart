// ignore_for_file: use_build_context_synchronously, avoid_print

import 'package:colae_bike/auth/rider_registor_station_page.dart';
import 'package:colae_bike/auth/waiting_approval_page.dart';
import 'package:colae_bike/services/service.dart';
import 'package:colae_bike/tabs/explore_tab.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:pinput/pinput.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _phoneController = TextEditingController();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  String? _verificationId;
  bool _isSendingOTP = false;
  int? _resendToken;
  DateTime? _lastSendTime;

  Future<void> _sendOTP() async {
    print('Entering _sendOTP()');
    if (_phoneController.text.isEmpty || _phoneController.text.length < 10) {
      print('Invalid phone length: ${_phoneController.text.length}');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณาใส่เบอร์โทรให้ถูกต้อง (10 หลัก)')),
      );
      return;
    }

    if (_lastSendTime != null &&
        DateTime.now().difference(_lastSendTime!).inSeconds < 30) {
      print('Throttle: Too soon since last send');
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('รอ 30 วินาทีก่อนส่งใหม่')));
      return;
    }
    _lastSendTime = DateTime.now();
    print('Throttle passed - Proceeding to send');

    setState(() => _isSendingOTP = true);

    try {
      String phoneNumber = '+66${_phoneController.text.substring(1)}';
      print('Sending OTP to: $phoneNumber');
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (PhoneAuthCredential credential) async {
          print('Auto-verification completed');

          await _auth.signInWithCredential(credential);
          _navigateToHome();
        },
        verificationFailed: (FirebaseAuthException e) {
          print('Verification failed: ${e.code} - ${e.message}');
          String errorMsg = 'ส่ง OTP ล้มเหลว: ';
          switch (e.code) {
            case 'invalid-phone-number':
              errorMsg += 'เบอร์โทรไม่ถูกต้อง';
              break;
            case 'too-many-requests':
              errorMsg += 'ส่งบ่อยเกินไป ลองใหม่ภายหลัง';
              break;
            default:
              errorMsg += e.message ?? 'ไม่ทราบสาเหตุ';
          }
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(errorMsg)));
        },
        codeSent: (String verificationId, int? resendToken) {
          print(
            'Code sent successfully! verificationId: $verificationId, resendToken: $resendToken',
          );

          _verificationId = verificationId;
          _resendToken = resendToken;
          _showOTPDialog();
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          print('Code auto-retrieval timeout: $verificationId');

          _verificationId = verificationId;
        },
      );
    } catch (e) {
      print('Catch error in _sendOTP: $e');
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e')));
    } finally {
      setState(() => _isSendingOTP = false);
    }
  }

  void _showOTPDialog() {
    final TextEditingController otpController = TextEditingController();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            'กรุณาใส่รหัส OTP',
            style: styles(
              fontSize: 18.sp,
              fontWeight: FontWeight.w600,
              color: Colors.green,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Pinput(
                controller: otpController,
                length: 6,
                keyboardType: TextInputType.phone,
                autofocus: true,
                defaultPinTheme: PinTheme(
                  width: 50.w,
                  height: 40.w,
                  textStyle: TextStyle(
                    fontSize: 22.sp,
                    color: Colors.black87,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                ),
                focusedPinTheme: PinTheme(
                  width: 50.w,
                  height: 40.w,
                  textStyle: TextStyle(
                    fontSize: 22.sp,
                    color: Colors.green,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.green, width: 2),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                ),
                submittedPinTheme: PinTheme(
                  width: 50.w,
                  height: 50.h,
                  textStyle: styles(
                    fontSize: 22.sp,
                    color: Colors.green,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.green),
                    borderRadius: BorderRadius.circular(12.r),
                    color: Colors.green.withOpacity(0.1),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.length != 6) {
                    return 'กรุณาใส่ OTP 6 หลัก';
                  }
                  return null;
                },
                onCompleted: (pin) {
                  print('OTP/PIN completed: $pin');
                },
                onChanged: (value) {
                  print('Phone input: $value');
                },
                pinputAutovalidateMode: PinputAutovalidateMode.onSubmit,
                showCursor: true,
                cursor: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(width: 22.w, height: 2.h, color: Colors.green),
                  ],
                ),
              ),
              SizedBox(height: 10.h),
              TextButton(
                onPressed: _resendToken != null
                    ? () => _resendOTP(setDialogState)
                    : null,
                child: Text(
                  'ส่ง OTP ใหม่',
                  style: styles(
                    fontSize: 14.sp,
                    color: _resendToken != null ? Colors.green : Colors.grey,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('ยกเลิก'),
            ),
            ElevatedButton(
              onPressed: () => _verifyOTP(otpController.text),
              child: const Text('ยืนยัน'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _resendOTP(StateSetter setDialogState) async {
    if (_resendToken == null || _phoneController.text.isEmpty) return;

    try {
      String phoneNumber = '+66${_phoneController.text.substring(1)}';
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        forceResendingToken: _resendToken!,
        verificationCompleted: (credential) async {
          await _auth.signInWithCredential(credential);
          _navigateToHome();
        },
        verificationFailed: (e) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('ส่ง OTP ใหม่ล้มเหลว: ${e.message}')),
          );
        },
        codeSent: (verificationId, resendToken) {
          _verificationId = verificationId;
          _resendToken = resendToken;
          setDialogState(() {});
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('ส่ง OTP ใหม่แล้ว')));
        },
        codeAutoRetrievalTimeout: (verificationId) {
          _verificationId = verificationId;
        },
      );
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e')));
    }
  }

  Future<void> _verifyOTP(String otp) async {
    if (_verificationId == null || otp.length != 6) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('กรุณาใส่ OTP ครบ 6 หลัก')));
      return;
    }

    try {
      PhoneAuthCredential credential = PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: otp,
      );
      await _auth.signInWithCredential(credential);
      Navigator.pop(context);
      _navigateToHome();
    } on FirebaseAuthException catch (e) {
      String errorMsg = 'OTP ไม่ถูกต้อง: ';
      switch (e.code) {
        case 'invalid-verification-code':
          errorMsg += 'รหัส OTP ผิดหรือหมดอายุ';
          break;
        case 'session-expired':
          errorMsg += 'เซสชันหมดอายุ ส่งใหม่';
          break;
        default:
          errorMsg += e.message ?? 'ไม่ทราบสาเหตุ';
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(errorMsg)));
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e')));
    }
  }

  Future<void> _navigateToHome() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('riders')
          .doc(uid)
          .get();

      if (!doc.exists) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const RiderRegisterPage()),
        );
        return;
      }

      final approved = doc.data()?['approved'] ?? false;

      if (!approved) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const WaitingApprovalPage()),
        );
        return;
      }

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const ExploreTab()),
      );
    } catch (e) {
      print('Check rider error: $e');
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e')));

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const RiderRegisterPage()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'เข้าสู่ระบบ',
          style: styles(
            fontSize: 20.sp,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: Padding(
        padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 32.h),
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Bike Box',
                style: styles(
                  fontSize: 28.sp,
                  fontWeight: FontWeight.bold,
                  color: Colors.green,
                ),
              ),
              Image.asset('images/rider.png', width: 200.w, height: 200.h),

              SizedBox(
                height: 72.h,
                child: TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  decoration: InputDecoration(
                    labelText: 'เบอร์โทร (เช่น 0812345678)',
                    labelStyle: styles(
                      fontSize: 14.sp,
                      color: Colors.black54,
                      fontWeight: FontWeight.w500,
                    ),
                    prefixText: '+66 ',
                    border: OutlineInputBorder(),
                    hintText: 'ใส่เบอร์โทร 10 หลัก (ไม่ต้องใส่ 0 หน้า)',
                  ),
                  onChanged: (value) {
                    print('Phone input: $value');
                  },
                ),
              ),
              SizedBox(height: 70.h),
              SizedBox(
                width: double.infinity,
                height: 45.h,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    padding: EdgeInsets.symmetric(horizontal: 12.h),
                  ),
                  onPressed: _isSendingOTP
                      ? null
                      : () {
                          print('Button pressed - Calling _sendOTP');
                          _sendOTP();
                        },

                  child: _isSendingOTP
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(
                          'เข้าสู่ระบบ',
                          style: styles(
                            fontSize: 16.sp,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
