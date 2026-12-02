import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';

import '../core/theme/app_colors.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  User? get user => FirebaseAuth.instance.currentUser;

  late final TextEditingController _nameController;
  late final TextEditingController _gradeController;

  final ImagePicker _picker = ImagePicker();
  final ImageCropper _cropper = ImageCropper();

  bool _isLoading = false;
  bool _isLoadingData = true;
  bool _isPickingImage = false;
  bool _isCropping = false;

  Uint8List? _photoBytes;
  String? _selectedAvatarUrl;

  final List<String> _avatarUrls = [
    'https://api.dicebear.com/7.x/bottts/png?seed=Felix',
    'https://api.dicebear.com/7.x/bottts/png?seed=Aneka',
    'https://api.dicebear.com/7.x/bottts/png?seed=Milo',
    'https://api.dicebear.com/7.x/bottts/png?seed=Budi',
    'https://api.dicebear.com/7.x/bottts/png?seed=Siti',
  ];

  @override
  void initState() {
    super.initState();

    _nameController = TextEditingController(text: user?.displayName ?? '');

    _gradeController = TextEditingController();

    _loadUserFirestoreData();

    // Memulihkan foto jika Android menghentikan aktivitas saat galeri terbuka.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _recoverLostImage();
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _gradeController.dispose();
    super.dispose();
  }

  Future<void> _loadUserFirestoreData() async {
    final currentUser = user;

    if (currentUser == null) {
      if (mounted) {
        setState(() => _isLoadingData = false);
      }
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .get();

      if (!mounted) return;

      if (doc.exists) {
        final data = doc.data() ?? {};

        setState(() {
          final name = data['fullName']?.toString() ?? '';

          if (name.isNotEmpty) {
            _nameController.text = name;
          }

          _gradeController.text = data['schoolGrade']?.toString() ?? '';

          final b64 = data['photoBase64']?.toString();

          if (b64 != null && b64.isNotEmpty) {
            try {
              _photoBytes = base64Decode(b64);
              _selectedAvatarUrl = null;
            } catch (_) {
              _photoBytes = null;
            }
          }

          if (_photoBytes == null) {
            _selectedAvatarUrl =
                data['photoUrl']?.toString() ?? currentUser.photoURL;
          }
        });
      } else {
        _selectedAvatarUrl = currentUser.photoURL;
      }
    } catch (e) {
      debugPrint('Gagal memuat profil: $e');
      _selectedAvatarUrl = currentUser.photoURL;
    } finally {
      if (mounted) {
        setState(() => _isLoadingData = false);
      }
    }
  }

  // Memulihkan hasil galeri jika Android menghentikan
  // aktivitas aplikasi ketika galeri sedang terbuka.
  Future<void> _recoverLostImage() async {
    try {
      final response = await _picker.retrieveLostData();

      if (response.isEmpty || response.files == null) {
        return;
      }

      final files = response.files!;

      if (files.isNotEmpty && mounted) {
        await _cropSelectedImage(files.first);
      }
    } catch (e) {
      debugPrint('Gagal memulihkan foto: $e');
    }
  }

  Future<void> _pickImageFromGallery() async {
    if (_isLoading || _isPickingImage || _isCropping) {
      return;
    }

    setState(() => _isPickingImage = true);

    try {
      debugPrint('JADWALIN: Membuka galeri');

      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
        maxWidth: 2000,
        maxHeight: 2000,
      );

      if (!mounted) return;

      debugPrint('JADWALIN: Hasil galeri = ${picked?.path}');

      if (picked == null) return;

      await _cropSelectedImage(picked);
    } catch (e, stackTrace) {
      debugPrint('IMAGE PICKER ERROR: $e');
      debugPrint('$stackTrace');

      if (mounted) {
        _showMessage('Gagal membuka galeri: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingImage = false);
      }
    }
  }

  Future<void> _cropSelectedImage(XFile picked) async {
    if (!mounted) return;

    setState(() => _isCropping = true);

    try {
      final CroppedFile? croppedFile = await _cropper.cropImage(
        sourcePath: picked.path,
        maxWidth: 512,
        maxHeight: 512,
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 75,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Atur Foto Profil',
            toolbarColor: AppColors.primary,
            toolbarWidgetColor: Colors.white,
            backgroundColor: Colors.black,
            activeControlsWidgetColor: AppColors.primary,
            lockAspectRatio: true,
            hideBottomControls: false,
          ),
          IOSUiSettings(
            title: 'Atur Foto Profil',
            aspectRatioLockEnabled: true,
            resetAspectRatioEnabled: false,
          ),
        ],
      );

      if (croppedFile == null || !mounted) return;

      final bytes = await croppedFile.readAsBytes();

      if (bytes.isEmpty) {
        _showMessage('Foto tidak dapat dibaca.');
        return;
      }

      if (bytes.length > 300 * 1024) {
        _showMessage('Ukuran foto terlalu besar. Silakan crop foto lain.');
        return;
      }

      setState(() {
        _photoBytes = bytes;
        _selectedAvatarUrl = null;
      });

      _showMessage('Foto berhasil dipilih. Jangan lupa simpan profil.');
    } catch (e, stackTrace) {
      debugPrint('IMAGE CROPPER ERROR: $e');
      debugPrint('$stackTrace');

      if (mounted) {
        _showMessage('Gagal memotong foto: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isCropping = false);
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
      );
  }

  Future<void> _saveProfile() async {
    if (_isLoading || _isPickingImage || _isCropping) {
      return;
    }

    final name = _nameController.text.trim();

    if (name.isEmpty) {
      _showMessage('Nama lengkap tidak boleh kosong.');
      return;
    }

    final currentUser = user;

    if (currentUser == null) {
      _showMessage('Pengguna tidak ditemukan.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final Map<String, dynamic> data = {
        'uid': currentUser.uid,
        'fullName': name,
        'schoolGrade': _gradeController.text.trim().isEmpty
            ? 'Siswa SMA/SMK'
            : _gradeController.text.trim(),
        'email': currentUser.email ?? '',
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (_photoBytes != null) {
        data['photoBase64'] = base64Encode(_photoBytes!);
        data['photoUrl'] = FieldValue.delete();
      } else if (_selectedAvatarUrl != null) {
        data['photoUrl'] = _selectedAvatarUrl;
        data['photoBase64'] = FieldValue.delete();
      }

      await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .set(data, SetOptions(merge: true));

      try {
        await currentUser.updateDisplayName(name);

        if (_photoBytes == null && _selectedAvatarUrl != null) {
          await currentUser.updatePhotoURL(_selectedAvatarUrl);
        }

        await currentUser.reload();
      } catch (e) {
        debugPrint('Firebase Auth profile update: $e');
      }

      if (!mounted) return;

      _showMessage('Profil berhasil disimpan!');

      Navigator.pop(context, true);
    } catch (e, stackTrace) {
      debugPrint('SAVE PROFILE ERROR: $e');
      debugPrint('$stackTrace');

      if (mounted) {
        _showMessage('Gagal menyimpan profil: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  ImageProvider? get _avatarProvider {
    if (_photoBytes != null) {
      return MemoryImage(_photoBytes!);
    }

    if (_selectedAvatarUrl != null && _selectedAvatarUrl!.isNotEmpty) {
      return NetworkImage(_selectedAvatarUrl!);
    }

    return null;
  }

  Widget _buildAvatar() {
    final avatar = _avatarProvider;

    return CircleAvatar(
      radius: 54,
      backgroundColor: AppColors.primarySurface,
      backgroundImage: avatar,
      child: avatar == null
          ? const Icon(Icons.person, size: 58, color: AppColors.primary)
          : null,
    );
  }

  Widget _buildAvatarChoices() {
    return SizedBox(
      height: 64,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: _avatarUrls.length,
        itemBuilder: (context, index) {
          final url = _avatarUrls[index];

          final isSelected = _selectedAvatarUrl == url && _photoBytes == null;

          return GestureDetector(
            onTap: _isLoading
                ? null
                : () {
                    setState(() {
                      _selectedAvatarUrl = url;
                      _photoBytes = null;
                    });
                  },
            child: Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? AppColors.primary : Colors.transparent,
                  width: 3,
                ),
              ),
              child: CircleAvatar(
                radius: 26,
                backgroundColor: Colors.grey.shade200,
                backgroundImage: NetworkImage(url),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isLoading || _isPickingImage || _isCropping;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Edit Profil Siswa',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
      ),
      body: _isLoadingData
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Center(
                  child: Stack(
                    children: [
                      _buildAvatar(),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: busy ? null : _pickImageFromGallery,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.photo_camera,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                Center(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : _pickImageFromGallery,
                    icon: const Icon(Icons.image, color: AppColors.primary),
                    label: const Text(
                      'Pilih Foto dari Galeri HP',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),

                if (busy) ...[
                  const SizedBox(height: 12),
                  const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Text(
                      _isLoading
                          ? 'Menyimpan profil...'
                          : _isPickingImage
                          ? 'Membuka galeri...'
                          : 'Memproses foto...',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],

                const SizedBox(height: 20),

                const Text(
                  'Atau Pilih Karakter / Avatar:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: AppColors.textPrimary,
                  ),
                ),

                const SizedBox(height: 10),

                _buildAvatarChoices(),

                const SizedBox(height: 24),

                TextField(
                  controller: _nameController,
                  enabled: !_isLoading,
                  decoration: InputDecoration(
                    labelText: 'Nama Lengkap Siswa',
                    prefixIcon: const Icon(Icons.person_outline),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                TextField(
                  controller: _gradeController,
                  enabled: !_isLoading,
                  decoration: InputDecoration(
                    labelText: 'Kelas & Asal Sekolah (cth: XI IPA 2 - SMAN 1)',
                    prefixIcon: const Icon(Icons.school_outlined),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                TextFormField(
                  enabled: false,
                  initialValue: user?.email ?? '-',
                  decoration: InputDecoration(
                    labelText: 'Email Akun (Tidak dapat diubah)',
                    prefixIcon: const Icon(Icons.email_outlined),
                    filled: true,
                    fillColor: Colors.grey.shade100,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),

                const SizedBox(height: 28),

                ElevatedButton(
                  onPressed: busy ? null : _saveProfile,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'Simpan Perubahan',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ],
            ),
    );
  }
}
