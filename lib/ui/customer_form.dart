import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/models.dart';
import 'widgets.dart';

/// Opens a credit account. Name, phone, address, CNIC number and CNIC photo
/// are all required.
Future<Customer?> addCustomer(BuildContext context, {String name = ''}) =>
    Navigator.of(context).push<Customer>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _CustomerForm(name: name),
      ),
    );

class _CustomerForm extends StatefulWidget {
  final String name;
  const _CustomerForm({required this.name});
  @override
  State<_CustomerForm> createState() => _CustomerFormState();
}

class _CustomerFormState extends State<_CustomerForm> {
  late final name = TextEditingController(text: widget.name);
  final phone = TextEditingController();
  final address = TextEditingController();
  final cnic = TextEditingController();
  final opening = TextEditingController();
  String photo = ''; // base64 JPEG
  bool tried = false; // show what is missing only after the first Save

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final f = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1200,
        imageQuality: 60,
      );
      if (f == null) return;
      final bytes = await f.readAsBytes();
      setState(() => photo = base64Encode(bytes));
    } catch (e) {
      if (mounted) toast(context, 'Photo: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = app.t;
    final cnicOk = formatCnic(cnic.text) != null;
    String? need(TextEditingController c) =>
        tried && c.text.trim().isEmpty ? t('required') : null;
    InputDecoration dec(String label, {String? error, String? hint}) =>
        InputDecoration(
          labelText: label,
          hintText: hint,
          errorText: error,
          border: const OutlineInputBorder(),
          filled: true,
          fillColor: Colors.white,
        );
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: Text(t('add_customer'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: name,
            style: const TextStyle(fontSize: 18),
            decoration: dec('${t('name')} *', error: need(name)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            style: const TextStyle(fontSize: 18),
            decoration: dec('${t('phone')} *', error: need(phone)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: address,
            maxLines: 2,
            style: const TextStyle(fontSize: 18),
            decoration: dec('${t('address')} *', error: need(address)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: cnic,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 18),
            decoration: dec(
              '${t('cnic')} *',
              hint: '12345-1234567-1',
              error: tried && !cnicOk ? t('cnic_wrong') : null,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${t('cnic_photo')} *',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: tried && photo.isEmpty ? const Color(0xFF9A2F1F) : kInk,
            ),
          ),
          const SizedBox(height: 8),
          if (photo.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                base64Decode(photo),
                height: 180,
                fit: BoxFit.cover,
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  icon: const Icon(Icons.photo_camera),
                  label: Text(t('take_photo')),
                  onPressed: () => _pickPhoto(ImageSource.camera),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  icon: const Icon(Icons.photo_library),
                  label: Text(t('gallery')),
                  onPressed: () => _pickPhoto(ImageSource.gallery),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: opening,
            keyboardType: TextInputType.number,
            decoration: dec(t('opening')),
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            onPressed: () {
              final ok =
                  name.text.trim().isNotEmpty &&
                  phone.text.trim().isNotEmpty &&
                  address.text.trim().isNotEmpty &&
                  cnicOk &&
                  photo.isNotEmpty;
              if (!ok) {
                setState(() => tried = true);
                return;
              }
              final c = Customer(
                id: newId(),
                name: name.text.trim(),
                phone: phone.text.trim(),
                address: address.text.trim(),
                cnic: formatCnic(cnic.text)!,
                cnicPhoto: photo,
                opening: toPaisa(opening.text),
              );
              app.run((s) => s.saveCustomer(c));
              Navigator.pop(context, c);
            },
            child: Text(t('save'), style: const TextStyle(fontSize: 18)),
          ),
        ],
      ),
    );
  }
}
