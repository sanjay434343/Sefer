import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class UserInfoScreen extends StatefulWidget {
  const UserInfoScreen({super.key});

  @override
  State<UserInfoScreen> createState() => _UserInfoScreenState();
}

class _UserInfoScreenState extends State<UserInfoScreen> {
  String _source = 'Social Media';
  String _ageGroup = '18 - 24';
  String _gender = 'Prefer not to say';

  static const _sources = ['Social Media', 'Friend / Family', 'Search Engine', 'App Store', 'Other'];
  static const _ages = ['Under 18', '18 - 24', '25 - 34', '35 - 44', '45+'];
  static const _genders = ['Male', 'Female', 'Non-binary', 'Prefer not to say'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tell us about you')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Where did you hear about us?', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _source,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: _sources.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _source = v);
                },
              ),
              const SizedBox(height: 20),
              Text('Your age group', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _ages
                    .map(
                      (a) => ChoiceChip(
                        label: Text(a),
                        selected: _ageGroup == a,
                        onSelected: (_) => setState(() => _ageGroup = a),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 20),
              Text('Gender', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _genders
                    .map(
                      (g) => ChoiceChip(
                        label: Text(g),
                        selected: _gender == g,
                        onSelected: (_) => setState(() => _gender = g),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 32),
              FilledButton(
                onPressed: () => context.go('/all-set'),
                child: const Text('Next'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
