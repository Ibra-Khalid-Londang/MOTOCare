import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_back_button.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../auth/presentation/auth_state_provider.dart';

/// Model data mekanik untuk manajemen admin (UC-07)
class AdminMechanicItem {
  final String id;
  final String name;
  final String phone;
  final String workshop;
  final String specialty;
  final String area;
  final bool isApproved;

  const AdminMechanicItem({
    required this.id,
    required this.name,
    required this.phone,
    required this.workshop,
    required this.specialty,
    required this.area,
    this.isApproved = true,
  });

  AdminMechanicItem copyWith({bool? isApproved}) {
    return AdminMechanicItem(
      id: id,
      name: name,
      phone: phone,
      workshop: workshop,
      specialty: specialty,
      area: area,
      isApproved: isApproved ?? this.isApproved,
    );
  }
}

/// Model ulasan pelanggan untuk moderasi Admin (`admin_moderate_review`)
class AdminReviewItem {
  final String id;
  final int rating;
  final String comment;
  final bool isPublicApproved;

  const AdminReviewItem({
    required this.id,
    required this.rating,
    required this.comment,
    required this.isPublicApproved,
  });

  AdminReviewItem copyWith({bool? isPublicApproved}) {
    return AdminReviewItem(
      id: id,
      rating: rating,
      comment: comment,
      isPublicApproved: isPublicApproved ?? this.isPublicApproved,
    );
  }
}

/// Model bengkel mitra menunggu verifikasi Admin
class AdminPendingWorkshopItem {
  final String id;
  final String name;
  final String address;
  final String serviceRegion;

  const AdminPendingWorkshopItem({
    required this.id,
    required this.name,
    required this.address,
    required this.serviceRegion,
  });
}

/// Dashboard Khusus Administrator MotoCare (Sesuai UC-07 & Sequence Diagram Data Mekanik)
class AdminHomeScreen extends ConsumerStatefulWidget {
  const AdminHomeScreen({
    super.key,
    this.previewPendingWorkshops = const <AdminPendingWorkshopItem>[],
    this.previewReviews = const <AdminReviewItem>[],
  });

  final List<AdminPendingWorkshopItem> previewPendingWorkshops;
  final List<AdminReviewItem> previewReviews;

  @override
  ConsumerState<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends ConsumerState<AdminHomeScreen> {
  final List<AdminMechanicItem> _pendingMechanics = <AdminMechanicItem>[];
  final List<AdminMechanicItem> _activeMechanics = <AdminMechanicItem>[];
  final List<AdminPendingWorkshopItem> _pendingWorkshops =
      <AdminPendingWorkshopItem>[];
  final List<AdminReviewItem> _reviewsForModeration = <AdminReviewItem>[];
  bool _isLoading = false;
  int _totalCustomers = 0;
  int _completedOrders = 0;
  int _verifiedWorkshops = 0;

  bool get _isLiveSupabase =>
      AppEnv.isSupabaseConfigured &&
      !AppEnv.useMock &&
      !WidgetsBinding.instance.toString().contains('TestWidgetsFlutterBinding');

  @override
  void initState() {
    super.initState();
    if (widget.previewPendingWorkshops.isNotEmpty) {
      _pendingWorkshops.addAll(widget.previewPendingWorkshops);
    }
    if (widget.previewReviews.isNotEmpty) {
      _reviewsForModeration.addAll(widget.previewReviews);
    }
    if (_isLiveSupabase) {
      Future.microtask(_loadAdminDashboard);
    } else {
      _pendingMechanics.addAll(const <AdminMechanicItem>[
        AdminMechanicItem(
          id: 'mech-p-01',
          name: 'Rahmat Hidayat',
          phone: '081265443322',
          workshop: 'Bengkel Samudera Pase',
          specialty: 'Mesin 4-Tak & Transmisi CVT',
          area: 'Banda Sakti, Kota Lhokseumawe',
          isApproved: false,
        ),
        AdminMechanicItem(
          id: 'mech-p-02',
          name: 'Teuku Iskandar',
          phone: '085299881122',
          workshop: 'Karya Motor Panton Labu',
          specialty: 'Kelistrikan & Injeksi ECU',
          area: 'Tanah Jambo Aye, Aceh Utara',
          isApproved: false,
        ),
      ]);
      _activeMechanics.addAll(const <AdminMechanicItem>[
        AdminMechanicItem(
          id: 'mech-a-01',
          name: 'Budi Santoso',
          phone: '081200000001',
          workshop: 'Bengkel Resmi Samudera Motor',
          specialty: 'Servis Ringan & Ganti Ban Darurat',
          area: 'Kota Lhokseumawe & Sekitarnya',
        ),
        AdminMechanicItem(
          id: 'mech-a-02',
          name: 'Hasan Basri',
          phone: '081200000002',
          workshop: 'Bengkel Maju Bersama Krueng Geukueh',
          specialty: 'Mesin Karbu / Injeksi & Radiator',
          area: 'Dewantara, Aceh Utara',
        ),
      ]);
      if (_pendingWorkshops.isEmpty) {
        _pendingWorkshops.add(
          const AdminPendingWorkshopItem(
            id: 'demo-workshop',
            name: 'Bengkel Samudera Pase',
            address: 'Banda Sakti',
            serviceRegion: 'Kota Lhokseumawe',
          ),
        );
      }
      if (_reviewsForModeration.isEmpty) {
        _reviewsForModeration.add(
          const AdminReviewItem(
            id: 'demo-review',
            rating: 5,
            comment: 'Mekanik menjelaskan biaya sebelum mengganti aki.',
            isPublicApproved: false,
          ),
        );
      }
      _totalCustomers = 25;
      _completedOrders = 14;
      _verifiedWorkshops = 6;
    }
  }

  Future<void> _loadAdminDashboard() async {
    if (!_isLiveSupabase) return;
    setState(() => _isLoading = true);
    try {
      final client = Supabase.instance.client;
      final mechanicsRows = await client
          .from('mechanics')
          .select(
            'id, full_name, phone_number, specialties, service_area, is_verified',
          )
          .eq('is_simulation', false)
          .order('created_at', ascending: false);

      final profilesRows = await client
          .from('profiles')
          .select('id')
          .eq('role', 'owner')
          .eq('is_simulation', false);

      final completedRows = await client
          .from('assistance_requests')
          .select('id')
          .eq('status', 'SELESAI')
          .eq('is_simulation', false);

      final workshopsRows = await client
          .from('workshops')
          .select('id')
          .eq('is_verified_partner', true);

      final unverifiedWorkshopsRows = await client
          .from('workshops')
          .select('id, name, address, service_region')
          .eq('is_verified_partner', false)
          .order('created_at', ascending: false);

      List<dynamic> reviewRows = const <dynamic>[];
      try {
        reviewRows =
            await client
                    .from('reviews')
                    .select('id, rating, comment, is_public_approved')
                    .eq('is_simulation', false)
                    .not('comment', 'is', null)
                    .order('created_at', ascending: false)
                    .limit(20)
                as List<dynamic>;
      } catch (_) {}

      final pendingWorkshops = <AdminPendingWorkshopItem>[];
      for (final raw in (unverifiedWorkshopsRows as List<dynamic>)) {
        final row = raw as Map<String, dynamic>;
        pendingWorkshops.add(
          AdminPendingWorkshopItem(
            id: (row['id'] ?? '').toString(),
            name: (row['name'] ?? 'Bengkel').toString(),
            address: (row['address'] ?? '-').toString(),
            serviceRegion: (row['service_region'] ?? 'Kota Lhokseumawe')
                .toString(),
          ),
        );
      }

      final reviewsForModeration = <AdminReviewItem>[];
      for (final raw in reviewRows) {
        final row = raw as Map<String, dynamic>;
        final comment = (row['comment'] ?? '').toString().trim();
        if (comment.isEmpty) continue;
        reviewsForModeration.add(
          AdminReviewItem(
            id: (row['id'] ?? '').toString(),
            rating: (row['rating'] as num?)?.toInt() ?? 5,
            comment: comment,
            isPublicApproved: (row['is_public_approved'] as bool?) ?? false,
          ),
        );
      }

      final pending = <AdminMechanicItem>[];
      final active = <AdminMechanicItem>[];

      for (final raw in (mechanicsRows as List<dynamic>)) {
        final row = raw as Map<String, dynamic>;
        final specs =
            (row['specialties'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .join(', ') ??
            'Servis Darurat';
        final verified = (row['is_verified'] as bool?) ?? false;
        final item = AdminMechanicItem(
          id: (row['id'] ?? '').toString(),
          name: (row['full_name'] ?? 'Mekanik MotoCare').toString(),
          phone: (row['phone_number'] ?? '-').toString(),
          workshop: 'Mitra Lapangan MotoCare',
          specialty: specs.isNotEmpty ? specs : 'Servis Darurat',
          area: (row['service_area'] ?? 'Kota Lhokseumawe').toString(),
          isApproved: verified,
        );
        if (verified) {
          active.add(item);
        } else {
          pending.add(item);
        }
      }

      if (!mounted) return;
      setState(() {
        _pendingMechanics
          ..clear()
          ..addAll(pending);
        _activeMechanics
          ..clear()
          ..addAll(active);
        _pendingWorkshops
          ..clear()
          ..addAll(pendingWorkshops);
        _reviewsForModeration
          ..clear()
          ..addAll(reviewsForModeration);
        _totalCustomers = (profilesRows as List<dynamic>).length;
        _completedOrders = (completedRows as List<dynamic>).length;
        _verifiedWorkshops = (workshopsRows as List<dynamic>).length;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        AppToast.showError(context, 'Gagal memuat data admin: $e');
      }
    }
  }

  Future<void> _approveMechanic(int index) async {
    final item = _pendingMechanics[index];
    if (_isLiveSupabase) {
      try {
        await Supabase.instance.client.rpc(
          'admin_set_mechanic_verified',
          params: <String, dynamic>{
            'p_mechanic_id': item.id,
            'p_verified': true,
          },
        );
      } catch (e) {
        if (mounted) AppToast.showError(context, 'Gagal menyetujui: $e');
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _pendingMechanics.removeWhere((row) => row.id == item.id);
      _activeMechanics.insert(0, item.copyWith(isApproved: true));
    });
    HapticFeedback.heavyImpact();
    AppToast.showSuccess(
      context,
      'Akun mekanik ${item.name} berhasil disetujui & aktif!',
    );
  }

  Future<void> _approveWorkshop(int index) async {
    final item = _pendingWorkshops[index];
    if (_isLiveSupabase) {
      try {
        await Supabase.instance.client
            .from('workshops')
            .update(<String, dynamic>{'is_verified_partner': true})
            .eq('id', item.id);
      } catch (e) {
        if (mounted) {
          AppToast.showError(context, 'Gagal memverifikasi bengkel: $e');
        }
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _pendingWorkshops.removeWhere((row) => row.id == item.id);
      _verifiedWorkshops++;
    });
    AppToast.showSuccess(context, 'Bengkel ${item.name} kini terverifikasi.');
  }

  Future<void> _moderateReview(int index, bool approve) async {
    final item = _reviewsForModeration[index];
    if (_isLiveSupabase) {
      try {
        await Supabase.instance.client.rpc(
          'admin_moderate_review',
          params: <String, dynamic>{
            'p_review_id': item.id,
            'p_approved': approve,
          },
        );
      } catch (e) {
        if (mounted) AppToast.showError(context, 'Gagal memoderasi ulasan: $e');
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _reviewsForModeration[index] = item.copyWith(isPublicApproved: approve);
    });
    AppToast.showSuccess(
      context,
      approve
          ? 'Ulasan disetujui untuk tayang publik.'
          : 'Ulasan disembunyikan dari publik.',
    );
  }

  Future<void> _rejectMechanic(int index) async {
    final item = _pendingMechanics[index];
    final confirmed = await ConfirmationDialog.show(
      context,
      title: 'Tolak pendaftaran?',
      message: 'Data pendaftaran ${item.name} akan dihapus.',
      confirmLabel: 'Tolak',
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    if (_isLiveSupabase) {
      try {
        await Supabase.instance.client
            .from('mechanics')
            .delete()
            .eq('id', item.id);
      } catch (e) {
        if (mounted) AppToast.showError(context, 'Gagal menolak mekanik: $e');
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _pendingMechanics.removeWhere((row) => row.id == item.id);
    });
    AppToast.showInfo(context, 'Pendaftaran mekanik ${item.name} ditolak.');
  }

  Future<void> _deleteMechanic(int index) async {
    final item = _activeMechanics[index];
    final confirmed = await ConfirmationDialog.show(
      context,
      title: 'Hapus Data Mekanik',
      message: 'Hapus data mekanik "${item.name}" dari sistem MotoCare?',
      confirmLabel: 'Ya, Hapus',
      isDestructive: true,
    );

    if (confirmed == true && mounted) {
      if (_isLiveSupabase) {
        try {
          await Supabase.instance.client
              .from('mechanics')
              .delete()
              .eq('id', item.id);
        } catch (e) {
          if (mounted) AppToast.showError(context, 'Gagal menghapus: $e');
          return;
        }
      }
      if (!mounted) return;
      setState(() {
        _activeMechanics.removeWhere((row) => row.id == item.id);
      });
      HapticFeedback.heavyImpact();
      AppToast.showSuccess(context, 'Mekanik ${item.name} berhasil dihapus.');
    }
  }

  void _showAddMechanicDialog() {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final workshopCtrl = TextEditingController();
    final specialtyCtrl = TextEditingController();
    final areaCtrl = TextEditingController(
      text: 'Kota Lhokseumawe & Aceh Utara',
    );

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Tambah Mekanik Baru',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Form(
                key: formKey,
                child: TextFormField(
                  controller: nameCtrl,
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Isi nama mekanik.'
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Nama Lengkap Mekanik',
                    hintText: 'Contoh: Hendra Wijaya',
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Nomor WhatsApp',
                  hintText: '081234567890',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: workshopCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Bengkel Induk',
                  hintText: 'Bengkel Samudera',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: specialtyCtrl,
                decoration: const InputDecoration(
                  labelText: 'Spesialisasi Keahlian',
                  hintText: 'Mesin, Ban, Aki',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: areaCtrl,
                decoration: const InputDecoration(labelText: 'Wilayah Layanan'),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final cleanName = nameCtrl.text.trim();
              final cleanPhone = phoneCtrl.text.trim();
              if (!formKey.currentState!.validate()) return;

              if (_isLiveSupabase) {
                try {
                  final inserted = await Supabase.instance.client
                      .from('mechanics')
                      .insert(<String, dynamic>{
                        'full_name': cleanName,
                        'phone_number': cleanPhone.isNotEmpty
                            ? cleanPhone
                            : '-',
                        'specialties': specialtyCtrl.text
                            .split(',')
                            .map((e) => e.trim())
                            .where((e) => e.isNotEmpty)
                            .toList(),
                        'service_area': areaCtrl.text.trim(),
                        'is_available': true,
                        'is_verified': true,
                        'is_simulation': false,
                      })
                      .select()
                      .single();
                  if (!ctx.mounted) return;
                  Navigator.of(ctx).pop();
                  setState(() {
                    _activeMechanics.insert(
                      0,
                      AdminMechanicItem(
                        id: inserted['id'].toString(),
                        name: cleanName,
                        phone: cleanPhone,
                        workshop: workshopCtrl.text.trim().isNotEmpty
                            ? workshopCtrl.text.trim()
                            : 'Mitra MotoCare',
                        specialty: specialtyCtrl.text.trim(),
                        area: areaCtrl.text.trim(),
                      ),
                    );
                  });
                } catch (e) {
                  if (ctx.mounted) {
                    AppToast.showError(ctx, 'Gagal menyimpan ke Supabase: $e');
                  }
                  return;
                }
              } else {
                setState(() {
                  _activeMechanics.insert(
                    0,
                    AdminMechanicItem(
                      id: 'mech-new-${DateTime.now().millisecondsSinceEpoch}',
                      name: cleanName,
                      phone: cleanPhone,
                      workshop: workshopCtrl.text.trim(),
                      specialty: specialtyCtrl.text.trim(),
                      area: areaCtrl.text.trim(),
                    ),
                  );
                });
                Navigator.of(ctx).pop();
              }
              if (mounted) {
                AppToast.showSuccess(
                  context,
                  'Mekanik baru berhasil ditambahkan!',
                );
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final displayName = user?.fullName ?? 'Administrator';
    final int totalMech = _activeMechanics.length + _pendingMechanics.length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        leading: canNavigateBack(context)
            ? const AppBarBackButton(fallbackRoute: '/home')
            : null,
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const Text(
              'Panel administrator',
              style: TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          if (_isLiveSupabase)
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'Segarkan Data',
              onPressed: _loadAdminDashboard,
            ),
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            tooltip: 'Notifikasi',
            onPressed: () => context.push('/notifications'),
          ),
          IconButton(
            icon: const Icon(Icons.person_outline_rounded),
            tooltip: 'Profil',
            onPressed: () => context.push('/profile'),
          ),
        ],
      ),
      body: AppBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _loadAdminDashboard,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              children: <Widget>[
                // Banner Wilayah Kontrol
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.cream,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.peach),
                  ),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.admin_panel_settings_rounded,
                        color: AppColors.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _isLiveSupabase
                              ? 'Kelola mitra dan ulasan pelanggan.'
                              : 'Demo admin • Perubahan hanya berlaku di sesi ini.',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator()),
                  ),

                // Metrik Ringkasan Eksekutif (4 Kartu Real Data)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _buildAdminMetric(
                        'Total Mekanik',
                        '$totalMech Akun',
                        '${_activeMechanics.length} aktif • ${_pendingMechanics.length} menunggu',
                        Icons.handyman_rounded,
                        AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildAdminMetric(
                        'Total Pelanggan',
                        '$_totalCustomers Akun',
                        'Pengendara Terdaftar',
                        Icons.people_rounded,
                        AppColors.skyBlue,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _buildAdminMetric(
                        'Panggilan Selesai',
                        '$_completedOrders Kasus',
                        'Area Lhokseumawe & AU',
                        Icons.task_alt_rounded,
                        AppColors.emerald,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildAdminMetric(
                        'Bengkel Rekanan',
                        '$_verifiedWorkshops Terverifikasi',
                        'Direktori Terdaftar',
                        Icons.storefront_rounded,
                        const Color(0xFFFF9B54),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Bagian Verifikasi Akun Mekanik Baru (Metode B)
                Row(
                  children: <Widget>[
                    const Flexible(
                      child: Text(
                        'Verifikasi Mekanik Baru',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_pendingMechanics.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warning,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${_pendingMechanics.length}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),

                if (_pendingMechanics.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Center(
                      child: Text(
                        'Semua permohonan pendaftaran mekanik telah diverifikasi.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  )
                else
                  ...List.generate(_pendingMechanics.length, (index) {
                    final item = _pendingMechanics[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.5),
                          width: 1.2,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 2,
                            children: <Widget>[
                              Text(
                                item.name,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const Text(
                                'Menunggu Persetujuan',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.warning,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${item.workshop} • WA: ${item.phone}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Keahlian: ${item.specialty}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryText,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Wilayah: ${item.area}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _rejectMechanic(index),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.error,
                                  ),
                                  child: const Text('Tolak'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: ElevatedButton.icon(
                                  onPressed: () => _approveMechanic(index),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.emerald,
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(
                                    Icons.check_circle_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Setujui Akun'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),

                const SizedBox(height: 20),

                // Kelola Data Mekanik Terdaftar (CRUD UC-07)
                Row(
                  children: <Widget>[
                    const Expanded(
                      child: Text(
                        'Data Mekanik Terdaftar',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _showAddMechanicDialog,
                      icon: const Icon(Icons.person_add_rounded, size: 16),
                      label: const Text(
                        'Tambah',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                ...List.generate(_activeMechanics.length, (index) {
                  final item = _activeMechanics[index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceBright,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.cream,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.handyman_rounded,
                            color: AppColors.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                item.name,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item.workshop} • ${item.phone}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.specialty,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: AppColors.error,
                            size: 20,
                          ),
                          tooltip: 'Hapus Data Mekanik',
                          onPressed: () => _deleteMechanic(index),
                        ),
                      ],
                    ),
                  );
                }),

                if (_pendingWorkshops.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 20),
                  Row(
                    children: <Widget>[
                      const Expanded(
                        child: Text(
                          'Persetujuan Bengkel Mitra',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${_pendingWorkshops.length} Menunggu',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFB45309),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...List.generate(_pendingWorkshops.length, (index) {
                    final ws = _pendingWorkshops[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceBright,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final isCompact = constraints.maxWidth < 310;
                          final info = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                ws.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${ws.serviceRegion} • ${ws.address}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          );
                          final actionButton = ElevatedButton(
                            key: Key('admin_verify_workshop_${ws.id}'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: () => _approveWorkshop(index),
                            child: const Text(
                              'Verifikasi',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                          if (isCompact) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    const Icon(
                                      Icons.store_mall_directory_rounded,
                                      color: AppColors.primary,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(child: info),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                actionButton,
                              ],
                            );
                          }
                          return Row(
                            children: <Widget>[
                              const Icon(
                                Icons.store_mall_directory_rounded,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: info),
                              const SizedBox(width: 8),
                              actionButton,
                            ],
                          );
                        },
                      ),
                    );
                  }),
                ],

                if (_isLiveSupabase ||
                    _reviewsForModeration.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 20),
                  Row(
                    children: <Widget>[
                      const Expanded(
                        child: Text(
                          'Moderasi Ulasan Pelanggan',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        '${_reviewsForModeration.where((r) => !r.isPublicApproved).length} Menunggu',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_reviewsForModeration.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceBright,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Text(
                        'Belum ada ulasan berkomentar untuk dimoderasi.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  else
                    ...List.generate(_reviewsForModeration.length, (index) {
                      final rev = _reviewsForModeration[index];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceBright,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Row(
                                    children: <Widget>[
                                      const Icon(
                                        Icons.star_rounded,
                                        color: Color(0xFFF59E0B),
                                        size: 16,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          '${rev.rating}/5',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: rev.isPublicApproved
                                          ? const Color(0xFFDCFCE7)
                                          : const Color(0xFFFEF3C7),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      rev.isPublicApproved
                                          ? 'Tayang Publik'
                                          : 'Tersembunyi',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: rev.isPublicApproved
                                            ? const Color(0xFF15803D)
                                            : const Color(0xFFB45309),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              rev.comment,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: <Widget>[
                                if (!rev.isPublicApproved)
                                  Expanded(
                                    child: ElevatedButton(
                                      key: Key(
                                        'admin_approve_review_${rev.id}',
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                      onPressed: () =>
                                          _moderateReview(index, true),
                                      child: const Text(
                                        'Tayangkan',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  Expanded(
                                    child: OutlinedButton(
                                      key: Key('admin_hide_review_${rev.id}'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.error,
                                        side: const BorderSide(
                                          color: Color(0xFFFCA5A5),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                      onPressed: () =>
                                          _moderateReview(index, false),
                                      child: const Text(
                                        'Sembunyikan',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                ],

                const SizedBox(height: AppTokens.tabContentBottomPadding),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAdminMetric(
    String title,
    String value,
    String subtitle,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceBright,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 10,
              color: AppColors.textSecondary,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
