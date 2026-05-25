// rider_chat_page.dart
// ignore_for_file: use_build_context_synchronously, dead_code, unnecessary_underscores

import 'dart:async';
import 'dart:io';

import 'package:colae_bike/services/service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

final FirebaseAuth auth = FirebaseAuth.instance;
final FirebaseFirestore firestore = FirebaseFirestore.instance;

class RiderChatPage extends StatefulWidget {
  final String orderId;
  final String buyerId;
  final String buyerName;
  final String buyerPhone;

  const RiderChatPage({
    super.key,
    required this.orderId,
    required this.buyerId,
    required this.buyerName,
    required this.buyerPhone,
  });

  @override
  State<RiderChatPage> createState() => _RiderChatPageState();
}

class _RiderChatPageState extends State<RiderChatPage> {
  final TextEditingController _messageController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  late Stream<QuerySnapshot> _chatStream;
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();

  String riderName = 'ไรเดอร์';
  String riderPhoto = '';
  String buyerDisplayName = '';
  String buyerDisplayPhoto = '';

  StreamSubscription<DocumentSnapshot>? _buyerSubscription;

  @override
  void initState() {
    super.initState();
    _loadRiderData();
    _listenToBuyerData();
    _chatStream = firestore
        .collection('rider_chats')
        .where('orderId', isEqualTo: widget.orderId)
        .orderBy('chatDate', descending: true)
        .snapshots();

    _chatStream.listen((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _listenToBuyerData() {
    if (widget.buyerId.isEmpty) {
      return;
    }

    _buyerSubscription = firestore
        .collection('buyers')
        .doc(widget.buyerId)
        .snapshots()
        .listen((doc) {
          if (doc.exists) {
            final data = doc.data()!;
            final String name =
                data['fullName']?.toString() ?? widget.buyerName;
            final String photo = data['profileImage']?.toString() ?? '';

            setState(() {
              buyerDisplayName = name;
              buyerDisplayPhoto = photo;
            });
          } else {
            setState(() {
              buyerDisplayName = widget.buyerName;
            });
          }
        }, onError: (e) {});
  }

  @override
  void dispose() {
    _buyerSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadRiderData() async {
    final uid = auth.currentUser!.uid;
    final doc = await firestore.collection('riders').doc(uid).get();
    if (doc.exists) {
      final data = doc.data()!;
      setState(() {
        riderName = data['fullName']?.toString() ?? 'ไรเดอร์';
        riderPhoto = data['profileImage']?.toString() ?? '';
      });
    }
  }

  Future<void> _sendTextMessage() async {
    final message = _messageController.text.trim();
    if (message.isEmpty) return;

    await _sendMessage(message: message, messageType: 'text');
    _messageController.clear();
    _focusNode.unfocus();
  }

  Future<void> _sendImageMessage({required ImageSource source}) async {
    final XFile? pickedFile = await _picker.pickImage(
      source: source,
      imageQuality: 80,
      maxWidth: 1200,
    );

    if (pickedFile == null) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('กำลังอัพโหลดรูปภาพ...')));

    try {
      final String fileName =
          'rider_chats/${widget.orderId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final Reference ref = FirebaseStorage.instance.ref().child(fileName);
      final UploadTask uploadTask = ref.putFile(File(pickedFile.path));
      final TaskSnapshot snapshot = await uploadTask;
      final String downloadUrl = await snapshot.ref.getDownloadURL();

      await _sendMessage(imageUrl: downloadUrl, messageType: 'image');

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ส่งรูปภาพสำเร็จ')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('อัพโหลดล้มเหลว: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _sendMessage({
    String message = '',
    String? imageUrl,
    required String messageType,
  }) async {
    await firestore.collection('rider_chats').add({
      'orderId': widget.orderId,
      'riderId': auth.currentUser!.uid,
      'buyerId': widget.buyerId,
      'buyerName': widget.buyerName,
      'riderName': riderName,
      'riderPhoto': riderPhoto,
      'message': message,
      'imageUrl': imageUrl,
      'messageType': messageType,
      'senderId': auth
          .currentUser!
          .uid, // rider = true, buyer = false (ถ้า buyer ส่งในอนาคต)
      'chatDate': FieldValue.serverTimestamp(),
    });
  }

  Widget _buildMessageBubble(Map<String, dynamic> data, bool isMe) {
    final String? imageUrl = data['imageUrl'] as String?;
    final String? text = data['message'] as String?;

    Widget content;

    if (imageUrl != null && imageUrl.isNotEmpty) {
      content = InkWell(
        onTap: () => _zoomImage(imageUrl),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12.r),
          child: Image.network(
            imageUrl,
            height: 0.35.sh,
            width: 0.5.sw,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : const Center(child: CircularProgressIndicator()),
            errorBuilder: (_, __, ___) =>
                const Icon(Icons.broken_image, size: 50, color: Colors.red),
          ),
        ),
      );
    } else if (text != null && text.trim().isNotEmpty) {
      content = Padding(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 15.sp,
            color: isMe ? Colors.white : Colors.black87,
          ),
        ),
      );
    } else {
      content = const Text('[ไม่มีข้อความ]');
    }

    return Container(
      constraints: BoxConstraints(maxWidth: 0.75.sw),
      decoration: BoxDecoration(
        color: isMe ? Colors.green : Colors.grey.shade200,
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.buyerName,
          style: styles(
            fontSize: 18.sp,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.phone),
            onPressed: widget.buyerPhone.isNotEmpty
                ? () async {
                    final uri = Uri.parse('tel:${widget.buyerPhone}');
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri);
                    }
                  }
                : null,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _chatStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final docs = snapshot.data!.docs;

                return ListView.builder(
                  reverse: true,
                  controller: _scrollController,
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final data = docs[index].data() as Map<String, dynamic>;
                    final bool isMe = data['senderId'] == auth.currentUser!.uid;

                    return Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: 4.h,
                        horizontal: 8.w,
                      ),
                      child: Row(
                        mainAxisAlignment: isMe
                            ? MainAxisAlignment.end
                            : MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (!isMe)
                            CircleAvatar(
                              radius: 16.r,
                              backgroundColor: Colors.blue,
                              backgroundImage: buyerDisplayPhoto.isNotEmpty
                                  ? NetworkImage(buyerDisplayPhoto)
                                  : null,
                            ),
                          if (!isMe) SizedBox(width: 8.w),
                          Flexible(child: _buildMessageBubble(data, isMe)),
                          if (isMe) SizedBox(width: 8.w),
                          // if (isMe)
                          // CircleAvatar(
                          //   radius: 16.r,
                          //   backgroundImage: senderPhoto.isNotEmpty
                          //       ? NetworkImage(senderPhoto)
                          //       : null,
                          //   child: senderPhoto.isEmpty
                          //       ? Text(
                          //           senderName.isNotEmpty
                          //               ? senderName[0].toUpperCase()
                          //               : 'R',
                          //           style: const TextStyle(
                          //             color: Colors.white,
                          //           ),
                          //         )
                          //       : null,
                          // ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Container(
            padding: EdgeInsets.all(8.w),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(color: Colors.grey.withAlpha(51), blurRadius: 5),
              ],
            ),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.image_outlined, color: Colors.green),
                  onPressed: _showImageSourceDialog,
                ),
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    focusNode: _focusNode,
                    decoration: InputDecoration(
                      hintText: 'พิมพ์ข้อความ...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12.r),
                      ),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 16.w,
                        vertical: 6.h,
                      ),
                    ),
                    onSubmitted: (_) => _sendTextMessage(),
                  ),
                ),
                SizedBox(width: 8.w),
                FloatingActionButton(
                  mini: true,
                  backgroundColor: Colors.green,
                  onPressed: _sendTextMessage,
                  child: Icon(Icons.send, color: Colors.white, size: 20.r),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showImageSourceDialog() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('ถ่ายรูป'),
              onTap: () {
                Navigator.pop(context);
                _sendImageMessage(source: ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('เลือกจากแกลเลอรี'),
              onTap: () {
                Navigator.pop(context);
                _sendImageMessage(source: ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _zoomImage(String url) {
    showDialog(
      context: context,
      builder: (_) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: const Text('รูปภาพในแชท'),
            leading: IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: InteractiveViewer(
            child: Center(
              child: Image.network(
                url,
                loadingBuilder: (_, child, progress) => progress == null
                    ? child
                    : const CircularProgressIndicator(),
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.error, size: 60, color: Colors.red),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
