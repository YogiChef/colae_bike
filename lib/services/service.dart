import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

FirebaseAuth auth = FirebaseAuth.instance;
FirebaseFirestore firestore = FirebaseFirestore.instance;
FirebaseStorage storage = FirebaseStorage.instance;
Future<SharedPreferences> sharedPreferences = SharedPreferences.getInstance();
Position? currentPosition;
late GoogleMapController? mapController;
User? currentfuser;
String userDropOffAdress = '';
String cloudMessagingServerToken = ''; //Todo

double height = 825.h;
double width = 375.w;

Color mainColor = const Color.fromARGB(211, 61, 225, 124);

TextStyle styles({
  double? letterSpacing,
  double? fontSize,
  double? height,
  FontWeight? fontWeight = FontWeight.w400,
  Color? color = Colors.white,
  TextDecoration? decoration,
}) {
  return GoogleFonts.ibmPlexSansThaiLooped(
    height: height,
    letterSpacing: letterSpacing,
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
  );
}

TextStyle textstyles({
  double? letterSpacing,
  double? fontSize,
  double? height,
  FontWeight? fontWeight = FontWeight.w400,
  Color? color = Colors.black87,
}) {
  return TextStyle(
    height: height,
    letterSpacing: letterSpacing,
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
  );
}
