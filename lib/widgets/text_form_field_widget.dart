// RiderRegistrationScreen.dart - อัพเดต: progress, validation เพิ่ม, crop รูป
// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';

class TextFormFieldWidget extends StatelessWidget {
  const TextFormFieldWidget({
    super.key,
    required TextEditingController firstNameController,
    this.textInputType = TextInputType.text,
    this.controller,
    this.prefixIcon,
    this.hintText,
    this.suffixIcon,
    required this.validator,
    this.onChanged,
    this.obscureText = false,
    required this.decoration,
  }) : _firstNameController = firstNameController;

  final TextEditingController _firstNameController;
  final TextInputType textInputType;
  final TextEditingController? controller;
  final Widget? prefixIcon;
  final String? hintText;
  final Widget? suffixIcon;
  final String? Function(String?) validator;
  final Function(String)? onChanged;
  final bool obscureText;
  final InputDecoration decoration;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _firstNameController,
      decoration: decoration,
      validator: validator,
    );
  }
}
