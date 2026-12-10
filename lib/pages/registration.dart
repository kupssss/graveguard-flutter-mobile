import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../components/data.dart';
import '../theme/app_theme.dart';

const int _kLeaseYears = 5;
const String _kLeaseFee = '₱5,000.00';
const int _kMaxUploadBytes = 5 * 1024 * 1024;

enum RegPurpose { visitor, reserve, manage }

enum _Step { purpose, identity, details, account }

enum _Src { camera, gallery, file }

const Map<String, List<String>> _proofByRelation = {
  'Spouse': [
    'PSA Marriage Certificate',
    'Death Certificate (you are the informant)'
  ],
  'Child': [
    'Your PSA Birth Certificate (deceased listed as parent)',
    'Death Certificate (you are the informant)'
  ],
  'Parent': ["Deceased's PSA Birth Certificate (you listed as parent)"],
  'Sibling': [
    'PSA Birth Certificates of both (same parents)',
    'Affidavit of Kinship (notarized)'
  ],
  'Grandchild': [
    'PSA Birth Certificates showing lineage',
    'Affidavit of Kinship (notarized)'
  ],
  'Grandparent': [
    'PSA Birth Certificates showing lineage',
    'Affidavit of Kinship (notarized)'
  ],
  'Niece / Nephew': [
    'Affidavit of Kinship (notarized)',
    'PSA Birth Certificates showing lineage'
  ],
  'Other relative': [
    'Affidavit of Kinship (notarized)',
    'Barangay Certificate of Relationship'
  ],
  'Legal representative': [
    'Special Power of Attorney',
    'Court Order / Letters of Administration'
  ],
};

const Map<String, String> _relationToKey = {
  'Spouse': 'spouse',
  'Child': 'child',
  'Parent': 'parent',
  'Sibling': 'sibling',
  'Grandchild': 'grandchild',
  'Grandparent': 'grandparent',
  'Niece / Nephew': 'niece_nephew',
  'Other relative': 'other_relative',
  'Legal representative': 'legal_rep',
};

const Map<String, String> _proofDocToKey = {
  'PSA Marriage Certificate': 'psa_marriage',
  'Your PSA Birth Certificate (deceased listed as parent)': 'psa_birth',
  "Deceased's PSA Birth Certificate (you listed as parent)": 'psa_birth',
  'Death Certificate (you are the informant)': 'death_cert_informant',
  'PSA Birth Certificates of both (same parents)': 'psa_birth',
  'PSA Birth Certificates showing lineage': 'psa_birth',
  'Affidavit of Kinship (notarized)': 'affidavit_kinship',
  'Barangay Certificate of Relationship': 'barangay_cert',
  'Special Power of Attorney': 'spa',
  'Court Order / Letters of Administration': 'court_order',
  'Lease receipt issued in your name': 'lease_receipt',
};

const Map<String, String> _idTypeToKey = {
  'PhilSys National ID': 'philsys',
  "Driver's License": 'drivers_license',
  'Passport': 'passport',
  'UMID': 'umid',
  'SSS ID': 'sss',
  'PRC ID': 'prc',
  "Voter's ID": 'voters',
  'Postal ID': 'postal',
  'Senior Citizen ID': 'senior',
};

const Map<String, String> _civilToKey = {
  'Single': 'single',
  'Married': 'married',
  'Widowed': 'widowed',
  'Separated': 'separated',
};

const Map<String, String> _clusterToKey = {
  'No preference': 'none',
  'Cluster 1': '1',
  'Cluster 2': '2',
  'Cluster 3': '3',
  'Cluster 4': '4',
};

const Map<String, String> _paymentToKey = {
  'Cash at the office': 'cash_office',
  'Bank transfer': 'bank_transfer',
  'Check': 'check',
  'GCash / E-Wallet': 'gcash',
};

const Map<String, String> _reserveForToKey = {
  'Myself': 'myself',
  'A loved one who passed': 'loved_one',
  'My family': 'family',
};

const List<String> _idTypes = [
  'PhilSys National ID',
  "Driver's License",
  'Passport',
  'UMID',
  'SSS ID',
  'PRC ID',
  "Voter's ID",
  'Postal ID',
  'Senior Citizen ID',
];

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _fmtDate(DateTime d) => '${_months[d.month - 1]} ${d.day}, ${d.year}';

String _isoDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

bool _isImagePath(String path) {
  final p = path.toLowerCase();
  return p.endsWith('.jpg') ||
      p.endsWith('.jpeg') ||
      p.endsWith('.png') ||
      p.endsWith('.heic') ||
      p.endsWith('.webp');
}

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({super.key});

  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage>
    with SingleTickerProviderStateMixin {
  static const bool _enforceValidation = true;

  final _scroll = ScrollController();
  final ImagePicker _imagePicker = ImagePicker();
  late final AnimationController _entrance;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  final Map<_Step, GlobalKey<FormState>> _keys = {
    for (final s in _Step.values) s: GlobalKey<FormState>(),
  };
  final Map<String, TextEditingController> _c = {};
  final Map<String, String?> _sel = {};
  final Map<String, File> _files = {};
  final Map<String, DateTime> _dates = {};

  RegPurpose? _purpose;
  int _i = 0;
  bool _forward = true;
  bool _submitting = false;
  bool _picking = false;
  bool _obscure1 = true;
  bool _obscure2 = true;
  int _plots = 1;
  bool _agreeTerms = false;
  bool _agreePrivacy = false;
  bool _declare = false;

  TextEditingController _ctl(String k) =>
      _c.putIfAbsent(k, () => TextEditingController());

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fade = CurvedAnimation(parent: _entrance, curve: Curves.easeOut);
    _slide = Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
        .animate(CurvedAnimation(
            parent: _entrance, curve: Curves.easeOutCubic));
    _entrance.forward();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _scroll.dispose();
    _entrance.dispose();
    super.dispose();
  }

  bool get _kyc => _purpose != null && _purpose != RegPurpose.visitor;

  List<_Step> get _flow => _purpose == RegPurpose.visitor
      ? const [_Step.purpose, _Step.identity, _Step.account]
      : const [_Step.purpose, _Step.identity, _Step.details, _Step.account];

  String _label(_Step s) {
    switch (s) {
      case _Step.purpose:
        return 'Purpose';
      case _Step.identity:
        return 'Identity';
      case _Step.details:
        return _purpose == RegPurpose.manage ? 'Proof' : 'Plot';
      case _Step.account:
        return 'Account';
    }
  }

  String get _firstName => _ctl('first').text.trim();

  void _go(int delta) {
    setState(() {
      _forward = delta > 0;
      _i += delta;
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut);
    }
  }

  void _back() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_i > 0) {
      _go(-1);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _next() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final step = _flow[_i];

    if (step == _Step.purpose && _purpose == null) {
      await showStatusDialog(
        context,
        kind: DialogKind.info,
        title: 'Choose how you’ll use GraveGuard',
        message:
            'Pick the option that fits you best. It decides which details we ask for next.',
        primaryLabel: 'Got it',
      );
      return;
    }

    if (_enforceValidation) {
      final form = _keys[step]!.currentState;
      if (form != null && !form.validate()) {
        await showStatusDialog(
          context,
          kind: DialogKind.error,
          title: 'Some details need fixing',
          message:
              'A few fields are empty or not in the right format. The ones to fix are marked in red.',
          primaryLabel: 'Review fields',
        );
        return;
      }
      if (step == _Step.details && _purpose == RegPurpose.manage && !_declare) {
        await showStatusDialog(
          context,
          kind: DialogKind.error,
          title: 'Confirm your declaration',
          message:
              'Please confirm that the relationship details you gave are true before continuing.',
          primaryLabel: 'Okay',
        );
        return;
      }
      if (step == _Step.account && (!_agreeTerms || !_agreePrivacy)) {
        await showStatusDialog(
          context,
          kind: DialogKind.error,
          title: 'Agreement needed',
          message:
              'Please accept the Terms of Service and the Data Privacy consent to create your account.',
          primaryLabel: 'Okay',
        );
        return;
      }
    }

    if (_i == _flow.length - 1) {
      await _submit();
    } else {
      _go(1);
    }
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);

    final manage = _purpose == RegPurpose.manage;
    final reserve = _purpose == RegPurpose.reserve;
    final kyc = _kyc;

    final deathDate = _dates['dDeath'] ?? _dates['rDeath'];

    final fields = <String, String>{
      'purpose': _purpose!.name,
      'first_name': _ctl('first').text.trim(),
      'middle_name': _ctl('middle').text.trim(),
      'last_name': _ctl('last').text.trim(),
      'suffix': _ctl('suffix').text.trim(),
      'birth_date': _dates['birth'] == null ? '' : _isoDate(_dates['birth']!),
      'sex': _sel['sex'] == 'Male' ? 'M' : (_sel['sex'] == 'Female' ? 'F' : ''),
      'civil_status': _civilToKey[_sel['civil']] ?? '',
      'nationality': _ctl('nation').text.trim(),
      'mobile': _ctl('mobile').text.trim(),
      'email': _ctl('email').text.trim(),
      'street': _ctl('street').text.trim(),
      'barangay': _ctl('barangay').text.trim(),
      'city': _ctl('city').text.trim(),
      'province': _ctl('province').text.trim(),
      'zip_code': _ctl('zip').text.trim(),
      'id_type': _idTypeToKey[_sel['idType']] ?? '',
      'id_number': _ctl('idNo').text.trim(),
      'reserve_for': reserve ? (_reserveForToKey[_sel['reserveFor']] ?? '') : '',
      'deceased_id': reserve ? (_sel['deceasedId'] ?? '') : '',
      'deceased_name': reserve ? (_sel['deceasedName'] ?? '') : '',
      'relationship': manage
          ? (_relationToKey[_sel['relationship']] ?? '')
          : (reserve ? (_relationToKey[_sel['rRelation']] ?? '') : ''),
      'preferred_cluster': reserve ? (_clusterToKey[_sel['cluster']] ?? '') : '',
      'num_plots': reserve ? _plots.toString() : '',
      'payment_method': reserve ? (_paymentToKey[_sel['pay']] ?? '') : '',
      'reservation_notes': reserve ? _ctl('rNotes').text.trim() : '',
      'grave_id': manage ? (_sel['graveId'] ?? '') : '',
      'deceased_birth_date':
          manage && _dates['dBirth'] != null ? _isoDate(_dates['dBirth']!) : '',
      'deceased_death_date': (manage || reserve) && deathDate != null
          ? _isoDate(deathDate)
          : '',
      'plot_cluster': manage ? _ctl('pCluster').text.trim() : '',
      'plot_column': manage ? _ctl('pCol').text.trim() : '',
      'plot_row': manage ? _ctl('pRow').text.trim() : '',
      'proof_doc_type':
          manage ? (_proofDocToKey[_sel['proofDoc']] ?? '') : '',
      'proof_name_on_doc': manage ? _ctl('proofName').text.trim() : '',
      'password': _ctl('pass').text,
      'agreed_terms': _agreeTerms.toString(),
      'agreed_privacy': _agreePrivacy.toString(),
    };

    final files = <String, File>{};
    if (kyc) {
      if (_files['id_front'] != null) files['id_front'] = _files['id_front']!;
      if (_files['selfie'] != null) files['selfie'] = _files['selfie']!;
    }
    if (manage && _files['proof'] != null) files['proof'] = _files['proof']!;

    RegistrationResult result;
    try {
      result = await RegistrationApi.submit(fields: fields, files: files);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      await showStatusDialog(
        context,
        kind: DialogKind.error,
        title: 'Could not submit',
        message: 'Something went wrong while sending your registration. '
            'Please check your connection and try again.',
        primaryLabel: 'Okay',
      );
      return;
    }

    if (!mounted) return;
    setState(() => _submitting = false);

    if (!result.ok) {
      final detail = _formatServerErrors(result);
      await showStatusDialog(
        context,
        kind: DialogKind.error,
        title: 'Could not submit',
        message: detail ??
            result.networkError ??
            result.message ??
            'Please try again.',
        primaryLabel: 'Okay',
      );
      return;
    }

    final name = _firstName.isEmpty ? 'there' : _firstName;
    final approved = result.status == 'approved';

    final title = approved
        ? 'Welcome, $name!'
        : (_purpose == RegPurpose.reserve
            ? 'Reservation request received'
            : 'Verification in progress');

    await showStatusDialog(
      context,
      kind: DialogKind.success,
      title: title,
      message: result.message ?? 'Your registration was submitted.',
      reference: result.referenceNo,
      bullets: approved
          ? const [
              'You can log in right away.',
              'Reserving plots and managing a grave need KYC.',
            ]
          : const [
              'Check your email for the decision.',
              'Keep your reference number for follow-up.',
            ],
      primaryLabel: 'Go to login',
    );

    if (!mounted) return;
    Navigator.of(context).pop();
  }

  String? _formatServerErrors(RegistrationResult result) {
    final errors = result.errors;
    if (errors == null || errors.isEmpty) return null;
    final lines = <String>[];
    errors.forEach((field, value) {
      final label = field.replaceAll('_', ' ');
      final msg = value is List ? value.join(', ') : value.toString();
      lines.add('• $label: $msg');
    });
    return lines.join('\n');
  }

  InputDecoration _deco({
    required String label,
    required IconData icon,
    String? hint,
    String? prefixText,
    Widget? suffix,
  }) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefixText,
      prefixStyle: const TextStyle(
        color: AppColors.navy,
        fontWeight: FontWeight.w700,
        fontSize: 14.5,
      ),
      hintStyle: TextStyle(
        color: AppColors.textMuted.withOpacity(0.7),
        fontSize: 13.5,
      ),
      counterText: '',
      labelStyle: const TextStyle(
        color: AppColors.textMuted,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
      ),
      floatingLabelStyle: const TextStyle(
        color: AppColors.navy,
        fontWeight: FontWeight.w800,
      ),
      errorStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
      prefixIcon: Icon(icon, color: AppColors.navy, size: 20),
      suffixIcon: suffix,
      filled: true,
      fillColor: AppColors.offWhite,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      enabledBorder: border(AppColors.navy.withOpacity(0.10)),
      focusedBorder: border(AppColors.navy, 1.6),
      errorBorder: border(AppColors.accentRed),
      focusedErrorBorder: border(AppColors.accentRed, 1.6),
    );
  }

  static const _inputStyle = TextStyle(
    color: AppColors.navy,
    fontWeight: FontWeight.w600,
    fontSize: 14.5,
  );

  Widget _tf(
    String key,
    String label,
    IconData icon, {
    TextInputType? type,
    TextCapitalization caps = TextCapitalization.words,
    bool required = true,
    String? hint,
    String? prefixText,
    List<TextInputFormatter>? formatters,
    String? Function(String v)? extra,
    int maxLines = 1,
    int? maxLength,
    List<String>? autofill,
    TextInputAction action = TextInputAction.next,
  }) {
    return TextFormField(
      controller: _ctl(key),
      keyboardType: maxLines > 1 ? TextInputType.multiline : type,
      textCapitalization: caps,
      textInputAction: maxLines > 1 ? TextInputAction.newline : action,
      inputFormatters: formatters,
      maxLines: maxLines,
      maxLength: maxLength,
      autofillHints: autofill,
      style: _inputStyle,
      decoration: _deco(
        label: required ? label : '$label (optional)',
        icon: icon,
        hint: hint,
        prefixText: prefixText,
      ),
      validator: (v) {
        final s = (v ?? '').trim();
        if (s.isEmpty) return required ? 'This field is required' : null;
        return extra?.call(s);
      },
    );
  }

  Widget _dateField(
    String key,
    String label, {
    required DateTime first,
    required DateTime last,
    bool required = true,
    int? minAge,
  }) {
    return TextFormField(
      controller: _ctl(key),
      readOnly: true,
      style: _inputStyle,
      decoration: _deco(
        label: required ? label : '$label (optional)',
        icon: Icons.event_rounded,
        suffix: const Icon(Icons.arrow_drop_down_rounded,
            color: AppColors.textMuted),
      ),
      onTap: () async {
        FocusManager.instance.primaryFocus?.unfocus();
        var initial = _dates[key] ?? last;
        if (initial.isAfter(last)) initial = last;
        if (initial.isBefore(first)) initial = first;
        final picked = await showDatePicker(
          context: context,
          initialDate: initial,
          firstDate: first,
          lastDate: last,
          helpText: label,
          builder: (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(
                primary: AppColors.navy,
                onPrimary: AppColors.white,
                onSurface: AppColors.navy,
              ),
            ),
            child: child!,
          ),
        );
        if (picked != null) {
          setState(() {
            _dates[key] = picked;
            _ctl(key).text = _fmtDate(picked);
          });
        }
      },
      validator: (v) {
        if ((v ?? '').isEmpty) return required ? 'Select a date' : null;
        final d = _dates[key];
        if (minAge != null && d != null) {
          final now = DateTime.now();
          var age = now.year - d.year;
          if (DateTime(now.year, d.month, d.day).isAfter(now)) age--;
          if (age < minAge) return 'You must be at least $minAge years old';
        }
        return null;
      },
    );
  }

  Widget _dd(
    String key,
    String label,
    IconData icon,
    List<String> items, {
    bool required = true,
    ValueChanged<String?>? onChanged,
  }) {
    return DropdownButtonFormField<String>(
      key: ValueKey('$key-${items.length}-${items.isEmpty ? '' : items.first}'),
      value: items.contains(_sel[key]) ? _sel[key] : null,
      isExpanded: true,
      icon: const Icon(Icons.arrow_drop_down_rounded,
          color: AppColors.textMuted),
      dropdownColor: AppColors.white,
      borderRadius: BorderRadius.circular(14),
      style: _inputStyle,
      decoration: _deco(
        label: required ? label : '$label (optional)',
        icon: icon,
      ),
      items: [
        for (final i in items)
          DropdownMenuItem(
            value: i,
            child: Text(i, overflow: TextOverflow.ellipsis, maxLines: 1),
          ),
      ],
      onChanged: (v) {
        setState(() => _sel[key] = v);
        onChanged?.call(v);
      },
      validator: (v) => required && v == null ? 'Please choose one' : null,
    );
  }

  Widget _g([double h = 14]) => SizedBox(height: h);

  Widget _row2(Widget a, Widget b) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: a),
          const SizedBox(width: 10),
          Expanded(child: b)
        ],
      );

  Widget _section(String text, {IconData? icon}) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 12),
      child: Row(
        children: [
          Container(width: 3, height: 16, color: AppColors.accentRed),
          const SizedBox(width: 8),
          if (icon != null) ...[
            Icon(icon, size: 16, color: AppColors.navy),
            const SizedBox(width: 6),
          ],
          Text(
            text,
            style: const TextStyle(
              color: AppColors.navy,
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepHeader(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Step ${_i + 1} of ${_flow.length}',
            style: const TextStyle(
              color: AppColors.accentRed,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.navy,
              fontSize: 24,
              fontWeight: FontWeight.w900,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 13,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _note(IconData icon, String text, {bool danger = false}) {
    final color = danger ? AppColors.accentRed : AppColors.navy;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.14)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontSize: 12.5,
                height: 1.45,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<_Src?> _chooseSource({
    required bool selfie,
    required bool allowFile,
  }) {
    Widget tile(IconData icon, String title, String sub, _Src value) {
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.navy.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: AppColors.navy, size: 22),
        ),
        title: Text(title,
            style: const TextStyle(
                color: AppColors.navy,
                fontWeight: FontWeight.w800,
                fontSize: 14.5)),
        subtitle: Text(sub,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
        onTap: () => Navigator.of(context).pop(value),
      );
    }

    return showModalBottomSheet<_Src>(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppColors.navy.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              tile(
                Icons.photo_camera_rounded,
                selfie ? 'Take a selfie' : 'Take a photo',
                selfie
                    ? 'Opens the front camera'
                    : 'Use your camera for a fresh shot',
                _Src.camera,
              ),
              tile(
                Icons.photo_library_rounded,
                'Choose from gallery',
                'Pick an existing photo',
                _Src.gallery,
              ),
              if (allowFile)
                tile(
                  Icons.folder_open_rounded,
                  'Browse files',
                  'PDF, JPG or PNG',
                  _Src.file,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<File?> _pickFrom(_Src src, {required bool selfie}) async {
    switch (src) {
      case _Src.camera:
        final x = await _imagePicker.pickImage(
          source: ImageSource.camera,
          preferredCameraDevice:
              selfie ? CameraDevice.front : CameraDevice.rear,
          maxWidth: 1800,
          maxHeight: 1800,
          imageQuality: 85,
        );
        return x == null ? null : File(x.path);
      case _Src.gallery:
        final x = await _imagePicker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1800,
          maxHeight: 1800,
          imageQuality: 85,
        );
        return x == null ? null : File(x.path);
      case _Src.file:
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'],
          allowMultiple: false,
          withData: false,
        );
        final path = result?.files.single.path;
        return path == null ? null : File(path);
    }
  }

  Future<File?> _pickSource({
    required bool selfie,
    required bool allowFile,
  }) async {
    final src = await _chooseSource(selfie: selfie, allowFile: allowFile);
    if (src == null || !mounted) return null;

    File? file;
    try {
      file = await _pickFrom(src, selfie: selfie);
    } on MissingPluginException {
      await _uploadError(
          'The picker plugin isn’t loaded yet. Fully stop the app and run it '
          'again. A hot reload or hot restart is not enough after adding a package.');
      return null;
    } on PlatformException catch (e) {
      debugPrint('Picker error: ${e.code} / ${e.message}');
      final code = e.code.toLowerCase();
      final denied = code.contains('denied') || code.contains('permission');

      if (denied) {
        await _uploadError(
            'GraveGuard doesn’t have permission to use your camera or photos. '
            'Allow access in your phone’s Settings and try again.');
        return null;
      }

      if (src == _Src.camera) {
        try {
          file = await _pickFrom(_Src.gallery, selfie: selfie);
        } on PlatformException catch (e2) {
          await _uploadError(
              'Camera and gallery both failed.\n\nCamera: ${e.code}\nGallery: ${e2.code}');
          return null;
        }
      } else {
        await _uploadError('Error code: ${e.code}\n${e.message ?? ''}');
        return null;
      }
    } catch (e) {
      debugPrint('Picker error: $e');
      await _uploadError('Unexpected error: $e');
      return null;
    }

    if (file == null || !mounted) return null;

    if (!await file.exists()) {
      await _uploadError('We couldn’t read that file. Please try another one.');
      return null;
    }
    if (await file.length() > _kMaxUploadBytes) {
      await _uploadError('That file is larger than 5 MB. '
          'Please choose a smaller one or retake the photo.');
      return null;
    }
    return file;
  }

  Future<void> _uploadError(String message) async {
    if (!mounted) return;
    await showStatusDialog(
      context,
      kind: DialogKind.error,
      title: 'Couldn’t attach file',
      message: message,
      primaryLabel: 'Okay',
    );
  }

  Widget _upload(
    String id,
    String label,
    String hint,
    IconData icon, {
    bool required = true,
    bool selfie = false,
    bool allowFile = false,
  }) {
    return FormField<bool>(
      validator: (_) =>
          required && _files[id] == null ? 'Please attach a file' : null,
      builder: (state) {
        final file = _files[id];
        final hasError = state.hasError;
        final display = file == null
            ? label
            : file.path.split(Platform.pathSeparator).last;
        final isImage = file != null && _isImagePath(file.path);

        Future<void> pick() async {
          if (_picking || _submitting) return;
          FocusManager.instance.primaryFocus?.unfocus();
          _picking = true;
          try {
            final picked =
                await _pickSource(selfie: selfie, allowFile: allowFile);
            if (picked == null || !mounted) return;
            setState(() => _files[id] = picked);
            state.didChange(true);
            HapticFeedback.selectionClick();
          } finally {
            _picking = false;
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: pick,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: file != null
                        ? AppColors.navy.withOpacity(0.05)
                        : AppColors.offWhite,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: hasError
                          ? AppColors.accentRed
                          : file != null
                              ? AppColors.navy
                              : AppColors.navy.withOpacity(0.18),
                      width: file != null || hasError ? 1.4 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: file != null
                              ? AppColors.navy
                              : AppColors.navy.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: isImage
                            ? Image.file(
                                file,
                                fit: BoxFit.cover,
                                cacheWidth: 140,
                                errorBuilder: (_, __, ___) => const Icon(
                                    Icons.check_rounded,
                                    color: AppColors.white,
                                    size: 22),
                              )
                            : Icon(
                                file != null
                                    ? Icons.picture_as_pdf_rounded
                                    : icon,
                                color: file != null
                                    ? AppColors.white
                                    : AppColors.navy,
                                size: 22,
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              display,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.navy,
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              file != null ? 'Attached · tap to replace' : hint,
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (file != null)
                        IconButton(
                          onPressed: () {
                            setState(() => _files.remove(id));
                            state.didChange(false);
                          },
                          icon: const Icon(Icons.close_rounded,
                              color: AppColors.accentRed, size: 20),
                        )
                      else
                        Icon(
                          selfie
                              ? Icons.photo_camera_rounded
                              : Icons.upload_rounded,
                          color: AppColors.textMuted,
                          size: 20,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (hasError)
              Padding(
                padding: const EdgeInsets.only(left: 14, top: 6),
                child: Text(
                  state.errorText ?? '',
                  style: const TextStyle(
                    color: AppColors.accentRed,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _check(bool value, ValueChanged<bool> onChanged, Widget label) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        HapticFeedback.selectionClick();
        onChanged(!value);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 22,
              height: 22,
              margin: const EdgeInsets.only(top: 1),
              decoration: BoxDecoration(
                color: value ? AppColors.navy : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: value
                      ? AppColors.navy
                      : AppColors.navy.withOpacity(0.35),
                  width: 1.6,
                ),
              ),
              child: value
                  ? const Icon(Icons.check_rounded,
                      size: 15, color: AppColors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(child: label),
          ],
        ),
      ),
    );
  }

  TextStyle get _small => const TextStyle(
        color: AppColors.textMuted,
        fontSize: 12.5,
        height: 1.45,
      );

  Widget _stepPurpose() {
    Widget card({
      required RegPurpose value,
      required IconData icon,
      required String title,
      required String text,
      required List<String> tags,
    }) {
      final on = _purpose == value;
      return GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _purpose = value);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: on ? AppColors.navy : AppColors.offWhite,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: on
                  ? AppColors.accentRed
                  : AppColors.navy.withOpacity(0.10),
              width: on ? 2 : 1,
            ),
            boxShadow: on
                ? [
                    BoxShadow(
                      color: AppColors.navy.withOpacity(0.28),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : [],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: on ? AppColors.accentRed : AppColors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: on
                          ? AppColors.accentRed
                          : AppColors.navy.withOpacity(0.10)),
                ),
                child: Icon(icon,
                    color: on ? AppColors.white : AppColors.navy, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: on ? AppColors.white : AppColors.navy,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      text,
                      style: TextStyle(
                        color: on
                            ? Colors.white.withOpacity(0.78)
                            : AppColors.textMuted,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in tags)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: on
                                  ? Colors.white.withOpacity(0.14)
                                  : AppColors.navy.withOpacity(0.07),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              t,
                              style: TextStyle(
                                color: on ? AppColors.white : AppColors.navy,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (c, a) =>
                    ScaleTransition(scale: a, child: c),
                child: on
                    ? const Icon(Icons.check_circle_rounded,
                        key: ValueKey('on'),
                        color: AppColors.accentRed,
                        size: 24)
                    : Icon(Icons.radio_button_unchecked_rounded,
                        key: const ValueKey('off'),
                        color: AppColors.navy.withOpacity(0.25),
                        size: 24),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _stepHeader('What brings you here?',
            'Choose one. We only ask for what that purpose needs.'),
        card(
          value: RegPurpose.visitor,
          icon: Icons.search_rounded,
          title: 'I’m just a user',
          text:
              'Look up records, find plot locations and get schedule updates.',
          tags: const ['Quick sign-up', 'No ID needed'],
        ),
        card(
          value: RegPurpose.reserve,
          icon: Icons.add_location_alt_rounded,
          title: 'I want to reserve a plot',
          text: 'Request a plot for yourself or a loved one.',
          tags: const ['ID required', 'Plot details'],
        ),
        card(
          value: RegPurpose.manage,
          icon: Icons.family_restroom_rounded,
          title: 'I manage a family grave',
          text:
              'Renew leases, view payments and update the record of a deceased relative.',
          tags: const ['ID required', 'Proof of relationship'],
        ),
      ],
    );
  }

  Widget _stepIdentity() {
    final kyc = _kyc;
    final now = DateTime.now();
    return Form(
      key: _keys[_Step.identity],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _stepHeader(
            kyc ? 'Verify who you are' : 'Tell us about you',
            kyc
                ? 'Use your legal name exactly as it appears on your ID.'
                : 'Just the basics so we can set up your account.',
          ),
          _section('YOUR NAME', icon: Icons.badge_outlined),
          _row2(
            _tf('first', 'First name', Icons.person_outline_rounded,
                autofill: const [AutofillHints.givenName]),
            _tf('last', 'Last name', Icons.person_outline_rounded,
                autofill: const [AutofillHints.familyName]),
          ),
          if (kyc) ...[
            _g(),
            _row2(
              _tf('middle', 'Middle name', Icons.person_outline_rounded,
                  required: false),
              _tf('suffix', 'Suffix', Icons.short_text_rounded,
                  required: false, hint: 'Jr., III'),
            ),
            _g(),
            _row2(
              _dateField('birth', 'Birth date',
                  first: DateTime(1900),
                  last: DateTime(now.year - 18, now.month, now.day),
                  minAge: 18),
              _dd('sex', 'Sex', Icons.wc_rounded, const ['Female', 'Male']),
            ),
            _g(),
            _row2(
              _dd('civil', 'Civil status', Icons.favorite_border_rounded,
                  const ['Single', 'Married', 'Widowed', 'Separated']),
              _tf('nation', 'Nationality', Icons.flag_outlined,
                  hint: 'Filipino'),
            ),
          ],
          _section('CONTACT', icon: Icons.call_outlined),
          _tf(
            'mobile',
            'Mobile number',
            Icons.phone_iphone_rounded,
            type: TextInputType.phone,
            caps: TextCapitalization.none,
            prefixText: '+63  ',
            hint: '9XX XXX XXXX',
            maxLength: 10,
            formatters: [FilteringTextInputFormatter.digitsOnly],
            autofill: const [AutofillHints.telephoneNumberNational],
            extra: (v) => (v.length != 10 || !v.startsWith('9'))
                ? 'Enter 10 digits starting with 9'
                : null,
          ),
          _g(),
          _tf(
            'email',
            'Email address',
            Icons.alternate_email_rounded,
            type: TextInputType.emailAddress,
            caps: TextCapitalization.none,
            autofill: const [AutofillHints.email],
            extra: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)
                ? null
                : 'Enter a valid email address',
          ),
          if (kyc) ...[
            _section('HOME ADDRESS', icon: Icons.home_outlined),
            _tf('street', 'House no. and street', Icons.signpost_outlined),
            _g(),
            _row2(
              _tf('barangay', 'Barangay', Icons.holiday_village_outlined),
              _tf('city', 'City / Municipality', Icons.location_city_rounded),
            ),
            _g(),
            _row2(
              _tf('province', 'Province', Icons.map_outlined),
              _tf(
                'zip',
                'ZIP code',
                Icons.markunread_mailbox_outlined,
                type: TextInputType.number,
                maxLength: 4,
                formatters: [FilteringTextInputFormatter.digitsOnly],
                extra: (v) => v.length == 4 ? null : '4 digits',
              ),
            ),
            _section('GOVERNMENT ID', icon: Icons.verified_user_outlined),
            _dd('idType', 'ID type', Icons.credit_card_rounded, _idTypes),
            _g(),
            _tf(
              'idNo',
              'ID number',
              Icons.pin_outlined,
              caps: TextCapitalization.characters,
              extra: (v) => v.length >= 5 ? null : 'At least 5 characters',
            ),
            _g(),
            _upload(
              'id_front',
              'Photo of your ID',
              'Tap to take a photo or upload · clear, no glare',
              Icons.credit_card_rounded,
            ),
            _g(10),
            _upload(
              'selfie',
              'Selfie holding your ID',
              'Tap to open the camera · face and ID visible',
              Icons.face_retouching_natural,
              selfie: true,
            ),
            _g(14),
            _note(Icons.lock_outline_rounded,
                'Your ID is used only to confirm your identity and is not shown to other users.'),
          ],
        ],
      ),
    );
  }

  Widget _stepDetails() {
    return _purpose == RegPurpose.manage ? _stepManage() : _stepReserve();
  }

  Widget _stepReserve() {
    final forOther = _sel['reserveFor'] == 'A loved one who passed';

    Widget chip(String t, IconData i, FormFieldState<String> state) {
      final on = _sel['reserveFor'] == t;
      return GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() {
            _sel['reserveFor'] = t;
            if (t != 'A loved one who passed') {
              _sel['deceasedId'] = null;
              _sel['deceasedName'] = null;
              _sel['rRelation'] = null;
              _dates.remove('rDeath');
            }
          });
          state.didChange(t);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: on ? AppColors.navy : AppColors.offWhite,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
                color: on ? AppColors.navy : AppColors.navy.withOpacity(0.14)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(i, size: 16, color: on ? AppColors.white : AppColors.navy),
              const SizedBox(width: 6),
              Text(
                t,
                style: TextStyle(
                  color: on ? AppColors.white : AppColors.navy,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Form(
      key: _keys[_Step.details],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _stepHeader('Plan your plot',
              'Tell us what you need. Staff will confirm availability before anything is charged.'),
          _section('THIS RESERVATION IS FOR', icon: Icons.groups_2_outlined),
          FormField<String>(
            validator: (_) =>
                _sel['reserveFor'] == null ? 'Please choose one' : null,
            builder: (state) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    chip('Myself', Icons.person_rounded, state),
                    chip('A loved one who passed',
                        Icons.local_florist_outlined, state),
                    chip('My family', Icons.diversity_3_rounded, state),
                  ],
                ),
                if (state.hasError)
                  Padding(
                    padding: const EdgeInsets.only(left: 6, top: 6),
                    child: Text(state.errorText!,
                        style: const TextStyle(
                            color: AppColors.accentRed,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: forOther
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _g(16),
                      _MemorialAutocomplete(
                        label: 'Full name of the deceased',
                        icon: Icons.person_outline_rounded,
                        validator: (text) => text.trim().isEmpty
                            ? 'Enter the name of the deceased'
                            : null,
                        onTextChanged: (t) => _sel['deceasedName'] = t.trim(),
                        onSelected: (hit) {
                          setState(() {
                            if (hit == null) {
                              _sel['deceasedId'] = null;
                              _dates.remove('rDeath');
                              _ctl('rDeath').text = '';
                              return;
                            }
                            _sel['deceasedId'] = hit.id.toString();
                            _sel['deceasedName'] = hit.name;
                            _ctl('rDeath').text = hit.deathDate ?? '';
                            final parsed = hit.deathDate == null
                                ? null
                                : DateTime.tryParse(
                                    hit.deathDate!.replaceAll(',', ''));
                            if (parsed != null) {
                              _dates['rDeath'] = parsed;
                            } else {
                              _dates.remove('rDeath');
                            }
                          });
                        },
                      ),
                      _g(),
                      _dd(
                          'rRelation',
                          'Your relationship',
                          Icons.family_restroom_rounded,
                          _proofByRelation.keys.toList()),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
          _section('PLOT PREFERENCE', icon: Icons.grid_view_rounded),
          _dd('cluster', 'Preferred cluster', Icons.layers_outlined, const [
            'No preference',
            'Cluster 1',
            'Cluster 2',
            'Cluster 3',
            'Cluster 4',
          ]),
          _g(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.offWhite,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.navy.withOpacity(0.10)),
            ),
            child: Row(
              children: [
                const Icon(Icons.dashboard_customize_outlined,
                    color: AppColors.navy, size: 20),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Number of plots',
                      style: TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w700,
                          fontSize: 14)),
                ),
                _stepperBtn(Icons.remove_rounded,
                    _plots > 1 ? () => setState(() => _plots--) : null),
                SizedBox(
                  width: 34,
                  child: Text('$_plots',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w900,
                          fontSize: 17)),
                ),
                _stepperBtn(Icons.add_rounded,
                    _plots < 5 ? () => setState(() => _plots++) : null),
              ],
            ),
          ),
          _g(),
          _dd('pay', 'Preferred payment method',
              Icons.payments_outlined, const [
            'Cash at the office',
            'Bank transfer',
            'Check',
            'GCash / E-Wallet'
          ]),
          _g(),
          _tf('rNotes', 'Notes for our staff', Icons.edit_note_rounded,
              required: false, maxLines: 3, caps: TextCapitalization.sentences),
          _g(16),
          _note(
            Icons.info_outline_rounded,
            'Standard lease: $_kLeaseFee per $_kLeaseYears-year term, renewable. '
            'You pay only after the records team approves your request.',
          ),
        ],
      ),
    );
  }

  Widget _stepperBtn(IconData icon, VoidCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: onTap == null ? 0.35 : 1,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.navy,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: AppColors.white, size: 18),
        ),
      ),
    );
  }

  Widget _stepManage() {
    final rel = _sel['relationship'];
    final docs = rel == null ? <String>[] : _proofByRelation[rel]!;
    return Form(
      key: _keys[_Step.details],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _stepHeader('Link your family grave',
              'Tell us who is resting there and how you are related. We verify this before giving access.'),
          _section('THE DECEASED', icon: Icons.local_florist_outlined),
          _MemorialAutocomplete(
            label: 'Full name of the deceased',
            icon: Icons.person_outline_rounded,
            validator: (_) => _sel['graveId'] == null
                ? 'Search and pick the name from the list'
                : null,
            onSelected: (hit) {
              setState(() {
                if (hit == null) {
                  _sel['graveId'] = null;
                  return;
                }
                _sel['graveId'] = hit.id.toString();
                _ctl('dBirth').text = hit.birthDate ?? '';
                _ctl('dDeath').text = hit.deathDate ?? '';
                _ctl('pCluster').text = hit.cluster.toString();
                _ctl('pCol').text = hit.column.toString();
                _ctl('pRow').text = hit.row.toString();

                final b = hit.birthDate == null
                    ? null
                    : DateTime.tryParse(hit.birthDate!.replaceAll(',', ''));
                final d = hit.deathDate == null
                    ? null
                    : DateTime.tryParse(hit.deathDate!.replaceAll(',', ''));

                if (b != null) {
                  _dates['dBirth'] = b;
                } else {
                  _dates.remove('dBirth');
                }
                if (d != null) {
                  _dates['dDeath'] = d;
                } else {
                  _dates.remove('dDeath');
                }
              });
            },
          ),
          _g(),
          _row2(
            _dateField('dBirth', 'Birth date',
                first: DateTime(1800), last: DateTime.now(), required: false),
            _dateField('dDeath', 'Date of death',
                first: DateTime(1900), last: DateTime.now()),
          ),
          _section('PLOT LOCATION', icon: Icons.pin_drop_outlined),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final e in const [
                ['pCluster', 'Cluster'],
                ['pCol', 'Column'],
                ['pRow', 'Row'],
              ]) ...[
                Expanded(
                  child: _tf(
                    e[0],
                    e[1],
                    Icons.tag_rounded,
                    type: TextInputType.number,
                    maxLength: 3,
                    formatters: [FilteringTextInputFormatter.digitsOnly],
                    required: false,
                    action: TextInputAction.next,
                  ),
                ),
                if (e[0] != 'pRow') const SizedBox(width: 8),
              ],
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(top: 6, left: 4),
            child: Text(
              'Not sure? Leave it blank. It’s on the lease receipt or the plot marker.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
            ),
          ),
          _section('YOUR RELATIONSHIP', icon: Icons.favorite_border_rounded),
          _dd(
            'relationship',
            'You are the deceased’s…',
            Icons.family_restroom_rounded,
            _proofByRelation.keys.toList(),
            onChanged: (_) {
              setState(() {
                _sel['proofDoc'] = null;
                _files.remove('proof');
              });
            },
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: rel == null
                ? const SizedBox(width: double.infinity)
                : Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 18),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.navy.withOpacity(0.04),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                          color: AppColors.accentRed.withOpacity(0.45),
                          width: 1.4),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColors.accentRed,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.gpp_good_rounded,
                                  color: AppColors.white, size: 20),
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Prove the relationship',
                                style: TextStyle(
                                  color: AppColors.navy,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'As a $rel, we accept one of the documents below. '
                          'It must show your name and the deceased’s name.',
                          style: _small,
                        ),
                        _g(14),
                        _dd('proofDoc', 'Document type',
                            Icons.description_outlined, [
                          ...docs,
                          'Lease receipt issued in your name',
                        ]),
                        _g(),
                        _tf('proofName', 'Your name as written on it',
                            Icons.drive_file_rename_outline_rounded),
                        _g(),
                        _upload(
                          'proof',
                          'Upload the document',
                          'Photo, PDF, JPG or PNG up to 5 MB',
                          Icons.description_outlined,
                          allowFile: true,
                        ),
                      ],
                    ),
                  ),
          ),
          if (rel != null) ...[
            _g(16),
            _check(
              _declare,
              (v) => setState(() => _declare = v),
              const Text(
                'I declare that the details and documents I gave are true. I understand false claims can cancel my access.',
                style: TextStyle(
                  color: AppColors.navy,
                  fontSize: 12.5,
                  height: 1.45,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  int get _strength {
    final p = _ctl('pass').text;
    var s = 0;
    if (p.length >= 8) s++;
    if (RegExp(r'[A-Z]').hasMatch(p) && RegExp(r'[a-z]').hasMatch(p)) s++;
    if (RegExp(r'\d').hasMatch(p)) s++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) s++;
    return s;
  }

  Widget _stepAccount() {
    final s = _strength;
    final labels = ['Too short', 'Weak', 'Fair', 'Good', 'Strong'];
    final pass = _ctl('pass').text;
    final purposeLabel = {
      RegPurpose.visitor: 'User',
      RegPurpose.reserve: 'Plot reservation',
      RegPurpose.manage: 'Family grave manager',
    }[_purpose ?? RegPurpose.visitor]!;

    Widget rule(String t, bool ok) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  ok ? Icons.check_circle_rounded : Icons.circle_outlined,
                  key: ValueKey(ok),
                  size: 15,
                  color: ok ? AppColors.navy : AppColors.textMuted,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(t,
                    style: TextStyle(
                      color: ok ? AppColors.navy : AppColors.textMuted,
                      fontSize: 12,
                      fontWeight: ok ? FontWeight.w700 : FontWeight.w500,
                    )),
              ),
            ],
          ),
        );

    return Form(
      key: _keys[_Step.account],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _stepHeader('Secure your account',
              'Last step. Your email is your username.'),
          Container(
            margin: const EdgeInsets.only(top: 16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.navyDark, AppColors.navy],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.white,
                    border: Border.all(color: AppColors.accentRed, width: 2),
                  ),
                  child: Text(
                    (_firstName.isEmpty ? 'G' : _firstName[0]).toUpperCase(),
                    style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w900,
                        fontSize: 18),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_firstName.isEmpty ? 'New member' : _firstName} ${_ctl('last').text.trim()}'
                            .trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 15),
                      ),
                      Text(
                        _ctl('email').text.trim().isEmpty
                            ? 'No email yet'
                            : _ctl('email').text.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Colors.white.withOpacity(0.7),
                            fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.accentRed,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(purposeLabel,
                      style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
          _g(18),
          TextFormField(
            controller: _ctl('pass'),
            obscureText: _obscure1,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            style: _inputStyle,
            onChanged: (_) => setState(() {}),
            decoration: _deco(
              label: 'Create password',
              icon: Icons.lock_outline_rounded,
              suffix: IconButton(
                onPressed: () => setState(() => _obscure1 = !_obscure1),
                icon: Icon(
                  _obscure1
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: AppColors.textMuted,
                  size: 20,
                ),
              ),
            ),
            validator: (v) {
              final p = v ?? '';
              if (p.isEmpty) return 'Please create a password';
              if (p.length < 8) return 'At least 8 characters';
              if (!RegExp(r'[A-Za-z]').hasMatch(p) ||
                  !RegExp(r'\d').hasMatch(p)) {
                return 'Use letters and at least one number';
              }
              return null;
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var n = 1; n <= 4; n++)
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    height: 5,
                    margin: EdgeInsets.only(right: n == 4 ? 0 : 5),
                    decoration: BoxDecoration(
                      color: n <= s
                          ? (s <= 1 ? AppColors.accentRed : AppColors.navy)
                          : AppColors.navy.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              const SizedBox(width: 10),
              Text(
                pass.isEmpty ? '' : labels[s],
                style: const TextStyle(
                    color: AppColors.navy,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 6),
          rule('8 or more characters', pass.length >= 8),
          rule(
              'Upper and lower case letters',
              RegExp(r'[A-Z]').hasMatch(pass) &&
                  RegExp(r'[a-z]').hasMatch(pass)),
          rule('A number', RegExp(r'\d').hasMatch(pass)),
          _g(16),
          TextFormField(
            controller: _ctl('pass2'),
            obscureText: _obscure2,
            textInputAction: TextInputAction.done,
            style: _inputStyle,
            decoration: _deco(
              label: 'Confirm password',
              icon: Icons.lock_reset_rounded,
              suffix: IconButton(
                onPressed: () => setState(() => _obscure2 = !_obscure2),
                icon: Icon(
                  _obscure2
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: AppColors.textMuted,
                  size: 20,
                ),
              ),
            ),
            validator: (v) {
              if ((v ?? '').isEmpty) return 'Please re-enter your password';
              if (v != _ctl('pass').text) return 'Passwords don’t match';
              return null;
            },
          ),
          _g(18),
          _check(
            _agreeTerms,
            (v) => setState(() => _agreeTerms = v),
            const Text.rich(
              TextSpan(
                style: TextStyle(
                    color: AppColors.navy, fontSize: 12.5, height: 1.45),
                children: [
                  TextSpan(text: 'I agree to the '),
                  TextSpan(
                    text: 'Terms of Service',
                    style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: AppColors.accentRed),
                  ),
                  TextSpan(text: ' and the cemetery lease policy.'),
                ],
              ),
            ),
          ),
          _check(
            _agreePrivacy,
            (v) => setState(() => _agreePrivacy = v),
            const Text.rich(
              TextSpan(
                style: TextStyle(
                    color: AppColors.navy, fontSize: 12.5, height: 1.45),
                children: [
                  TextSpan(
                      text:
                          'I consent to GraveGuard collecting and storing my details under the '),
                  TextSpan(
                    text: 'Data Privacy Act of 2012',
                    style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: AppColors.accentRed),
                  ),
                  TextSpan(text: '.'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHero() {
    final subtitle = switch (_purpose) {
      RegPurpose.visitor =>
        'Quick sign-up. You can verify later if you need more.',
      RegPurpose.reserve =>
        'Verified details help us hold the right plot for you.',
      RegPurpose.manage =>
        'We confirm every family link to protect each grave.',
      null => 'A few steps and you’re in. We only ask what we need.',
    };
    return Column(
      children: [
        Container(
          width: 72,
          height: 72,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.white,
            border: Border.all(color: AppColors.accentRed, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: AppColors.accentRed.withOpacity(0.25),
                blurRadius: 24,
                spreadRadius: 1,
              ),
            ],
          ),
          child: ClipOval(
            child: Image.asset(
              'assets/images/logo.png',
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.location_city,
                color: AppColors.navy,
                size: 30,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(width: 24, height: 2, color: AppColors.accentRed),
            const SizedBox(width: 10),
            Text(
              'NEW MEMBER',
              style: TextStyle(
                color: Colors.white.withOpacity(0.75),
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 3,
              ),
            ),
            const SizedBox(width: 10),
            Container(width: 24, height: 2, color: AppColors.accentRed),
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          'Create your account',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.white,
            fontSize: 30,
            fontWeight: FontWeight.w900,
            height: 1.05,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: Text(
            subtitle,
            key: ValueKey(subtitle),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withOpacity(0.68),
              fontSize: 13.5,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProgress() {
    final flow = _flow;
    final children = <Widget>[];
    for (var j = 0; j < flow.length; j++) {
      final done = j < _i;
      final cur = j == _i;
      children.add(
        SizedBox(
          width: 58,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                width: cur ? 34 : 30,
                height: cur ? 34 : 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done
                      ? AppColors.accentRed
                      : cur
                          ? AppColors.white
                          : Colors.white.withOpacity(0.08),
                  border: Border.all(
                    color: done || cur
                        ? AppColors.accentRed
                        : Colors.white.withOpacity(0.25),
                    width: 2,
                  ),
                  boxShadow: cur
                      ? [
                          BoxShadow(
                            color: AppColors.accentRed.withOpacity(0.5),
                            blurRadius: 14,
                          ),
                        ]
                      : [],
                ),
                child: done
                    ? const Icon(Icons.check_rounded,
                        size: 17, color: AppColors.white)
                    : Text(
                        '${j + 1}',
                        style: TextStyle(
                          color: cur
                              ? AppColors.navy
                              : Colors.white.withOpacity(0.55),
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
              ),
              const SizedBox(height: 6),
              Text(
                _label(flow[j]),
                style: TextStyle(
                  color: cur || done
                      ? AppColors.white
                      : Colors.white.withOpacity(0.5),
                  fontSize: 11,
                  fontWeight: cur ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
      if (j < flow.length - 1) {
        children.add(
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Stack(
                children: [
                  Container(height: 2, color: Colors.white.withOpacity(0.15)),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOutCubic,
                    height: 2,
                    width: done ? 400 : 0,
                    color: AppColors.accentRed,
                  ),
                ],
              ),
            ),
          ),
        );
      }
    }
    return Row(
        crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }

  Widget _buildActions() {
    final last = _i == _flow.length - 1;
    final btnColor = last ? AppColors.accentRed : AppColors.navy;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Row(
        children: [
          if (_i > 0) ...[
            SizedBox(
              height: 54,
              width: 54,
              child: OutlinedButton(
                onPressed: _submitting ? null : _back,
                style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  foregroundColor: AppColors.navy,
                  side: BorderSide(color: AppColors.navy.withOpacity(0.25)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: const Icon(Icons.arrow_back_rounded, size: 20),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: SizedBox(
              height: 54,
              child: ElevatedButton(
                onPressed: _submitting ? null : _next,
                style: ElevatedButton.styleFrom(
                  backgroundColor: btnColor,
                  foregroundColor: AppColors.white,
                  disabledBackgroundColor: btnColor.withOpacity(0.7),
                  disabledForegroundColor: AppColors.white,
                  elevation: 6,
                  shadowColor: btnColor.withOpacity(0.4),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: _submitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppColors.white,
                        ),
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Text(
                              last ? 'Submit registration' : 'Continue',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            last
                                ? Icons.check_circle_outline_rounded
                                : Icons.arrow_forward_rounded,
                            size: 20,
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _currentStep() {
    switch (_flow[_i]) {
      case _Step.purpose:
        return _stepPurpose();
      case _Step.identity:
        return _stepIdentity();
      case _Step.details:
        return _stepDetails();
      case _Step.account:
        return _stepAccount();
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = _flow[_i];
    return Scaffold(
      backgroundColor: AppColors.navyDark,
      body: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.navyDark, AppColors.navy],
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: _GridPainter()),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: FadeTransition(
                    opacity: _fade,
                    child: SlideTransition(
                      position: _slide,
                      child: Column(
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: IconButton(
                              onPressed: _submitting ? null : _back,
                              icon: const Icon(Icons.arrow_back_rounded,
                                  color: AppColors.white),
                            ),
                          ),
                          _buildHero(),
                          const SizedBox(height: 22),
                          _buildProgress(),
                          const SizedBox(height: 20),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                            decoration: BoxDecoration(
                              color: AppColors.white,
                              borderRadius: BorderRadius.circular(24),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.30),
                                  blurRadius: 30,
                                  offset: const Offset(0, 14),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 380),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeIn,
                                  layoutBuilder: (cur, prev) => Stack(
                                    alignment: Alignment.topCenter,
                                    children: [...prev, if (cur != null) cur],
                                  ),
                                  transitionBuilder: (child, anim) {
                                    final dx = _forward ? 0.08 : -0.08;
                                    return FadeTransition(
                                      opacity: anim,
                                      child: SlideTransition(
                                        position: Tween<Offset>(
                                          begin: Offset(dx, 0),
                                          end: Offset.zero,
                                        ).animate(anim),
                                        child: child,
                                      ),
                                    );
                                  },
                                  child: KeyedSubtree(
                                    key: ValueKey(
                                        '${step.name}-${_purpose?.name}'),
                                    child: _currentStep(),
                                  ),
                                ),
                                _buildActions(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextButton(
                            onPressed: _submitting
                                ? null
                                : () => Navigator.of(context).maybePop(),
                            child: Text.rich(
                              TextSpan(
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.7),
                                  fontSize: 13,
                                ),
                                children: const [
                                  TextSpan(text: 'Already have an account? '),
                                  TextSpan(
                                    text: 'Log in',
                                    style: TextStyle(
                                      color: AppColors.white,
                                      fontWeight: FontWeight.w900,
                                      decoration: TextDecoration.underline,
                                      decorationColor: AppColors.accentRed,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Text(
                            'Your details are used only to verify your identity and records.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.5),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MemorialAutocomplete extends StatefulWidget {
  final String label;
  final IconData icon;
  final ValueChanged<MemorialSearchHit?> onSelected;
  final ValueChanged<String>? onTextChanged;
  final String? Function(String text)? validator;

  const _MemorialAutocomplete({
    required this.label,
    required this.icon,
    required this.onSelected,
    this.onTextChanged,
    this.validator,
  });

  @override
  State<_MemorialAutocomplete> createState() => _MemorialAutocompleteState();
}

class _MemorialAutocompleteState extends State<_MemorialAutocomplete> {
  final _ctl = TextEditingController();
  final _focus = FocusNode();
  final _fieldKey = GlobalKey<FormFieldState<String>>();
  List<MemorialSearchHit> _hits = [];
  Timer? _debounce;
  bool _loading = false;
  bool _hasSelection = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChange(String q) {
    widget.onTextChanged?.call(q);
    if (_hasSelection) {
      _hasSelection = false;
      widget.onSelected(null);
    }
    _fieldKey.currentState?.didChange(q);

    _debounce?.cancel();
    if (q.trim().length < 2) {
      setState(() {
        _hits = [];
        _loading = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      if (!mounted) return;
      setState(() => _loading = true);
      List<MemorialSearchHit> hits;
      try {
        hits = await RegistrationApi.searchMemorials(q);
      } catch (_) {
        hits = [];
      }
      if (!mounted) return;
      setState(() {
        _hits = hits;
        _loading = false;
      });
    });
  }

  void _select(MemorialSearchHit hit) {
    _ctl.text = hit.name;
    _ctl.selection = TextSelection.collapsed(offset: hit.name.length);
    _focus.unfocus();
    _hasSelection = true;
    setState(() => _hits = []);
    widget.onTextChanged?.call(hit.name);
    widget.onSelected(hit);
    _fieldKey.currentState?.didChange(hit.name);
  }

  @override
  Widget build(BuildContext context) {
    final showList = _focus.hasFocus && (_hits.isNotEmpty || _loading);

    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );

    return FormField<String>(
      key: _fieldKey,
      validator: (_) => widget.validator?.call(_ctl.text),
      builder: (state) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _ctl,
            focusNode: _focus,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w600,
              fontSize: 14.5,
            ),
            decoration: InputDecoration(
              labelText: widget.label,
              labelStyle: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
              floatingLabelStyle: const TextStyle(
                color: AppColors.navy,
                fontWeight: FontWeight.w800,
              ),
              errorText: state.errorText,
              errorStyle:
                  const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
              prefixIcon: Icon(widget.icon, color: AppColors.navy, size: 20),
              suffixIcon: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : (_hasSelection
                      ? const Icon(Icons.check_circle_rounded,
                          color: AppColors.navy, size: 20)
                      : null),
              filled: true,
              fillColor: AppColors.offWhite,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              border: border(AppColors.navy.withOpacity(0.10)),
              enabledBorder: border(AppColors.navy.withOpacity(0.10)),
              focusedBorder: border(AppColors.navy, 1.6),
              errorBorder: border(AppColors.accentRed),
              focusedErrorBorder: border(AppColors.accentRed, 1.6),
            ),
            onChanged: _onChange,
          ),
          if (showList)
            Container(
              margin: const EdgeInsets.only(top: 4),
              constraints: const BoxConstraints(maxHeight: 220),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: _hits.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('Searching…',
                          style: TextStyle(
                              color: AppColors.textMuted, fontSize: 12.5)),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: _hits.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final h = _hits[i];
                        return ListTile(
                          dense: true,
                          title: Text(h.name,
                              style: const TextStyle(
                                  color: AppColors.navy,
                                  fontWeight: FontWeight.w700)),
                          subtitle: Text('${h.key} · ${h.leaseStatus ?? "—"}',
                              style: const TextStyle(fontSize: 11.5)),
                          onTap: () => _select(h),
                        );
                      },
                    ),
            ),
        ],
      ),
    );
  }
}

enum DialogKind { success, error, info }

Future<bool?> showStatusDialog(
  BuildContext context, {
  required DialogKind kind,
  required String title,
  required String message,
  required String primaryLabel,
  List<String> bullets = const [],
  String? reference,
  String? secondaryLabel,
}) {
  return showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Dialog',
    barrierColor: AppColors.navyDark.withOpacity(0.72),
    transitionDuration: const Duration(milliseconds: 420),
    pageBuilder: (ctx, _, __) => _StatusDialog(
      kind: kind,
      title: title,
      message: message,
      bullets: bullets,
      reference: reference,
      primaryLabel: primaryLabel,
      secondaryLabel: secondaryLabel,
    ),
    transitionBuilder: (ctx, anim, _, child) {
      final scale = CurvedAnimation(
        parent: anim,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeIn,
      );
      return BackdropFilter(
        filter:
            ImageFilter.blur(sigmaX: 6 * anim.value, sigmaY: 6 * anim.value),
        child: FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.85, end: 1).animate(scale),
            child: child,
          ),
        ),
      );
    },
  );
}

class _StatusDialog extends StatefulWidget {
  const _StatusDialog({
    required this.kind,
    required this.title,
    required this.message,
    required this.bullets,
    required this.primaryLabel,
    this.reference,
    this.secondaryLabel,
  });

  final DialogKind kind;
  final String title;
  final String message;
  final List<String> bullets;
  final String primaryLabel;
  final String? reference;
  final String? secondaryLabel;

  @override
  State<_StatusDialog> createState() => _StatusDialogState();
}

class _StatusDialogState extends State<_StatusDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a;
  bool _copied = false;

  Color get _color =>
      widget.kind == DialogKind.error ? AppColors.accentRed : AppColors.navy;

  @override
  void initState() {
    super.initState();
    _a = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..forward();
    if (widget.kind == DialogKind.success) {
      HapticFeedback.mediumImpact();
    } else if (widget.kind == DialogKind.error) {
      HapticFeedback.heavyImpact();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  Widget _icon() {
    return AnimatedBuilder(
      animation: _a,
      builder: (_, __) {
        final t = _a.value;
        final pop = Curves.elasticOut
            .transform(((t) / 0.45).clamp(0.0, 1.0).toDouble());
        final glyph = Curves.easeOut
            .transform(((t - 0.30) / 0.40).clamp(0.0, 1.0).toDouble());
        final burst = ((t - 0.25) / 0.75).clamp(0.0, 1.0).toDouble();
        final shake = widget.kind == DialogKind.error && t > 0.3
            ? math.sin(t * math.pi * 8) * 9 * (1 - t)
            : 0.0;
        return Transform.translate(
          offset: Offset(shake, 0),
          child: SizedBox(
            width: 150,
            height: 130,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size(150, 130),
                  painter: _BurstPainter(
                    progress: burst,
                    particles: widget.kind == DialogKind.success,
                    color: _color,
                  ),
                ),
                Transform.scale(
                  scale: pop,
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _color,
                      boxShadow: [
                        BoxShadow(
                          color: _color.withOpacity(0.4),
                          blurRadius: 22,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: CustomPaint(
                      painter: _GlyphPainter(kind: widget.kind, t: glyph),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = _color;
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 20),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: primary.withOpacity(0.15)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.35),
                  blurRadius: 40,
                  offset: const Offset(0, 18),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _icon(),
                  const SizedBox(height: 6),
                  Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 13.5,
                      height: 1.5,
                    ),
                  ),
                  if (widget.reference != null) ...[
                    const SizedBox(height: 16),
                    GestureDetector(
                      onTap: () async {
                        await Clipboard.setData(
                            ClipboardData(text: widget.reference!));
                        if (!mounted) return;
                        setState(() => _copied = true);
                        HapticFeedback.selectionClick();
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: AppColors.offWhite,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: AppColors.navy.withOpacity(0.12)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Reference number',
                                      style: TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 2),
                                  Text(
                                    widget.reference!,
                                    style: const TextStyle(
                                      color: AppColors.navy,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 200),
                              child: _copied
                                  ? const Row(
                                      key: ValueKey('c'),
                                      children: [
                                        Icon(Icons.check_rounded,
                                            size: 16, color: AppColors.navy),
                                        SizedBox(width: 4),
                                        Text('Copied',
                                            style: TextStyle(
                                                color: AppColors.navy,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800)),
                                      ],
                                    )
                                  : const Icon(Icons.copy_rounded,
                                      key: ValueKey('n'),
                                      size: 18,
                                      color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (widget.bullets.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    for (final b in widget.bullets)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.only(top: 6, right: 10),
                              decoration: const BoxDecoration(
                                color: AppColors.accentRed,
                                shape: BoxShape.circle,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                b,
                                style: const TextStyle(
                                  color: AppColors.navy,
                                  fontSize: 12.5,
                                  height: 1.4,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: AppColors.white,
                        elevation: 6,
                        shadowColor: primary.withOpacity(0.4),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text(
                        widget.primaryLabel,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ),
                  if (widget.secondaryLabel != null)
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: Text(
                        widget.secondaryLabel!,
                        style: const TextStyle(
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter({required this.kind, required this.t});
  final DialogKind kind;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = Paint()
      ..color = AppColors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.085
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    void line(Offset a, Offset b, double k) {
      if (k <= 0) return;
      canvas.drawLine(a, Offset.lerp(a, b, k.clamp(0.0, 1.0))!, p);
    }

    switch (kind) {
      case DialogKind.success:
        final path = Path()
          ..moveTo(s * .27, s * .52)
          ..lineTo(s * .43, s * .67)
          ..lineTo(s * .73, s * .35);
        for (final m in path.computeMetrics()) {
          canvas.drawPath(m.extractPath(0, m.length * t), p);
        }
        break;
      case DialogKind.error:
        line(Offset(s * .33, s * .33), Offset(s * .67, s * .67), t * 2);
        line(Offset(s * .67, s * .33), Offset(s * .33, s * .67), t * 2 - 1);
        break;
      case DialogKind.info:
        line(Offset(s * .5, s * .27), Offset(s * .5, s * .55), t * 1.4);
        if (t > 0.6) {
          canvas.drawCircle(
            Offset(s * .5, s * .72),
            s * 0.05 * ((t - 0.6) / 0.4).clamp(0.0, 1.0),
            Paint()..color = AppColors.white,
          );
        }
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _GlyphPainter old) =>
      old.t != t || old.kind != kind;
}

class _BurstPainter extends CustomPainter {
  _BurstPainter({
    required this.progress,
    required this.particles,
    required this.color,
  });
  final double progress;
  final bool particles;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final c = Offset(size.width / 2, size.height / 2);
    final e = Curves.easeOut.transform(progress);

    canvas.drawCircle(
      c,
      42 + 34 * e,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * (1 - e)
        ..color = color.withOpacity(0.35 * (1 - e)),
    );

    if (!particles) return;
    const n = 14;
    for (var i = 0; i < n; i++) {
      final ang = i / n * math.pi * 2 + 0.3;
      final dist = 48 + 26 * e + (i.isEven ? 6 : 0);
      final pos = c + Offset(math.cos(ang), math.sin(ang)) * dist;
      canvas.drawCircle(
        pos,
        (i.isEven ? 3.6 : 2.4) * (1 - e),
        Paint()
          ..color = (i % 3 == 0 ? AppColors.accentRed : AppColors.navy)
              .withOpacity(1 - e),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BurstPainter old) => old.progress != progress;
}

class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 16.0;
    final paint = Paint();
    final cols = ((size.width - 20) / gap).floor();

    for (int c = 0; c <= cols; c++) {
      for (int r = 0; r * gap < size.height; r++) {
        final x = 10 + c * gap;
        final y = 10 + r * gap;
        final side = (x / size.width).clamp(0.0, 1.0);
        final wave = (math.sin((x * 0.9 + y) / 80) + 1) / 2;
        final a = (0.03 + 0.20 * math.pow(wave, 3)) * (0.25 + 0.75 * side);
        paint.color = Colors.white.withOpacity(a.toDouble());
        canvas.drawCircle(Offset(x, y), 1.3, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => false;
}