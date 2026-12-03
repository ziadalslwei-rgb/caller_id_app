import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  runApp(const LiveCallerIdentityApp());
}

class LiveCallerIdentityApp extends StatelessWidget {
  const LiveCallerIdentityApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'كاشف الهوية المتصل بالنت',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF0D47A1),
      ),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: MainIdentityScreen(),
      ),
    );
  }
}

// =========================================================
// 1. نماذج البيانات (Models)
// =========================================================
class RegisteredTag {
  final String name;
  final int count;
  RegisteredTag({required this.name, required this.count});
}

class SocialAccount {
  final String platform;
  final String handleOrUrl;
  final String launchUrl;
  final IconData icon;
  final Color color;
  final bool isVerified;

  SocialAccount({
    required this.platform,
    required this.handleOrUrl,
    required this.launchUrl,
    required this.icon,
    required this.color,
    this.isVerified = false,
  });
}

class IdentityProfile {
  final String phoneNumber;
  final String primaryName;
  final String country;
  final String carrier;
  final String? avatarUrl;
  final List<RegisteredTag> registeredNames;
  final List<SocialAccount> socialAccounts;

  IdentityProfile({
    required this.phoneNumber,
    required this.primaryName,
    required this.country,
    required this.carrier,
    this.avatarUrl,
    required this.registeredNames,
    required this.socialAccounts,
  });
}

// =========================================================
// 2. محرك البحث الحي عبر الإنترنت (Live Online Lookup Engine)
// =========================================================
class LiveIdentityEngine {
  static const String customBackendUrl = '';
  static final Map<String, IdentityProfile> _cloudMemoryCache = {};

  static String normalizePhone(String input) {
    String digits = input.replaceAll(RegExp(r'[^\d+]'), '');
    if (digits.startsWith('00')) {
      digits = '+${digits.substring(2)}';
    } else if (!digits.startsWith('+')) {
      if (digits.startsWith('07') && digits.length == 10) {
        digits = '+967${digits.substring(1)}';
      } else if (digits.startsWith('7') && digits.length == 9) {
        digits = '+967$digits';
      } else {
        digits = '+$digits';
      }
    }
    return digits;
  }

  static Map<String, String> detectTelecomInfo(String e164Phone) {
    if (e164Phone.startsWith('+967')) {
      String local = e164Phone.substring(4);
      String carrier = 'شبكة محلية (اليمن)';
      if (local.startsWith('77') || local.startsWith('78')) carrier = 'يمن موبايل';
      if (local.startsWith('73')) carrier = 'يو (YOU)';
      if (local.startsWith('71')) carrier = 'سبأفون';
      if (local.startsWith('70')) carrier = 'واي (Y)';
      return {'country': 'اليمن 🇾🇪', 'carrier': carrier};
    } else if (e164Phone.startsWith('+966')) {
      return {'country': 'السعودية 🇸🇦', 'carrier': 'شبكة سعودية'};
    } else if (e164Phone.startsWith('+971')) {
      return {'country': 'الإمارات 🇦🇪', 'carrier': 'شبكة إماراتية'};
    } else if (e164Phone.startsWith('+20')) {
      return {'country': 'مصر 🇪🇬', 'carrier': 'شبكة مصرية'};
    }
    return {'country': 'دولي 🌐', 'carrier': 'مزود اتصالات دولي'};
  }

  static Future<List<IdentityProfile>> searchOnline(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.isEmpty) return [];

    final isPhoneQuery = RegExp(r'^[\d+\s\-()]{6,}$').hasMatch(query);

    if (customBackendUrl.isNotEmpty) {
      try {
        final res = await http
            .get(Uri.parse('$customBackendUrl/api/v1/search?q=${Uri.encodeComponent(query)}'))
            .timeout(const Duration(seconds: 5));
        if (res.statusCode == 200) {
          final List data = jsonDecode(res.body);
          if (data.isNotEmpty) {
            return data.map((j) => _parseBackendJson(j)).toList();
          }
        }
      } catch (_) {}
    }

    if (!isPhoneQuery) {
      return _cloudMemoryCache.values.where((p) {
        final inPrimary = p.primaryName.toLowerCase().contains(query.toLowerCase());
        final inTags = p.registeredNames.any((t) => t.name.toLowerCase().contains(query.toLowerCase()));
        return inPrimary || inTags;
      }).toList();
    }

    final e164 = normalizePhone(query);
    final cleanDigits = e164.replaceAll('+', '');
    final telecom = detectTelecomInfo(e164);

    final cached = _cloudMemoryCache[e164];
    String detectedName = cached?.primaryName ?? 'مستخدم ($e164)';
    String? avatar;
    final List<SocialAccount> liveSocials = [];

    try {
      final tgUrl = 'https://t.me/$e164';
      final tgRes = await http.get(Uri.parse(tgUrl)).timeout(const Duration(seconds: 4));
      if (tgRes.statusCode == 200) {
        final body = tgRes.body;
        final titleMatch = RegExp(r'<meta property="og:title" content="([^"]+)"').firstMatch(body);
        final imgMatch = RegExp(r'<meta property="og:image" content="([^"]+)"').firstMatch(body);

        final ogTitle = titleMatch?.group(1) ?? '';
        if (ogTitle.isNotEmpty && !ogTitle.startsWith('Telegram: Contact')) {
          detectedName = ogTitle;
          avatar = imgMatch?.group(1);
        }

        liveSocials.add(
          SocialAccount(
            platform: 'تيليجرام (Telegram)',
            handleOrUrl: 't.me/$e164',
            launchUrl: tgUrl,
            icon: Icons.send,
            color: const Color(0xFF0088CC),
            isVerified: ogTitle.isNotEmpty && !ogTitle.startsWith('Telegram'),
          ),
        );
      }
    } catch (_) {}

    liveSocials.add(
      SocialAccount(
        platform: 'واتساب (WhatsApp)',
        handleOrUrl: 'wa.me/$cleanDigits',
        launchUrl: 'https://wa.me/$cleanDigits',
        icon: Icons.chat,
        color: const Color(0xFF25D366),
        isVerified: true,
      ),
    );

    liveSocials.add(
      SocialAccount(
        platform: 'بحث فيسبوك بالرقم',
        handleOrUrl: 'facebook.com/search/top?q=$cleanDigits',
        launchUrl: 'https://www.facebook.com/search/top?q=$cleanDigits',
        icon: Icons.facebook,
        color: const Color(0xFF1877F2),
        isVerified: false,
      ),
    );

    final tags = cached?.registeredNames ??
        [
          RegisteredTag(name: detectedName, count: 1),
        ];

    final profile = IdentityProfile(
      phoneNumber: e164,
      primaryName: detectedName,
      country: telecom['country']!,
      carrier: telecom['carrier']!,
      avatarUrl: avatar,
      registeredNames: tags,
      socialAccounts: liveSocials,
    );

    _cloudMemoryCache[e164] = profile;
    return [profile];
  }

  static Future<void> addTagToNumber(String phone, String newTag) async {
    final e164 = normalizePhone(phone);
    final existing = _cloudMemoryCache[e164];
    final telecom = detectTelecomInfo(e164);

    if (existing != null) {
      final idx = existing.registeredNames.indexWhere((t) => t.name == newTag);
      if (idx != -1) {
        final old = existing.registeredNames[idx];
        existing.registeredNames[idx] = RegisteredTag(name: old.name, count: old.count + 1);
      } else {
        existing.registeredNames.insert(0, RegisteredTag(name: newTag, count: 1));
      }
    } else {
      _cloudMemoryCache[e164] = IdentityProfile(
        phoneNumber: e164,
        primaryName: newTag,
        country: telecom['country']!,
        carrier: telecom['carrier']!,
        registeredNames: [RegisteredTag(name: newTag, count: 1)],
        socialAccounts: [
          SocialAccount(
            platform: 'واتساب (WhatsApp)',
            handleOrUrl: 'wa.me/${e164.replaceAll('+', '')}',
            launchUrl: 'https://wa.me/${e164.replaceAll('+', '')}',
            icon: Icons.chat,
            color: const Color(0xFF25D366),
            isVerified: true,
          ),
        ],
      );
    }

    if (customBackendUrl.isNotEmpty) {
      try {
        await http.post(
          Uri.parse('$customBackendUrl/api/v1/tags'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'phone': e164, 'tag_name': newTag}),
        );
      } catch (_) {}
    }
  }

  static IdentityProfile _parseBackendJson(Map<String, dynamic> j) {
    final phone = j['phone'] ?? '';
    return IdentityProfile(
      phoneNumber: phone,
      primaryName: j['primary_name'] ?? 'غير معروف',
      country: j['country'] ?? 'غير محدد',
      carrier: j['carrier'] ?? 'غير محدد',
      registeredNames: (j['registered_names'] as List? ?? [])
          .map((t) => RegisteredTag(name: t['tag_name'] ?? '', count: t['occurrence_count'] ?? 1))
          .toList(),
      socialAccounts: (j['social_accounts'] as List? ?? [])
          .map((s) => SocialAccount(
                platform: s['platform'] ?? '',
                handleOrUrl: s['handle_or_url'] ?? '',
                launchUrl: s['handle_or_url'] ?? '',
                icon: Icons.link,
                color: Colors.blue,
                isVerified: s['is_verified'] ?? false,
              ))
          .toList(),
    );
  }
}

// =========================================================
// 3. الشاشة الرئيسية وإدارة الصلاحيات (Main UI & Permissions)
// =========================================================
class MainIdentityScreen extends StatefulWidget {
  const MainIdentityScreen({super.key});

  @override
  State<MainIdentityScreen> createState() => _MainIdentityScreenState();
}

class _MainIdentityScreenState extends State<MainIdentityScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<IdentityProfile> _results = [];
  IdentityProfile? _selectedProfile;
  bool _isLoading = false;
  bool _hasSearched = false;
  String? _statusMessage;

  bool _contactsGranted = false;
  bool _phoneGranted = false;
  bool _overlayGranted = false;
  int _syncedContactsCount = 0;

  @override
  void initState() {
    super.initState();
    _checkAndRequestPermissions();
  }

  Future<void> _checkAndRequestPermissions() async {
    final statuses = await [
      Permission.contacts,
      Permission.phone,
      Permission.systemAlertWindow,
    ].request();

    setState(() {
      _contactsGranted = statuses[Permission.contacts]?.isGranted ?? false;
      _phoneGranted = statuses[Permission.phone]?.isGranted ?? false;
      _overlayGranted = statuses[Permission.systemAlertWindow]?.isGranted ?? false;
    });

    if (_contactsGranted) {
      _syncDeviceContacts();
    }
  }

  Future<void> _syncDeviceContacts() async {
    try {
      if (await FlutterContacts.requestPermission(readonly: true)) {
        final contacts = await FlutterContacts.getContacts(withProperties: true);
        int count = 0;
        for (final c in contacts) {
          if (c.phones.isNotEmpty && c.displayName.isNotEmpty) {
            await LiveIdentityEngine.addTagToNumber(c.phones.first.number, c.displayName);
            count++;
          }
        }
        if (mounted) {
          setState(() {
            _syncedContactsCount = count;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _performSearch([String? preset]) async {
    if (preset != null) _searchController.text = preset;
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _hasSearched = true;
      _statusMessage = null;
      _selectedProfile = null;
    });

    try {
      final matches = await LiveIdentityEngine.searchOnline(query);
      setState(() {
        _results = matches;
        if (matches.length == 1) {
          _selectedProfile = matches.first;
        }
      });
    } catch (e) {
      setState(() {
        _statusMessage = 'حدث خطأ أثناء الاتصال بالإنترنت. تأكد من توفر الشبكة.';
      });
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _openSocialUrl(String urlString) async {
    final uri = Uri.parse(urlString.startsWith('http') ? urlString : 'https://$urlString');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر فتح الرابط: $urlString')),
        );
      }
    }
  }

  void _simulateIncomingCallPopup(IdentityProfile profile) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          backgroundColor: const Color(0xFF0D47A1),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Chip(
                      label: Text('مكالمة واردة الآن', style: TextStyle(fontSize: 12)),
                      backgroundColor: Colors.greenAccent,
                    ),
                    Icon(Icons.ring_volume, color: Colors.white),
                  ],
                ),
                const SizedBox(height: 16),
                CircleAvatar(
                  radius: 32,
                  backgroundColor: Colors.white,
                  child: Text(
                    profile.primaryName.characters.first,
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  profile.primaryName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  '${profile.phoneNumber} • ${profile.carrier}',
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
                const SizedBox(height: 12),
                Text(
                  'الأسماء المسجلة: ${profile.registeredNames.map((e) => e.name).join(" ، ")}',
                  style: const TextStyle(color: Colors.amberAccent, fontSize: 13),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('إغلاق النافذة المنبثقة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAddTagDialog(IdentityProfile profile) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تسجيل اسم جديد لهذا الرقم'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              hintText: 'اكتب الاسم كما تعرفه...',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () async {
                final text = controller.text.trim();
                if (text.isNotEmpty) {
                  await LiveIdentityEngine.addTagToNumber(profile.phoneNumber, text);
                  setState(() {});
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('حفظ ومزامنة'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allPermissionsReady = _contactsGranted && _phoneGranted && _overlayGranted;

    return Scaffold(
      backgroundColor: const Color(0xFFF2F5F9),
      appBar: AppBar(
        title: const Text('كاشف الهوية والتواصل', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'تحديث الصلاحيات والمزامنة',
            icon: const Icon(Icons.security),
            onPressed: _checkAndRequestPermissions,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: allPermissionsReady ? Colors.green.shade50 : Colors.amber.shade50,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          allPermissionsReady ? Icons.verified_user : Icons.warning_amber_rounded,
                          color: allPermissionsReady ? Colors.green.shade800 : Colors.orange.shade900,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            allPermissionsReady
                                ? 'جميع الصلاحيات مفعلة • تمت مزامنة $_syncedContactsCount جهة اتصال'
                                : 'بعض الصلاحيات مطلوبة لتفعيل كشف المتصل ومزامنة الأسماء',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ),
                        if (!allPermissionsReady)
                          TextButton(
                            onPressed: _checkAndRequestPermissions,
                            child: const Text('تفعيل الآن'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        _permChip('جهات الاتصال', _contactsGranted),
                        _permChip('الهاتف', _phoneGranted),
                        _permChip('الظهور فوق التطبيقات', _overlayGranted),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'البحث الفوري بالرقم أو الاسم',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onSubmitted: (_) => _performSearch(),
                            decoration: InputDecoration(
                              hintText: 'أدخل الرقم (77XXXXXXX) أو الاسم...',
                              prefixIcon: const Icon(Icons.search),
                              filled: true,
                              fillColor: const Color(0xFFF2F5F9),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton(
                          onPressed: () => _performSearch(),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('بحث'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 12),
                      Text('جاري الفحص عبر الإنترنت وجلب الحسابات المرتبطة...'),
                    ],
                  ),
                ),
              )
            else if (_statusMessage != null)
              Center(child: Text(_statusMessage!, style: const TextStyle(color: Colors.red)))
            else if (_hasSearched && _results.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('لا توجد نتائج مطابقة لهذا الاسم، جرب البحث برقم الهاتف مباشرة.'),
                ),
              ),
            if (_results.length > 1) ...[
              const Text('اختر النتيجة:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ..._results.map((p) => Card(
                    child: ListTile(
                      leading: CircleAvatar(child: Text(p.primaryName.characters.first)),
                      title: Text(p.primaryName, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('${p.phoneNumber} • ${p.carrier}'),
                      onTap: () => setState(() => _selectedProfile = p),
                    ),
                  )),
            ],
            if (_selectedProfile != null) _buildProfileCard(_selectedProfile!),
          ],
        ),
      ),
    );
  }

  Widget _permChip(String label, bool granted) {
    return Chip(
      avatar: Icon(
        granted ? Icons.check_circle : Icons.cancel,
        size: 16,
        color: granted ? Colors.green : Colors.red,
      ),
      label: Text(label, style: const TextStyle(fontSize: 11)),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildProfileCard(IdentityProfile profile) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundImage: profile.avatarUrl != null ? NetworkImage(profile.avatarUrl!) : null,
                      child: profile.avatarUrl == null
                          ? Text(profile.primaryName.characters.first, style: const TextStyle(fontSize: 22))
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.primaryName,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          SelectableText(
                            profile.phoneNumber,
                            style: const TextStyle(fontSize: 15, color: Colors.black87),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'معاينة نافذة المتصل المنبثقة',
                      icon: const Icon(Icons.call_received),
                      onPressed: () => _simulateIncomingCallPopup(profile),
                    ),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _infoCol('الدولة', profile.country),
                    _infoCol('الشبكة', profile.carrier),
                    _infoCol('الأسماء المسجلة', '${profile.registeredNames.length}'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'الأسماء المسجلة لدى المستخدمين',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    TextButton.icon(
                      onPressed: () => _showAddTagDialog(profile),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('إضافة اسم'),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: profile.registeredNames
                      .map((t) => Chip(label: Text('${t.name} (${t.count})')))
                      .toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'مواقع التواصل الاجتماعي المرتبطة',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ...profile.socialAccounts.map((acc) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: acc.color.withOpacity(0.15),
                        child: Icon(acc.icon, color: acc.color),
                      ),
                      title: Row(
                        children: [
                          Text(acc.platform, style: const TextStyle(fontWeight: FontWeight.bold)),
                          if (acc.isVerified) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.verified, size: 16, color: Colors.blue),
                          ],
                        ],
                      ),
                      subtitle: Text(acc.handleOrUrl),
                      trailing: const Icon(Icons.open_in_new, size: 18),
                      onTap: () => _openSocialUrl(acc.launchUrl),
                    )),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _infoCol(String label, String val) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 4),
        Text(val, style: const TextStyle(fontWeight: FontWeight.bold)),
      ],
    );
  }
}
