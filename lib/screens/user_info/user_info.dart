import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../db/stamp_db.dart';
import '../../widget/avatar_crop_dialog/avatar_crop_dialog.dart';

const _paper = Color(0xFFF7F6F2);
const _ink = Color(0xFF1A1A1A);
const _line = Color(0xFFE0DDD5);
const _side = BorderSide(color: _line);

class UserInfoScreen extends StatefulWidget {
  const UserInfoScreen({super.key});

  @override
  State<UserInfoScreen> createState() => _UserInfoScreenState();
}

class _UserInfoScreenState extends State<UserInfoScreen> {
  final _controller = PageController();
  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  int _page = 0;
  bool _checking = false;
  bool? _usernameAvailable;
  Timer? _debounce;
  String? _nameError;

  final Set<String> _selectedSources = {'Instagram'};
  String? _ageGroup = '18 - 24';
  String? _gender = 'Prefer not to say';
  String? _avatarPath;

  static const _totalPages = 4;

  static const _sources = [
    'Instagram',
    'YouTube',
    'Facebook',
    'TikTok',
    'X / Twitter',
    'Friend / Family',
    'Google Search',
    'App Store',
    'Play Store',
    'Other',
  ];
  static const _ages = ['Under 18', '18 - 24', '25 - 34', '35 - 44', '45+'];
  static const _genders = ['Male', 'Female', 'Non-binary', 'Prefer not to say'];

  @override
  void initState() {
    super.initState();
    _usernameController.addListener(_onUsernameChanged);
  }

  void _onUsernameChanged() {
    _debounce?.cancel();
    final raw = _usernameController.text.trim().toLowerCase();
    if (raw.isEmpty) {
      setState(() {
        _usernameAvailable = null;
        _nameError = null;
      });
      return;
    }
    if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(raw)) {
      setState(() {
        _usernameAvailable = false;
        _nameError = '3–20 chars (letters, numbers, or _).';
      });
      return;
    }
    setState(() {
      _checking = true;
      _usernameAvailable = null;
      _nameError = null;
    });
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      final ok = await StampDb.instance.isUsernameAvailable(raw);
      if (!mounted) return;
      if (_usernameController.text.trim().toLowerCase() != raw) return;
      setState(() {
        _checking = false;
        _usernameAvailable = ok;
        _nameError = ok ? null : 'That username is already taken.';
      });
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _nameController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _pickAndCropAvatar() async {
    final finalPath = await pickCropAndCompressAvatar(context);
    if (finalPath != null && mounted) {
      setState(() => _avatarPath = finalPath);
    }
  }

  Future<void> _next() async {
    HapticFeedback.lightImpact();
    if (_page == 1) {
      final name = _nameController.text.trim();
      final username = _usernameController.text.trim().toLowerCase();
      if (name.isEmpty) {
        setState(() => _nameError = 'Please enter your name.');
        return;
      }
      if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(username)) {
        setState(
          () => _nameError =
              'Username must be 3–20 chars (letters, numbers, or _).',
        );
        return;
      }
      setState(() {
        _checking = true;
        _nameError = null;
      });
      final available = await StampDb.instance.isUsernameAvailable(username);
      if (!mounted) return;
      setState(() => _checking = false);
      if (!available) {
        setState(() => _nameError = 'That username is already taken.');
        return;
      }
    }

    if (_page >= _totalPages - 1) {
      setState(() => _checking = true);
      try {
        await StampDb.instance.saveUserProfile(
          name: _nameController.text,
          username: _usernameController.text,
          sources: _selectedSources.toList(),
          ageGroup: _ageGroup,
          gender: _gender,
          avatarPath: _avatarPath,
        );
        if (mounted) context.go('/all-set');
      } finally {
        if (mounted) setState(() => _checking = false);
      }
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _totalPages - 1;

    return Scaffold(
      backgroundColor: _paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // PageView: one question per screen
            Expanded(
              child: PageView(
                controller: _controller,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) {
                  HapticFeedback.selectionClick();
                  setState(() => _page = i);
                },
                children: [
                  _QuestionPage(
                    tag: '01 · DISCOVERY',
                    title: 'Where did you\nhear about us?',
                    options: _sources,
                    selected: _selectedSources,
                    onSelect: (v) => setState(() {
                      if (_selectedSources.contains(v)) {
                        _selectedSources.remove(v);
                      } else {
                        _selectedSources.add(v);
                      }
                    }),
                    logoUrls: const {
                      'Instagram':
                          'https://www.google.com/s2/favicons?domain=instagram.com&sz=64',
                      'YouTube':
                          'https://www.google.com/s2/favicons?domain=youtube.com&sz=64',
                      'Facebook':
                          'https://www.google.com/s2/favicons?domain=facebook.com&sz=64',
                      'TikTok':
                          'https://www.google.com/s2/favicons?domain=tiktok.com&sz=64',
                      'X / Twitter':
                          'https://www.google.com/s2/favicons?domain=x.com&sz=64',
                      'Google Search':
                          'https://www.google.com/s2/favicons?domain=google.com&sz=64',
                      'App Store':
                          'https://www.google.com/s2/favicons?domain=apple.com&sz=64',
                      'Play Store':
                          'https://www.google.com/s2/favicons?domain=play.google.com&sz=64',
                    },
                    fallbackIcons: const {
                      'Friend / Family': Icons.people_outline_rounded,
                      'Other': Icons.more_horiz_rounded,
                    },
                  ),
                  _NamePage(
                    nameController: _nameController,
                    usernameController: _usernameController,
                    errorText: _nameError,
                    checking: _checking,
                    available: _usernameAvailable,
                    avatarPath: _avatarPath,
                    onPickAvatar: _pickAndCropAvatar,
                  ),
                  _QuestionPage(
                    tag: '03 · AGE GROUP',
                    title: 'How young\nare you?',
                    options: _ages,
                    selected: _ageGroup == null ? const {} : {_ageGroup!},
                    onSelect: (v) =>
                        setState(() => _ageGroup = _ageGroup == v ? null : v),
                  ),
                  _QuestionPage(
                    tag: '04 · PASSPORT',
                    title: "Who's holding\nthis passport?",
                    options: _genders,
                    selected: _gender == null ? const {} : {_gender!},
                    onSelect: (v) =>
                        setState(() => _gender = _gender == v ? null : v),
                  ),
                ],
              ),
            ),

            // Bottom bar: dots + sharp Next / Continue button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_totalPages, (i) {
                      final active = i == _page;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: active ? 22 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: active ? _ink : _ink.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _ink,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    onPressed: _checking ? null : _next,
                    child: _checking
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            isLast ? 'Continue' : 'Next',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.4,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NamePage extends StatelessWidget {
  const _NamePage({
    required this.nameController,
    required this.usernameController,
    this.errorText,
    this.checking = false,
    this.available,
    this.avatarPath,
    required this.onPickAvatar,
  });

  final TextEditingController nameController;
  final TextEditingController usernameController;
  final String? errorText;
  final bool checking;
  final bool? available;
  final String? avatarPath;
  final VoidCallback onPickAvatar;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
            decoration: const BoxDecoration(border: Border(bottom: _side)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '02 · PASSPORT',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.8,
                    fontWeight: FontWeight.w600,
                    color: _ink.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'What should we\ncall you?',
                  style: TextStyle(
                    fontFamily: 'serif',
                    fontStyle: FontStyle.italic,
                    fontSize: 30,
                    height: 1.15,
                    color: _ink,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: _side),
            ),
            child: InkWell(
              onTap: onPickAvatar,
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: _paper,
                      border: Border.all(color: _line),
                    ),
                    child: avatarPath != null
                        ? Image.file(File(avatarPath!), fit: BoxFit.cover)
                        : Icon(
                            Icons.add_a_photo_outlined,
                            size: 22,
                            color: _ink.withValues(alpha: 0.55),
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Profile Photo',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          avatarPath != null
                              ? 'Tap to change & crop (512×512)'
                              : 'Tap to pick, crop & center',
                          style: TextStyle(
                            fontSize: 12,
                            color: _ink.withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: _side),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'FULL NAME',
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.w600,
                    color: _ink.withValues(alpha: 0.5),
                  ),
                ),
                TextField(
                  controller: nameController,
                  textCapitalization: TextCapitalization.words,
                  style: const TextStyle(fontSize: 16, color: _ink),
                  decoration: InputDecoration(
                    hintText: 'Your name',
                    hintStyle: TextStyle(color: _ink.withValues(alpha: 0.35)),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.only(top: 8),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: _side),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'USERNAME (UNIQUE)',
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.w600,
                    color: _ink.withValues(alpha: 0.5),
                  ),
                ),
                TextField(
                  controller: usernameController,
                  autocorrect: false,
                  style: const TextStyle(fontSize: 16, color: _ink),
                  decoration: InputDecoration(
                    prefixText: '@',
                    prefixStyle: TextStyle(
                      fontSize: 16,
                      color: _ink.withValues(alpha: 0.5),
                    ),
                    hintText: 'traveler_name',
                    hintStyle: TextStyle(color: _ink.withValues(alpha: 0.35)),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.only(top: 8),
                    suffixIcon: checking
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: Padding(
                              padding: EdgeInsets.all(10),
                              child: CircularProgressIndicator(
                                strokeWidth: 1.8,
                                color: _ink,
                              ),
                            ),
                          )
                        : available == true
                        ? const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 18,
                            color: Colors.green,
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
          if (errorText != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Text(
                errorText!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 12.5),
              ),
            ),
        ],
      ),
    );
  }
}

class _QuestionPage extends StatelessWidget {
  const _QuestionPage({
    required this.tag,
    required this.title,
    required this.options,
    required this.selected,
    required this.onSelect,
    this.logoUrls = const {},
    this.fallbackIcons = const {},
  });

  final String tag;
  final String title;
  final List<String> options;
  final Set<String> selected;
  final ValueChanged<String> onSelect;
  final Map<String, String> logoUrls;
  final Map<String, IconData> fallbackIcons;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Editorial header cell
          Container(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
            decoration: const BoxDecoration(border: Border(bottom: _side)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tag,
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.8,
                    fontWeight: FontWeight.w600,
                    color: _ink.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'serif',
                    fontStyle: FontStyle.italic,
                    fontSize: 30,
                    height: 1.15,
                    color: _ink,
                  ),
                ),
              ],
            ),
          ),

          // 2-column grid of options
          Expanded(
            child: GridView.builder(
              physics: const BouncingScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 0,
                mainAxisSpacing: 0,
                childAspectRatio: 2.3,
              ),
              itemCount: options.length,
              itemBuilder: (context, i) {
                final opt = options[i];
                final isSelected = selected.contains(opt);
                final isLeft = i.isEven;
                return InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelect(opt);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      color: isSelected ? _ink : Colors.white,
                      border: Border(
                        right: isLeft ? _side : BorderSide.none,
                        bottom: _side,
                      ),
                    ),
                    child: Row(
                      children: [
                        if (logoUrls[opt] != null) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: Image.network(
                              logoUrls[opt]!,
                              width: 22,
                              height: 22,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.public_rounded,
                                size: 20,
                                color: isSelected ? Colors.white : _ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                        ] else if (fallbackIcons[opt] != null) ...[
                          Icon(
                            fallbackIcons[opt],
                            size: 20,
                            color: isSelected ? Colors.white : _ink,
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Text(
                            opt,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: isSelected ? Colors.white : _ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
