// RiderRegistrationScreen.dart - อัพเดต: progress, validation เพิ่ม, crop รูป
// ignore_for_file: use_build_context_synchronously, avoid_print

import 'dart:io';

import 'package:colae_bike/auth/waiting_approval_page.dart';
import 'package:colae_bike/services/service.dart';
import 'package:colae_bike/widgets/text_form_field_widget.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:intl/intl.dart';
import 'package:thai_address_picker/thai_address_picker.dart';

class RiderRegisterPage extends StatefulWidget {
  const RiderRegisterPage({super.key});

  @override
  State<RiderRegisterPage> createState() => _RiderRegisterPageState();
}

class _RiderRegisterPageState extends State<RiderRegisterPage> {
  final _formKey = GlobalKey<FormState>();
  int _currentStep = 0;
  bool _isUploading = false;
  double _uploadProgress = 0.0;
  String _currentUploadingFile = '';

  final _houseDetailController = TextEditingController();

  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _addressController = TextEditingController();
  final _referralCodeController = TextEditingController();
  DateTime? _birthDate;

  File? _facePhoto;
  File? _idCardImage;
  File? _houseRegistrationImage;
  File? _drivingLicenseImage;
  File? _vehicleBookImage;
  File? _insuranceImage;
  File? _medicalCertificateImage;
  File? _criminalRecordImage;
  final List<File> _vehiclePhotos = [];

  ThaiAddress? _selectedAddress;

  final ImagePicker _picker = ImagePicker();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _addressController.dispose();
    _referralCodeController.dispose();
    super.dispose();
  }

  Future<void> _selectBirthDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime(2000),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      final age = DateTime.now().difference(picked).inDays ~/ 365;
      if (age < 18) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ต้องอายุ 18 ปีขึ้นไปเท่านั้น')),
        );
        return;
      }
      setState(() => _birthDate = picked);
    }
  }

  Future<File?> _pickAndCropImage({bool fromCamera = false}) async {
    final XFile? xFile = await _picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1200,
    );
    if (xFile == null) return null;

    final CroppedFile? cropped = await ImageCropper().cropImage(
      sourcePath: xFile.path,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Crop รูปภาพ',
          toolbarColor: Colors.green,
          toolbarWidgetColor: Colors.white,
          initAspectRatio: CropAspectRatioPreset.original,
          lockAspectRatio: false,
        ),
        IOSUiSettings(title: 'Crop รูปภาพ'),
      ],
    );

    return cropped != null ? File(cropped.path) : null;
  }

  Future<String> _uploadFileWithProgress(File file, String folder) async {
    final String fileName =
        '${_auth.currentUser!.uid}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final Reference ref = _storage.ref().child('riders/$folder/$fileName');

    setState(() {
      _currentUploadingFile = fileName;
      _uploadProgress = 0.0;
    });

    final UploadTask task = ref.putFile(file);
    task.snapshotEvents.listen((TaskSnapshot snapshot) {
      if (mounted) {
        setState(() {
          _uploadProgress = snapshot.bytesTransferred / snapshot.totalBytes;
        });
      }
    });

    await task.whenComplete(() {});
    return await ref.getDownloadURL();
  }

  Future<void> _submitProfile() async {
    if (!_formKey.currentState!.validate()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('กรุณากรอกข้อมูลให้ครบถ้วน')),
        );
      }
      return;
    }

    if (_birthDate == null) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('กรุณาเลือกวันเกิด')));
      }
      return;
    }

    if (_selectedAddress == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('กรุณาเลือกที่อยู่ให้ครบ (จังหวัด-อำเภอ-ตำบล)'),
          ),
        );
      }
      return;
    }

    if (_facePhoto == null ||
        _idCardImage == null ||
        _drivingLicenseImage == null ||
        _medicalCertificateImage == null ||
        _criminalRecordImage == null ||
        _vehiclePhotos.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'ต้องอัพโหลดรูปถ่ายหน้า, บัตรประชาชน, ใบขับขี่, ใบรับรองแพทย์, ใบรับรองประวัติอาชญากรรม และรูปถ่ายรถอย่างน้อย 1 รูป',
            ),
          ),
        );
      }
      return;
    }

    setState(() {
      _isUploading = true;
      _uploadProgress = 0.0;
    });

    try {
      final uid = _auth.currentUser!.uid;
      print('Starting submit for UID: $uid');

      final Map<String, dynamic> riderData = {
        'uid': uid,
        'firstName': _firstNameController.text.trim(),
        'lastName': _lastNameController.text.trim(),
        'fullName':
            '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}',
        'houseDetail': _houseDetailController.text.trim(),
        'province': _selectedAddress!.provinceTh,
        'district': _selectedAddress!.districtTh,
        'subDistrict': _selectedAddress!.subDistrictTh,
        'postcode': _selectedAddress!.zipCode,
        'country': 'ประเทศไทย',
        'birthDate': Timestamp.fromDate(_birthDate!),
        'phoneNumber': _auth.currentUser!.phoneNumber ?? '',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'approved': false,
        'status': 'pending',
      };

      print('riderData prepared: $riderData');

      print('Uploading files...');

      riderData['facePhotoUrl'] = await _uploadFileWithProgress(
        _facePhoto!,
        'face',
      );
      riderData['idCardImageUrl'] = await _uploadFileWithProgress(
        _idCardImage!,
        'id_card',
      );
      riderData['drivingLicenseUrl'] = await _uploadFileWithProgress(
        _drivingLicenseImage!,
        'driving_license',
      );

      if (_houseRegistrationImage != null) {
        riderData['houseRegistrationUrl'] = await _uploadFileWithProgress(
          _houseRegistrationImage!,
          'house_reg',
        );
      }
      if (_vehicleBookImage != null) {
        riderData['vehicleBookUrl'] = await _uploadFileWithProgress(
          _vehicleBookImage!,
          'vehicle_book',
        );
      }
      if (_insuranceImage != null) {
        riderData['insuranceUrl'] = await _uploadFileWithProgress(
          _insuranceImage!,
          'insurance',
        );
      }
      if (_medicalCertificateImage != null) {
        riderData['medicalCertificateUrl'] = await _uploadFileWithProgress(
          _medicalCertificateImage!,
          'medical_certificate',
        );
      }
      if (_criminalRecordImage != null) {
        riderData['criminalRecordUrl'] = await _uploadFileWithProgress(
          _criminalRecordImage!,
          'criminal_record',
        );
      }

      List<String> vehiclePhotoUrls = [];
      for (int i = 0; i < _vehiclePhotos.length; i++) {
        final url = await _uploadFileWithProgress(
          _vehiclePhotos[i],
          'vehicle_photos',
        );
        vehiclePhotoUrls.add(url);
      }
      riderData['vehiclePhotos'] = vehiclePhotoUrls;

      print('Saving to Firestore...');
      await _firestore.collection('riders').doc(uid).set(riderData);
      print('Submit success!');

      final referralCode = _referralCodeController.text.trim().toUpperCase();
      if (referralCode.isNotEmpty) {
        try {
          final functions = FirebaseFunctions.instanceFor(
            region: 'asia-southeast1',
          );
          await functions.httpsCallable('registerReferral').call({
            'newUserId': uid,
            'referralCode': referralCode,
            'userType': 'rider',
          });
        } catch (e) {
          print('[REFERRAL] error: $e');
        }
      } else {
        try {
          final functions = FirebaseFunctions.instanceFor(
            region: 'asia-southeast1',
          );
          await functions.httpsCallable('generateReferralCodeForUser').call({
            'userId': uid,
            'userType': 'rider',
          });
        } catch (e) {
          print('[REFERRAL-GEN] error: $e');
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ส่งข้อมูลเรียบร้อย รอการตรวจสอบจากแอดมิน'),
            duration: Duration(seconds: 5),
          ),
        );

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const WaitingApprovalPage()),
        );
      }
    } catch (e, stackTrace) {
      print('Submit error: $e');
      print('Stack trace: $stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isUploading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'สมัคร Rider',
          style: styles(
            color: Colors.green,
            fontSize: 20.sp,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.green,
        elevation: 0,
        centerTitle: true,
      ),
      body: _isUploading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(),
                  SizedBox(height: 16.h),
                  Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Text(
                      'กำลังอัพโหลด$_currentUploadingFile...',
                      maxLines: 4,
                      style: styles(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w500,
                        color: Colors.green,
                      ),
                    ),
                  ),
                  SizedBox(height: 8.h),
                  Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: LinearProgressIndicator(
                      value: _uploadProgress,
                      backgroundColor: Colors.green,
                      minHeight: 6.h,
                    ),
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    '${(_uploadProgress * 100).toStringAsFixed(0)}%',
                    style: styles(
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w500,
                      color: Colors.green,
                    ),
                  ),
                ],
              ),
            )
          : Stepper(
              type: StepperType.vertical,
              currentStep: _currentStep,
              connectorThickness: 0,
              elevation: 0,
              margin: EdgeInsets.only(right: 20.w),
              onStepContinue: () {
                if (_currentStep < 2) {
                  if (_currentStep == 0 && !_formKey.currentState!.validate()) {
                    return;
                  }
                  setState(() => _currentStep++);
                } else {
                  _submitProfile();
                }
              },
              onStepCancel: () {
                if (_currentStep > 0) setState(() => _currentStep--);
              },
              controlsBuilder: (context, details) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (_currentStep > 0)
                      TextButton(
                        onPressed: details.onStepCancel,
                        child: Text(
                          'ย้อนกลับ',
                          style: styles(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w500,
                            color: Colors.deepOrange,
                          ),
                        ),
                      ),
                    ElevatedButton(
                      onPressed: details.onStepContinue,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8.r),
                        ),
                      ),
                      child: Text(
                        _currentStep == 2 ? 'ส่งข้อมูล' : 'ต่อไป',
                        style: styles(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w500,
                          color: Colors.deepOrange,
                        ),
                      ),
                    ),
                  ],
                );
              },
              steps: [
                Step(
                  title: const Text('ข้อมูลส่วนตัว & ที่อยู่'),

                  content: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ชื่อ-นามสกุล (เหมือนเดิม)
                        TextFormFieldWidget(
                          firstNameController: _firstNameController,
                          decoration: InputDecoration(
                            labelText: 'ชื่อจริง',
                            labelStyle: styles(
                              fontSize: 14.sp,
                              color: Colors.black54,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          validator: (v) =>
                              v!.trim().isEmpty ? 'กรุณากรอกชื่อ' : null,
                        ),
                        SizedBox(height: 12.h),
                        TextFormField(
                          controller: _lastNameController,
                          decoration: InputDecoration(
                            labelText: 'นามสกุล',
                            labelStyle: styles(
                              fontSize: 14,
                              color: Colors.black54,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          validator: (v) =>
                              v!.trim().isEmpty ? 'กรุณากรอกนามสกุล' : null,
                        ),
                        SizedBox(height: 12.h),

                        ListTile(
                          title: Text(
                            _birthDate == null
                                ? 'วันเกิด (ต้อง 18 ปีขึ้นไป)'
                                : 'วันเกิด: ${DateFormat('dd/MM/yyyy').format(_birthDate!)}',
                            style: styles(
                              fontSize: 14.sp,
                              color: Colors.black87,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          trailing: const Icon(Icons.calendar_today),
                          onTap: _selectBirthDate,
                        ),
                        SizedBox(height: 12.h),

                        // รูปถ่ายหน้า
                        _buildImageUploadButton(
                          label: 'ถ่ายรูปหน้าตรง',
                          imageFile: _facePhoto,
                          onPick: () async {
                            final file = await _pickAndCropImage(
                              fromCamera: true,
                            );
                            if (file != null) setState(() => _facePhoto = file);
                          },
                        ),
                        SizedBox(height: 12.h),
                        _buildImageUploadButton(
                          label: 'บัตรประชาชน',
                          imageFile: _idCardImage,
                          onPick: () async {
                            final file = await _pickAndCropImage();
                            if (file != null) {
                              setState(() => _idCardImage = file);
                            }
                          },
                        ),
                        SizedBox(height: 12.h),
                        _buildImageUploadButton(
                          label: 'สำเนาทะเบียนบ้าน',
                          imageFile: _houseRegistrationImage,
                          onPick: () async {
                            final file = await _pickAndCropImage();
                            if (file != null) {
                              setState(() => _houseRegistrationImage = file);
                            }
                          },
                        ),
                        SizedBox(height: 12.h),
                        Text(
                          'ที่อยู่ปัจจุบัน',
                          style: styles(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),

                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextFormField(
                              controller: _houseDetailController,
                              decoration: InputDecoration(
                                labelText: 'บ้านเลขที่ หมู่ ซอย ถนน',
                                labelStyle: styles(
                                  fontSize: 14.sp,
                                  color: Colors.black54,
                                  fontWeight: FontWeight.w500,
                                ),
                                border: OutlineInputBorder(),
                              ),
                              validator: (v) => v!.trim().isEmpty
                                  ? 'กรุณากรอกรายละเอียดที่อยู่'
                                  : null,
                            ),
                            SizedBox(height: 12.h),
                            ThaiAddressForm(
                              textStyle: styles(
                                fontSize: 14.sp,
                                color: Colors.black87,
                                fontWeight: FontWeight.w500,
                              ),

                              onChanged: (address) {
                                setState(() {});
                                if ((address.provinceTh ?? '').isEmpty) return;
                                if ((address.districtTh ?? '').isEmpty) return;
                                if ((address.subDistrictTh ?? '').isEmpty) {
                                  return;
                                }
                                if ((address.zipCode ?? '').isEmpty) return;
                                setState(() => _selectedAddress = address);
                              },
                              useThai: true,
                            ),

                            const SizedBox(height: 12),
                          ],
                        ),
                        SizedBox(height: 12.h),
                        TextFormField(
                          controller: _referralCodeController,
                          decoration: const InputDecoration(
                            labelText: 'รหัสแนะนำ (ถ้ามี)',
                            prefixIcon: Icon(Icons.card_giftcard),
                            border: OutlineInputBorder(),
                          ),
                          textCapitalization: TextCapitalization.characters,
                        ),
                      ],
                    ),
                  ),
                ),

                Step(
                  title: Text(
                    'เอกสารรถยนต์/มอเตอร์ไซค์',
                    style: styles(
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w500,
                      color: Colors.black87,
                    ),
                  ),
                  content: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildImageUploadButton(
                        label: 'ประวัติอาชญากรรม',
                        imageFile: _criminalRecordImage,
                        onPick: () async {
                          final file = await _pickAndCropImage();
                          if (file != null) {
                            setState(() => _criminalRecordImage = file);
                          }
                        },
                      ),
                      _buildImageUploadButton(
                        label: 'ใบรับรองแพทย์',
                        imageFile: _medicalCertificateImage,
                        onPick: () async {
                          final file = await _pickAndCropImage();
                          if (file != null) {
                            setState(() => _medicalCertificateImage = file);
                          }
                        },
                      ),
                      _buildImageUploadButton(
                        label: 'ใบขับขี่',
                        imageFile: _drivingLicenseImage,
                        onPick: () async {
                          final file = await _pickAndCropImage();
                          if (file != null) {
                            setState(() => _drivingLicenseImage = file);
                          }
                        },
                      ),

                      _buildImageUploadButton(
                        label: 'สำเนาเล่มรถ ',
                        imageFile: _vehicleBookImage,
                        onPick: () async {
                          final file = await _pickAndCropImage();
                          if (file != null) {
                            setState(() => _vehicleBookImage = file);
                          }
                        },
                      ),
                      _buildImageUploadButton(
                        label: 'พรบ.รถ ',
                        imageFile: _insuranceImage,
                        onPick: () async {
                          final file = await _pickAndCropImage();
                          if (file != null) {
                            setState(() => _insuranceImage = file);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                Step(
                  title: Text(
                    'รูปถ่ายรถยนต์/มอเตอร์ไซค์',
                    style: styles(
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w500,
                      color: Colors.black87,
                    ),
                  ),
                  content: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _vehiclePhotos.length < 4 || _vehiclePhotos.isEmpty
                          ? ElevatedButton.icon(
                              icon: const Icon(Icons.add_photo_alternate),
                              label: Text(
                                'เลือกหลายรูป (4 ด้าน)',
                                style: styles(
                                  fontSize: 16.sp,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.black87,
                                ),
                              ),
                              onPressed: () async {
                                final List<XFile> images = await _picker
                                    .pickMultiImage();
                                if (images.isNotEmpty) {
                                  List<File> croppedFiles = [];
                                  for (var img in images) {
                                    final cropped = await ImageCropper()
                                        .cropImage(sourcePath: img.path);
                                    if (cropped != null) {
                                      croppedFiles.add(File(cropped.path));
                                    }
                                  }
                                  if (croppedFiles.isNotEmpty) {
                                    setState(
                                      () => _vehiclePhotos.addAll(croppedFiles),
                                    );
                                  }
                                }
                              },
                            )
                          : const SizedBox.shrink(),
                      SizedBox(height: 16.h),
                      if (_vehiclePhotos.isNotEmpty)
                        Wrap(
                          spacing: 8.w,
                          runSpacing: 8.h,
                          children: _vehiclePhotos.map((file) {
                            return Stack(
                              children: [
                                Image.file(
                                  file,
                                  width: 100.w,
                                  height: 100.h,
                                  fit: BoxFit.cover,
                                ),
                                Positioned(
                                  top: 0,
                                  right: 0,
                                  child: IconButton(
                                    icon: const Icon(
                                      Icons.delete,
                                      color: Colors.red,
                                    ),
                                    onPressed: () => setState(
                                      () => _vehiclePhotos.remove(file),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildImageUploadButton({
    required String label,
    required File? imageFile,
    required VoidCallback onPick,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        imageFile == null
            ? ElevatedButton.icon(
                icon: const Icon(Icons.photo_size_select_actual_outlined),
                label: Text(
                  label,
                  style: styles(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w500,
                    color: Colors.black87,
                  ),
                ),
                onPressed: onPick,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green[100],
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                ),
              )
            : const SizedBox.shrink(),
        if (imageFile != null) ...[
          SizedBox(height: 8.h),
          Image.file(imageFile, height: 120.h, fit: BoxFit.cover),
          SizedBox(height: 8.h),
        ],
      ],
    );
  }
}
